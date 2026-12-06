// Polls the clipboard and reports new copies, ignoring Uttrflow's own announced writes.

public import struct Foundation.Data
public import struct Foundation.Date
public import struct Foundation.UUID
import UttrflowCore

private import Synchronization
private import Dispatch
private import os

/// The steady idle poll and the short window that follows a recorded copy.
struct PasteboardPollingCadence: Sendable {
    let idleInterval: Duration
    let burstInterval: Duration
    let burstDuration: Duration
}

/// Notices when the user copies something, by polling, which is the only mechanism macOS offers.
public actor PasteboardWatcher {
    private static let log = Logger(subsystem: "com.uttrflow.Uttrflow", category: "clipboard")

    /// Where a read's deadline fires: serial, so it gets a thread while every core is busy, which a concurrent queue does not.
    private static let deadlineQueue = DispatchQueue(
        label: "com.uttrflow.clipboard-read-deadline", qos: .userInitiated)

    /// How often the change count is read; the panel catches up as it opens, so this is set by battery. See `Docs/performance-idle.md`.
    public static let pollInterval = Duration.milliseconds(500)

    /// The temporary cadence after a user copy; idle remains at `pollInterval`.
    static let defaultBurstInterval = Duration.milliseconds(100)

    /// Long enough to span the four-second burst described in the clipboard measurements.
    static let defaultBurstDuration = Duration.seconds(4)

    /// How far the system may move one poll to coalesce it with other wakeups: a fifth of the interval.
    static func tolerance(for interval: Duration) -> Duration {
        interval / 5
    }

    /// Bounds announcements from a burst of app-owned writes between clipboard polls.
    static let maxPendingAnnouncements = 32

    private nonisolated let source: any ClipboardSource
    private let cadence: PasteboardPollingCadence
    /// The same bound the store applies, asked here so an oversize copy is never classified.
    private let budget: ClipboardBudget
    private nonisolated let now: @Sendable () -> Date

    /// Uttrflow's own writes, behind a `Mutex` because a write cannot `await` to announce itself.
    private nonisolated let announced = Mutex<[Announcement]>([])

    /// A picture as the clipboard hands it over.
    typealias ClipboardPicture = (data: Data, width: Int, height: Int)

    /// The last change count dealt with, read at construction so neither launch case is wrong.
    private var seen: Int
    /// The generation whose read timed out and must be tried again on the next tick.
    private var pendingReadCount: Int?
    /// The quiet-window deadline shared by the run loop and an explicit catch-up read, as time on `elapsed`.
    private var burstUntil: Duration?
    /// The clock the run loop sleeps on, which a test drives by hand.
    private let clock: any Clock<Duration>
    /// Time on `clock` since this watcher was made.
    private let elapsed: @Sendable () -> Duration
    /// Bundle identifiers excluded from capture, the shipped ones until the user's list arrives; ambiguous provenance is excluded as well.
    private var excludedApplications: Set<String> = ClipboardPreferences().excludedBundleIdentifiers
    /// The last application's identity sampled at a clipboard polling tick.
    private var lastApplication: ClipboardApplicationSample
    /// A focus change during a slow clipboard read makes its pending copy's provenance unknown.
    private var applicationChangedWhileReading = false

    /// How long a promised or Universal Clipboard read may take before the copy is given up on.
    public static let defaultReadLimit = Duration.seconds(2)

    /// This watcher's limit on one clipboard read, which a test shortens.
    private let readLimit: Duration

    /// Set while a read is outstanding, so a blocked one cannot be started again by the next tick.
    private var isReading = false

    /// Maximum live wait slots; a timeout releases its slot even when the synchronous worker stays blocked.
    static let maxOutstandingReads = 4

    /// Read slots held by callers waiting for a value or deadline.
    private(set) var outstandingReads = 0
    /// Whether the last bounded read ended at its deadline rather than returning a value.
    private var lastReadTimedOut = false
    /// The run loop's one-time notice for a read that misses its deadline.
    private var captureDegradationHandler: (@Sendable () async -> Void)?
    private var didReportCaptureDegradation = false

    public init(
        source: any ClipboardSource,
        interval: Duration = PasteboardWatcher.pollInterval,
        budget: ClipboardBudget = .standard,
        readLimit: Duration = PasteboardWatcher.defaultReadLimit,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.init(
            source: source,
            cadence: PasteboardPollingCadence(
                idleInterval: interval,
                burstInterval: Self.defaultBurstInterval,
                burstDuration: Self.defaultBurstDuration),
            budget: budget,
            readLimit: readLimit,
            now: now)
    }

    init(
        source: any ClipboardSource,
        cadence: PasteboardPollingCadence,
        budget: ClipboardBudget = .standard,
        readLimit: Duration = PasteboardWatcher.defaultReadLimit,
        now: @escaping @Sendable () -> Date = Date.init,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.source = source
        self.cadence = cadence
        self.budget = budget
        self.readLimit = readLimit
        self.now = now
        self.clock = clock
        self.elapsed = stopwatch(from: clock)
        self.seen = source.changeCount()
        self.lastApplication = ClipboardApplicationSample(source: source)
    }

    // MARK: - Ignoring ourselves

    /// Announces a write — call immediately before it — naming its text. See `Docs/insertion.md`.
    @discardableResult
    public nonisolated func ignoreNextWrite(of text: String) -> @Sendable (Int?) -> Void {
        announce(.text(text))
    }

    /// K4 — announces a picture write, named by the bytes it puts there. See `Docs/insertion.md`.
    @discardableResult
    public nonisolated func ignoreNextPicture(_ data: Data) -> @Sendable (Int?) -> Void {
        announce(.picture(data))
    }

    /// Reserves an announcement before the write, then records its exact resulting generation.
    private nonisolated func announce(_ written: Written) -> @Sendable (Int?) -> Void {
        let before = source.changeCount()
        let id = UUID()
        announced.withLock { pending in
            if pending.count == Self.maxPendingAnnouncements { pending.removeFirst() }
            pending.append(Announcement(id: id, after: before, changeCount: nil, wrote: written))
        }
        return { [self] changeCount in
            guard let changeCount else { return withdrawAnnouncement(id) }
            announced.withLock { pending in
                guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
                pending[index].changeCount = changeCount
            }
        }
    }

    /// Withdraws a write that the pasteboard refused or that could not be read back.
    private nonisolated func withdrawAnnouncement(_ id: UUID) {
        announced.withLock { pending in pending.removeAll { $0.id == id } }
    }

    /// Drops announcements that could have described a change whose contents stayed unreadable.
    private nonisolated func withdrawAnnouncements(forChange count: Int) {
        announced.withLock { pending in
            pending.removeAll { $0.changeCount.map { count >= $0 } ?? (count > $0.after) }
        }
    }

    /// Whether this change is the announced write, matched on what it put there. See `Docs/insertion.md`.
    private nonisolated func claims(_ count: Int, holding text: String?, picture: Data?) -> Bool {
        announced.withLock { pending in
            // Once a later generation is observed, an earlier write cannot describe it.
            pending.removeAll { $0.changeCount.map { count > $0 } ?? false }
            guard
                let match = pending.firstIndex(where: { announcement in
                    if let writtenCount = announcement.changeCount {
                        guard count == writtenCount else { return false }
                    } else {
                        // The write may be visible a moment before its synchronous result is reported.
                        guard count > announcement.after else { return false }
                    }
                    switch announcement.wrote {
                    case .text(let wrote): return Self.matchesReadback(text, for: wrote)
                    case .picture(let wrote): return text == nil && picture == wrote
                    }
                })
            else { return false }
            pending.remove(at: match)
            return true
        }
    }

    // MARK: - One tick

    /// Reads the clipboard once, answering a clip only when the user has copied something new.
    public func newClip(at date: Date) async -> NoticedClip? {
        guard let count = sampledChange() else { return nil }
        var retryOnNextTick = false
        defer {
            if pendingReadCount == count, !retryOnNextTick { markHandled(count) }
            isReading = false
        }
        do {
            return try await clip(forChange: count, at: date)
        } catch {
            retryOnNextTick = true
            return nil
        }
    }

    /// The change this tick reads, or `nil` while a read is still running or nothing new was copied.
    private func sampledChange() -> Int? {
        // A read another process has to answer is still running; a second one would only queue behind it.
        guard !isReading else {
            let application = ClipboardApplicationSample(source: source)
            let applicationChanged = application != lastApplication
            applicationChangedWhileReading = applicationChangedWhileReading || applicationChanged
            lastApplication = application
            return nil
        }
        let count = source.changeCount()
        guard count != seen || pendingReadCount != nil else {
            lastApplication = ClipboardApplicationSample(source: source)
            applicationChangedWhileReading = false
            return nil
        }
        pendingReadCount = count
        isReading = true
        return count
    }

    /// One change taken through its steps: admit it, read its flavours, then build the clip.
    private func clip(forChange count: Int, at date: Date) async throws(ClipboardReadTimedOut) -> NoticedClip?
    {
        guard let admission = try await admission(ofChange: count) else { return nil }

        // A file copy also carries its names as text, so files are asked first and win over that text.
        let urls = try await boundedRead(
            ofChange: count, withdrawing: true, { [source] in source.fileURLs() })
        if let urls, !urls.isEmpty {
            guard source.changeCount() == count else { return nil }
            let references = urls.map(ClipFileReference.init(url:))
            return NoticedClip(
                clip: Clip(
                    text: references.map(\.name).joined(separator: "\n"), kind: .file,
                    copiedAt: date, source: admission.source, files: references))
        }

        guard let flavours = try await flavours(ofChange: count) else { return nil }
        return try await builtClip(from: flavours, admitted: admission, change: count, at: date)
    }

    /// Who wrote a change and whether it may be recorded, decided before any of its contents are read.
    private func admission(ofChange count: Int) async throws(ClipboardReadTimedOut) -> ClipboardAdmission? {
        // A transient or generated copy is refused before its contents are read.
        let markerRead = try await boundedRead(
            ofChange: count, withdrawing: false, { [source] in ClipboardProvenance.reading(from: source) })
        guard let provenance = markerRead else { return nil }
        guard source.changeCount() == count else { return nil }
        guard !provenance.excludesDeclaredWriter(from: excludedApplications) else { return nil }
        let application = ClipboardApplicationSample(source: source)
        let applicationChanged = application != lastApplication
        let previousApplication = lastApplication
        lastApplication = application
        let provenanceIsUnknown = applicationChanged || applicationChangedWhileReading
        applicationChangedWhileReading = false
        if provenance.excludesFrontmostApplication(
            from: excludedApplications, previous: previousApplication, current: application,
            changed: applicationChanged, isUnknown: provenanceIsUnknown)
        {
            return nil
        }
        guard provenance.markers.allowsRecording else {
            withdrawAnnouncements(forChange: count)
            return nil
        }
        return ClipboardAdmission(
            markers: provenance.markers,
            source: provenance.sourceName(frontmostName: application.name, isUnknown: provenanceIsUnknown))
    }

    /// The plain text, rich text and picture a change holds, each read once and only when it can matter.
    private func flavours(ofChange count: Int) async throws(ClipboardReadTimedOut) -> ClipboardFlavours? {
        // Fetched only now, and once, so an idle tick costs one integer read.
        let copiedRead = try await boundedRead(
            ofChange: count, withdrawing: true, { [source] in source.text() })
        guard let copied = copiedRead else {
            withdrawAnnouncements(forChange: count)
            return nil
        }
        let rtf: Data?
        if copied == nil {
            let rtfRead = try await boundedRead(
                ofChange: count, withdrawing: true, { [source] in source.rtf() })
            guard let data = rtfRead else {
                withdrawAnnouncements(forChange: count)
                return nil
            }
            rtf = data.flatMap {
                budget.largestClip == 0 || $0.count <= budget.largestClip ? $0 : nil
            }
        } else {
            rtf = nil
        }
        let rtfText = rtf.flatMap(RichTextPlainForm.plainText(fromRTF:))
        // Read once, bounded and outside the lock, and only when a picture announcement could claim it.
        var read: ClipboardPicture?? = .none
        let hasPicture = source.hasPicture()
        if copied == nil, hasPicture, awaitsPicture(at: count) {
            let pictureRead = try await boundedRead(
                ofChange: count, withdrawing: true, { [source] in source.image() })
            guard let picture = pictureRead else {
                withdrawAnnouncements(forChange: count)
                return nil
            }
            read = .some(picture)
        }
        guard !claims(count, holding: copied, picture: read??.data) else { return nil }
        // A write during content reads cannot pair text with the markers sampled before them.
        guard source.changeCount() == count else { return nil }

        // K4 — a picture, asked first because the clip is built for anything textless.
        let picture: ClipboardPicture?
        if let read {
            picture = read
        } else if hasPicture {
            let pictureRead = try await boundedRead(
                ofChange: count, withdrawing: false, { [source] in source.image() })
            picture = pictureRead ?? nil
        } else {
            picture = nil
        }
        return ClipboardFlavours(copied: copied, rtfText: rtfText, picture: picture)
    }

    /// The clip a change's flavours make, reading the HTML form only once the plain text fits the bound.
    private func builtClip(
        from flavours: ClipboardFlavours, admitted admission: ClipboardAdmission, change count: Int,
        at date: Date
    ) async throws(ClipboardReadTimedOut) -> NoticedClip? {
        let copied = flavours.copied
        if copied == nil, !ClipContent.isWorthKeeping(flavours.rtfText ?? ""), let picture = flavours.picture
        {
            guard !admission.markers.contains(.concealed), source.changeCount() == count else { return nil }
            return NoticedClip(
                clip: Clip(
                    text: "", kind: .image, copiedAt: date,
                    source: admission.source),
                picture: picture)
        }

        // Plain text already over the bound is refused before its rich form is copied out.
        guard fitsTheBound(copied ?? "", nil) else { return nil }
        let htmlRead = try await boundedRead(
            ofChange: count, withdrawing: false, { [source] in source.html() })
        guard let html = htmlRead else { return nil }
        // Again after the last read, so a copy landing during the picture or HTML read is never paired with this one's markers.
        guard source.changeCount() == count else { return nil }
        // Before the conversion, which costs in proportion to the HTML however the bound would judge it.
        guard fitsTheBound(copied ?? "", html) else { return nil }
        // E1 — the plain form is derived only here, where the alternative is no clip at all.
        let conversion =
            copied == nil && flavours.rtfText == nil
            ? html.map { RichTextPlainForm.conversion(fromHTML: $0, maximumOutputBytes: budget.largestClip) }
            : nil
        guard
            let text = copied ?? flavours.rtfText ?? conversion?.text,
            ClipContent.isWorthKeeping(text)
        else { return nil }

        let retainedHTML = conversion?.wasTruncated == true ? nil : html
        // Before the classifier, which reads the whole string: the store would refuse this anyway.
        guard fitsTheBound(text, retainedHTML) else { return nil }

        // A concealed copy is a password to its writer, whatever its shape. See Docs/clipboard-secrets.md.
        let classified =
            admission.markers.contains(.concealed)
            ? ClipClassification(kind: .secret, language: nil) : ClipKindDetector.classification(of: text)
        return NoticedClip(
            clip: Clip(
                text: text, kind: classified.kind, copiedAt: date,
                source: admission.source,
                // Only of a clip already judged to be code, so prose never pays for the detector.
                language: classified.language,
                // E — kept beside the plain form, never instead of it.
                richText: retainedHTML),
            picture: flavours.picture)
    }

    /// One bounded read that throws on a timeout, after reporting it once, so the change is read again next tick.
    private func boundedRead<Value: Sendable>(
        ofChange count: Int, withdrawing: Bool, _ read: @escaping @Sendable () -> Value
    ) async throws(ClipboardReadTimedOut) -> Value? {
        let value = await bounded(read)
        guard lastReadTimedOut else { return value }
        await reportCaptureDegradedOnce()
        if withdrawing { withdrawAnnouncements(forChange: count) }
        throw ClipboardReadTimedOut()
    }

    /// Whether a picture announcement is armed, asked without reading the clipboard.
    private nonisolated func awaitsPicture(at count: Int) -> Bool {
        announced.withLock { pending in
            pending.contains { announcement in
                if let writtenCount = announcement.changeCount, writtenCount != count { return false }
                if case .picture = announcement.wrote { return true }
                return false
            }
        }
    }

    /// One clipboard read, given up on once ``readLimit`` has passed, since the writing app answers it.
    private func bounded<Value: Sendable>(_ read: @escaping @Sendable () -> Value) async -> Value? {
        lastReadTimedOut = false
        // A timed-out wait releases its slot; the synchronous worker cannot be cancelled.
        guard outstandingReads < Self.maxOutstandingReads else {
            Self.log.notice("too many clipboard reads are already outstanding; this copy is skipped")
            lastReadTimedOut = true
            return nil
        }
        outstandingReads += 1
        defer { outstandingReads -= 1 }
        let race = Mutex<ClipboardRead<Value>>(.waiting)
        // Whichever arrives first answers; the loser finds the answer already given.
        let settle: @Sendable (ClipboardReadResult<Value>) -> Void = { answer in
            race.withLock { state in
                if case .listening(let continuation) = state { continuation.resume(returning: answer) }
                guard case .answered = state else { return state = .answered(answer) }
            }
        }
        // A serial queue of its own, which gets a thread even on busy cores: a promised read blocks until the writer answers.
        DispatchQueue(label: "com.uttrflow.clipboard-read", qos: .userInitiated).async {
            let value = read()
            settle(.value(value))
        }
        // The limit is a dispatch timer for the same reason: a busy pool must not delay giving up.
        Self.deadlineQueue.asyncAfter(deadline: .now() + readLimit.inSeconds) { settle(.timedOut) }
        let answer = await withCheckedContinuation {
            (continuation: CheckedContinuation<ClipboardReadResult<Value>, Never>) in
            race.withLock { state in
                if case .answered(let answer) = state { return continuation.resume(returning: answer) }
                state = .listening(continuation)
            }
        }
        switch answer {
        case .value(let value): return value
        case .timedOut:
            lastReadTimedOut = true
            Self.log.notice("a clipboard read passed its limit; this copy is skipped")
            return nil
        }
    }

    private func markHandled(_ count: Int) {
        seen = count
        if pendingReadCount == count { pendingReadCount = nil }
    }

    private func reportCaptureDegradedOnce() async {
        guard !didReportCaptureDegradation, let captureDegradationHandler else { return }
        didReportCaptureDegradation = true
        await captureDegradationHandler()
    }

    /// Whether a clip is small enough to keep, counting both flavours as `ClipboardStore.weight(of:)` does.
    private func fitsTheBound(_ text: String, _ html: String?) -> Bool {
        guard budget.largestClip > 0 else { return true }
        return text.utf8.count + (html?.utf8.count ?? 0) <= budget.largestClip
    }

    /// The clipboard's change count now, read without waiting on the watcher.
    public nonisolated var changeCount: Int { source.changeCount() }

    /// Treats every change up to `count` as seen and forgets announcements, including a pending retry while capture was off.
    public func passOver(upTo count: Int) {
        seen = count
        if let pendingReadCount, pendingReadCount <= count { self.pendingReadCount = nil }
        announced.withLock { $0.removeAll() }
    }

    /// Replaces the local exclusion list without restarting the polling task.
    public func setExcludedApplications(_ bundleIdentifiers: Set<String>) {
        excludedApplications = Set(bundleIdentifiers.map { $0.lowercased() })
    }

    // MARK: - The loop

    /// Watches until cancelled, handing each new clip to `handle` in order.
    public func run(
        handing handle: @Sendable (NoticedClip) async -> Void,
        whenCaptureDegrades captureDegraded: @escaping @Sendable () async -> Void = {}
    ) async {
        captureDegradationHandler = captureDegraded
        defer { captureDegradationHandler = nil }
        while true {
            let interval = cadence.idleInterval
            do {
                try await clock.sleep(for: interval, tolerance: Self.tolerance(for: interval))
            } catch { break }
            await catchUp(handing: handle)
            await pollBurstUntilQuiet(handing: handle)
        }
    }

    private func pollBurstUntilQuiet(handing handle: @Sendable (NoticedClip) async -> Void) async {
        while let deadline = burstUntil, elapsed() < deadline {
            let burstInterval = cadence.burstInterval
            do {
                try await clock.sleep(for: burstInterval, tolerance: Self.tolerance(for: burstInterval))
            } catch { return }
            await catchUp(handing: handle)
            if let deadline = burstUntil, elapsed() >= deadline { burstUntil = nil }
        }
        burstUntil = nil
    }

    /// Reads the clipboard now rather than at the next poll, so a panel opening shows a copy made a moment before.
    public func catchUp(handing handle: @Sendable (NoticedClip) async -> Void) async {
        await pollAndHandle(handing: handle)
    }

    private func pollAndHandle(handing handle: @Sendable (NoticedClip) async -> Void) async {
        guard let clip = await newClip(at: now()) else { return }
        burstUntil = elapsed() + cadence.burstDuration
        await handle(clip)
    }

    /// An announced write can lose only its leading byte-order mark when read from the pasteboard.
    private nonisolated static func matchesReadback(_ readback: String?, for submitted: String) -> Bool {
        guard let readback else { return false }
        if readback.unicodeScalars.elementsEqual(submitted.unicodeScalars) { return true }
        var scalars = submitted.unicodeScalars
        guard scalars.first?.value == 0xFEFF else { return false }
        scalars.removeFirst()
        return readback.unicodeScalars.elementsEqual(scalars)
    }
}

/// What an announced write puts on the clipboard, so the change it makes is named rather than guessed.
private enum Written: Sendable, Equatable {
    case text(String)
    case picture(Data)
}

/// An Uttrflow write that has been announced and not yet seen on the clipboard.
private struct Announcement: Sendable {
    let id: UUID
    let after: Int
    var changeCount: Int?
    /// What is about to be written, which the change is matched against.
    let wrote: Written
}

/// A clip the watcher noticed, carrying the picture's bytes until the store can write them.
public struct NoticedClip: Sendable, Equatable {
    public let clip: Clip
    /// K4 — PNG bytes and the size in pixels, for an image copy.
    public let picture: (data: Data, width: Int, height: Int)?

    public init(clip: Clip, picture: (data: Data, width: Int, height: Int)? = nil) {
        self.clip = clip
        self.picture = picture
    }

    public static func == (lhs: NoticedClip, rhs: NoticedClip) -> Bool {
        lhs.clip == rhs.clip && lhs.picture?.data == rhs.picture?.data
            && lhs.picture?.width == rhs.picture?.width
            && lhs.picture?.height == rhs.picture?.height
    }
}

/// Where one bounded clipboard read has got to: nobody waiting yet, somebody waiting, or answered.
private enum ClipboardRead<Value: Sendable>: Sendable {
    case waiting
    case listening(CheckedContinuation<ClipboardReadResult<Value>, Never>)
    case answered(ClipboardReadResult<Value>)
}

/// Whether one pasteboard call answered before its deadline.
private enum ClipboardReadResult<Value: Sendable>: Sendable {
    case value(Value?)
    case timedOut
}

/// A clipboard read that passed its deadline, so the change it belongs to is read again next tick.
private struct ClipboardReadTimedOut: Error {}

/// Who wrote a change, and the markers that decide how it is recorded.
private struct ClipboardAdmission {
    let markers: PasteboardMarkers
    let source: String?
}

/// A change's plain text, the plain form of its rich text, and its picture.
private struct ClipboardFlavours {
    let copied: String?
    let rtfText: String?
    let picture: PasteboardWatcher.ClipboardPicture?
}

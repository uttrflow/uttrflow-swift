// Runs an installed formatter over a clip.

import Foundation
private import Darwin
public import UttrflowCore

/// Runs a real formatter from a fixed list of directories, on stdin, with no shell and a timeout.
public struct SystemCodeFormatter: CodeFormatting {
    /// Bounds formatter output to four times the largest accepted clip.
    static let maximumOutputBytes = ClipboardBudget.standard.largestClip * 4
    /// Gives a formatter a brief chance to exit after the deadline before killing it.
    static let terminationGrace: TimeInterval = 0.2

    /// Where a formatter is looked for; never `PATH`, which anything can prepend to.
    static let directories = [
        "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/opt/homebrew/opt/go/libexec/bin",
    ]

    public init() {}

    public func isAvailable(for language: CodeLanguage) async -> Bool {
        KnownFormatter(for: language).flatMap { executable(for: $0) } != nil
    }

    public func format(_ text: String, as language: CodeLanguage) async -> String? {
        guard let formatter = KnownFormatter(for: language),
            let tool = executable(for: formatter)
        else { return nil }

        return await run(tool, arguments: formatter.arguments(for: language), input: text)
    }

    /// The formatter's own file, or `nil` when it is not installed.
    private func executable(for formatter: KnownFormatter) -> URL? {
        for directory in Self.directories {
            let candidate = URL(filePath: directory).appending(path: formatter.rawValue)
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    /// One bounded run with the code on standard input; `nil` on any refusal at all.
    private func run(_ tool: URL, arguments: [String], input: String) async -> String? {
        await Self.run(
            tool, arguments: arguments, input: input,
            environment: ["PATH": Self.directories.joined(separator: ":")], timeout: KnownFormatter.timeout)
    }

    /// Runs `tool` with nonblocking pipes, bounded output, and a kill escalation after `timeout`.
    static func run(
        _ tool: URL, arguments: [String], input: String, environment: [String: String],
        timeout: TimeInterval
    ) async -> String? {
        await withCheckedContinuation { continuation in
            // A queue of its own gets a thread at once, where a busy shared pool could start the run past its deadline.
            DispatchQueue(label: "com.uttrflow.clipboard.formatter-run", qos: .userInitiated).async {
                continuation.resume(
                    returning: runProcess(
                        tool, arguments: arguments, input: input,
                        environment: environment, timeout: timeout))
            }
        }
    }

    /// Pumps one subprocess without blocking on a pipe read or write; it blocks its caller until the run ends.
    static func runProcess(
        _ tool: URL, arguments: [String], input: String, environment: [String: String],
        timeout: TimeInterval
    ) -> String? {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        // A bare environment: a clipboard panel's surroundings are not a project the user chose.
        process.environment = environment

        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        let inputHandle = stdin.fileHandleForWriting
        let outputHandle = stdout.fileHandleForReading
        let errorHandle = stderr.fileHandleForReading
        let inputDescriptor = inputHandle.fileDescriptor
        let outputDescriptor = outputHandle.fileDescriptor
        let errorDescriptor = errorHandle.fileDescriptor
        let closeAllHandles = {
            for handle in [
                stdin.fileHandleForReading, inputHandle, stdout.fileHandleForWriting,
                outputHandle, stderr.fileHandleForWriting, errorHandle,
            ] {
                try? handle.close()
            }
        }

        guard
            setNonblocking(inputDescriptor), setNonblocking(outputDescriptor),
            setNonblocking(errorDescriptor)
        else {
            closeAllHandles()
            return nil
        }
        // A tool that stops reading makes the nonblocking write fail rather than raise SIGPIPE here.
        _ = fcntl(inputDescriptor, F_SETNOSIGPIPE, 1)
        do {
            try process.run()
        } catch {
            closeAllHandles()
            return nil
        }

        // Close the child's pipe ends in the parent so only the formatter controls EOF.
        try? stdin.fileHandleForReading.close()
        try? stdout.fileHandleForWriting.close()
        try? stderr.fileHandleForWriting.close()

        var pipes = FormatterPipes(
            input: Data(input.utf8), inputHandle: inputHandle, outputHandle: outputHandle,
            errorHandle: errorHandle)
        defer { pipes.closeAll() }
        let boundedTimeout = timeout.isFinite ? min(max(0, timeout), 60) : KnownFormatter.timeout
        var escalation = FormatterEscalation(
            startedAt: DispatchTime.now().uptimeNanoseconds, timeout: boundedTimeout,
            grace: Self.terminationGrace)

        if pipes.inputData.isEmpty { pipes.closeInput() }
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            if escalation.hasKilled(process, at: now, faulted: pipes.outputExceededLimit || pipes.pipeFailed)
            {
                break
            }
            if !process.isRunning {
                process.waitUntilExit()
                pipes.drainAfterExit()
                break
            }
            pipes.pump(waitingAtMost: escalation.waitMilliseconds(at: now))
        }

        pipes.closeAll()
        guard
            !escalation.deadlineExpired, !pipes.outputExceededLimit, !pipes.pipeFailed,
            process.terminationStatus == 0, !pipes.outputData.isEmpty
        else { return nil }
        return String(data: pipes.outputData, encoding: .utf8)
    }
}

/// The timeout and kill steps of one formatter run: terminate at the deadline, kill once the grace has passed.
private struct FormatterEscalation {
    let deadline: UInt64
    let graceNanoseconds: UInt64
    private(set) var terminationStarted: UInt64?
    private(set) var deadlineExpired = false

    init(startedAt: UInt64, timeout: TimeInterval, grace: TimeInterval) {
        deadline = startedAt &+ UInt64(timeout * 1_000_000_000)
        graceNanoseconds = UInt64(grace * 1_000_000_000)
    }

    /// Terminates the process at the deadline or on a pipe fault; true once it outlived the grace and was killed.
    mutating func hasKilled(_ process: Process, at now: UInt64, faulted: Bool) -> Bool {
        if terminationStarted == nil, now >= deadline || faulted {
            deadlineExpired = now >= deadline
            terminationStarted = now
            process.terminate()
        }
        guard let terminationStarted, process.isRunning, now &- terminationStarted >= graceNanoseconds
        else { return false }
        _ = kill(process.processIdentifier, SIGKILL)
        process.waitUntilExit()
        return true
    }

    /// How long one poll may wait: until the grace ends once terminating, otherwise until the deadline.
    func waitMilliseconds(at now: UInt64) -> Int32 {
        let waitUntil = terminationStarted.map { $0 &+ graceNanoseconds } ?? deadline
        let remaining = waitUntil > now ? waitUntil &- now : 0
        return Int32(min(50, max(1, (remaining + 999_999) / 1_000_000)))
    }
}

/// The reading and writing steps of one formatter run: its three pipes and what they have yielded so far.
private struct FormatterPipes {
    let inputData: Data
    let inputHandle: FileHandle
    let outputHandle: FileHandle
    let errorHandle: FileHandle
    let inputDescriptor: Int32
    let outputDescriptor: Int32
    let errorDescriptor: Int32
    private var inputOffset = 0
    private var inputOpen = true
    private var outputOpen = true
    private var errorOpen = true
    private(set) var outputData = Data()
    private(set) var outputExceededLimit = false
    private(set) var pipeFailed = false

    init(input: Data, inputHandle: FileHandle, outputHandle: FileHandle, errorHandle: FileHandle) {
        inputData = input
        self.inputHandle = inputHandle
        self.outputHandle = outputHandle
        self.errorHandle = errorHandle
        inputDescriptor = inputHandle.fileDescriptor
        outputDescriptor = outputHandle.fileDescriptor
        errorDescriptor = errorHandle.fileDescriptor
    }

    mutating func closeInput() {
        guard inputOpen else { return }
        try? inputHandle.close()
        inputOpen = false
    }

    mutating func closeOutput() {
        guard outputOpen else { return }
        try? outputHandle.close()
        outputOpen = false
    }

    mutating func closeError() {
        guard errorOpen else { return }
        try? errorHandle.close()
        errorOpen = false
    }

    mutating func closeAll() {
        closeInput()
        closeOutput()
        closeError()
    }

    /// Reads what one pipe holds now, up to a quarter megabyte, keeping it only from standard output.
    mutating func drain(_ descriptor: Int32, capturing: Bool) -> PipeDrainResult {
        let budget = 256 * 1_024
        var drained = 0
        while drained < budget {
            var buffer = [UInt8](repeating: 0, count: min(64 * 1_024, budget - drained))
            let amount = buffer.withUnsafeMutableBytes { bytes -> Int in
                guard let address = bytes.baseAddress else { return 0 }
                return Darwin.read(descriptor, address, bytes.count)
            }
            if amount > 0 {
                if capturing {
                    guard outputData.count + amount <= SystemCodeFormatter.maximumOutputBytes else {
                        return .overflow
                    }
                    outputData.append(contentsOf: buffer.prefix(amount))
                }
                drained += amount
                continue
            }
            if amount == 0 { return .closed }
            if errno == EINTR { continue }
            if errno == EAGAIN || errno == EWOULDBLOCK { return .drained }
            return .failed
        }
        return .drained
    }

    /// Records one drain's outcome against standard output or standard error.
    private mutating func apply(_ result: PipeDrainResult, toOutput: Bool) {
        switch result {
        case .drained: break
        case .closed: toOutput ? closeOutput() : closeError()
        case .overflow: outputExceededLimit = true
        case .failed:
            pipeFailed = true
            toOutput ? closeOutput() : closeError()
        }
    }

    /// Reads both pipes to their end once the process has exited; a pipe still open past a full read is a fault.
    mutating func drainAfterExit() {
        if outputOpen {
            let result = drain(outputDescriptor, capturing: true)
            if case .drained = result { pipeFailed = true }
            apply(result, toOutput: true)
            closeOutput()
        }
        if errorOpen {
            let result = drain(errorDescriptor, capturing: false)
            if case .drained = result { pipeFailed = true }
            apply(result, toOutput: false)
            closeError()
        }
        closeInput()
    }

    /// Waits for any pipe to be ready, then writes the next chunk of input or reads what arrived.
    mutating func pump(waitingAtMost waitMilliseconds: Int32) {
        var descriptors: [pollfd] = []
        if inputOpen {
            descriptors.append(pollfd(fd: inputDescriptor, events: Int16(POLLOUT), revents: 0))
        }
        if outputOpen {
            descriptors.append(pollfd(fd: outputDescriptor, events: Int16(POLLIN), revents: 0))
        }
        if errorOpen {
            descriptors.append(pollfd(fd: errorDescriptor, events: Int16(POLLIN), revents: 0))
        }
        let result = descriptors.withUnsafeMutableBufferPointer { buffer in
            Darwin.poll(buffer.baseAddress, nfds_t(buffer.count), waitMilliseconds)
        }
        if result < 0 {
            if errno != EINTR { pipeFailed = true }
            return
        }

        for descriptor in descriptors where descriptor.revents != 0 {
            let events = descriptor.revents
            if descriptor.fd == inputDescriptor, inputOpen,
                events & Int16(POLLOUT | POLLERR | POLLHUP | POLLNVAL) != 0
            {
                writeInput()
            } else if descriptor.fd == outputDescriptor, outputOpen,
                events & Int16(POLLIN | POLLERR | POLLHUP | POLLNVAL) != 0
            {
                apply(drain(outputDescriptor, capturing: true), toOutput: true)
            } else if descriptor.fd == errorDescriptor, errorOpen,
                events & Int16(POLLIN | POLLERR | POLLHUP | POLLNVAL) != 0
            {
                apply(drain(errorDescriptor, capturing: false), toOutput: false)
            }
        }
    }

    /// Writes the next chunk of input, closing the pipe once all of it is written or the formatter stops reading.
    private mutating func writeInput() {
        let offset = inputOffset
        let written = inputData.withUnsafeBytes { bytes -> Int in
            guard let address = bytes.baseAddress else { return 0 }
            return Darwin.write(
                inputDescriptor, address.advanced(by: offset), min(bytes.count - offset, 64 * 1_024))
        }
        if written > 0 {
            inputOffset += written
            if inputOffset == inputData.count { closeInput() }
        } else if written < 0, errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK {
            return
        } else {
            closeInput()
        }
    }
}

private enum PipeDrainResult {
    case drained
    case closed
    case overflow
    case failed
}

private func setNonblocking(_ descriptor: Int32) -> Bool {
    let flags = fcntl(descriptor, F_GETFL)
    return flags >= 0 && fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) == 0
}

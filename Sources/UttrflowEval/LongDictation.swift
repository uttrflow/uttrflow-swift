// Long invented software-engineering dictations, each written once with what was meant, read and heard. See `Docs/measuring-accuracy.md`.
import Foundation
package import UttrflowCore

/// One long dictation: `{meant|read|heard}` marks a run whose three texts differ, `{meant|read}` one heard as it is read, and `{/}` a pause.
package struct LongDictation: Sendable, Equatable, Decodable, Identifiable {
    package let id: String
    /// Why the dictation exists, for whoever reads the file; never scored.
    let note: String
    /// Whether a person is asked to read it aloud; the rest are scored as text only.
    let readable: Bool
    /// The technical terms counted in the final text, each spelled as it must be written.
    package let terms: [String]
    let paragraphs: [String]

    /// Every dictation in the file, or none when it cannot be read.
    package static let all: [LongDictation] =
        Bundle.module.path(forResource: "long", ofType: "json", inDirectory: "Corpus/Long")
        .flatMap { FileManager.default.contents(atPath: $0) }
        .flatMap { try? JSONDecoder().decode([LongDictation].self, from: $0) } ?? []

    /// Which of a marked run's texts is wanted.
    private enum Form: Int {
        case meant, read, heard
    }

    /// Stand in the heard text for a pause and before each misheard word, from the private use area no transcript holds.
    static let pauseMark = "\u{E000}"
    static let misheardMark = "\u{E001}"

    /// The text the app should insert.
    package var written: String { text(.meant) }

    /// What the reader is shown: the fillers, slips and corrections as spoken, and "…" where they stop to think.
    package var prompt: String { text(.read) }

    /// The dictation as `record` and the recordings hold it.
    package var passage: TranscriptionCase {
        TranscriptionCase(
            id: id, language: .english, stressor: .technical, romanised: prompt, mustKeep: terms,
            written: written)
    }

    /// The transcript as the recogniser hands it over: windows cut as a recording is, every word timed, misheard words doubted.
    package var heard: [Transcription] {
        HeardTranscript(paragraphs.map { words(of: $0, as: .heard) }).windows()
    }

    private func text(_ form: Form) -> String {
        paragraphs.map { words(of: $0, as: form).joined(separator: " ") }.joined(separator: "\n\n")
    }

    private func words(of paragraph: String, as form: Form) -> [String] {
        let runs = paragraph.components(separatedBy: "{")
        let marked = runs.dropFirst().map { run in
            let halves = run.components(separatedBy: "}")
            let fields = halves[0].components(separatedBy: "|")
            return Self.rendered(fields, as: form) + halves.dropFirst().joined(separator: "}")
        }
        return WordTokens.words((runs.prefix(1) + marked).joined(), .display)
    }

    private static func rendered(_ fields: [String], as form: Form) -> String {
        guard fields != ["/"] else {
            return switch form {
            case .meant: ""
            case .read: "…"
            case .heard: pauseMark
            }
        }
        let text = fields[min(form.rawValue, fields.count - 1)]
        guard form == .heard, fields.count > 2, text != fields[1] else { return text }
        return WordTokens.words(text, .display).map { misheardMark + $0 }.joined(separator: " ")
    }
}

/// Which passages a corpus command reads, so the long ones are asked for by name and never join the short set.
package enum PassageSet: String, Sendable, CaseIterable {
    /// The short passages in every language.
    case standard
    /// The long software-engineering dictations meant to be read aloud.
    case long

    package var passages: [TranscriptionCase] {
        switch self {
        case .standard: TranscriptionCorpus.all
        case .long: LongDictation.all.filter(\.readable).map(\.passage)
        }
    }
}

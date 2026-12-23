import UttrflowCore

extension GrammarPolicy {
    /// The policy one request is judged under: the place's own, except that only English prose is corrected.
    static func resolved(
        for request: TransformationRequest, draft: Draft, formatter: DestinationFormatter
    ) -> GrammarPolicy {
        guard request.profile.correctsEnglish, formatter.grammar == .repair,
            request.effectiveLanguage == .english
        else { return .asSpoken }
        let words = MeaningPreservationGuard.grammarTokens(draft.text).map(\.matching)
        guard !MeaningPreservationGuard.hasRomanisedHindiWords(words) else { return .asSpoken }
        // A command typed at a prompt is notation, so no article or tense is ever repaired into it.
        let destination = request.situation.destination
        guard
            !Self.commandPlaces.contains(destination)
                || !(Self.opensCommand(words, in: destination) || Self.holdsNotation(draft.text))
        else { return .asSpoken }
        return .repair
    }

    /// A bundled program opens a command, and so may any first word that is not English.
    private static func opensCommand(_ words: [String], in destination: Destination) -> Bool {
        guard words.count >= 2, let first = words.first else { return false }
        return TechnicalLexicon.opensCommandLine(words, in: destination)
            || !(FunctionWords.holds(first) || LexicalClass.isKnownEnglishWord(first))
    }

    /// Whether the words hold a flag or a path, which only a command or code carries.
    static func holdsNotation(_ text: String) -> Bool {
        WordTokens.words(text, .display).contains {
            $0.count > 1 && ($0.hasPrefix("-") || $0.hasPrefix("/")) || TechnicalToken.classify($0) == .path
        }
    }

    /// The places a dictation can be a command line rather than a sentence.
    private static let commandPlaces: Set<Destination> = [.terminal, .codeEditor, .sqlEditor]
}

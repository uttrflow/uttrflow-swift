package import UttrflowCore

/// One part of the prompt that can be taken out alone: a rule line or a worked example.
package enum PromptElement: Hashable, Sendable {
    case contractRule(Int)
    case contractExample(Int)
    case blockRule(PromptBlockID, Int)
    case blockExample(PromptBlockID, Int)
}

extension PromptBuilder {
    /// Every rule line and worked example the prompt holds, the contract's first, then each block's in id order.
    package var elements: [PromptElement] {
        var found: [PromptElement] = Self.ruleLines(contract).indices.map { .contractRule($0) }
        found += contractExamples.indices.map { .contractExample($0) }
        for id in blocks.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            guard let block = blocks[id] else { continue }
            found += Self.ruleLines(block.rules).indices.map { .blockRule(id, $0) }
            found += block.examples.indices.map { .blockExample(id, $0) }
        }
        return found
    }

    /// This prompt without `element`, every other part unchanged.
    package func leavingOut(_ element: PromptElement) -> PromptBuilder {
        switch element {
        case .contractRule(let line):
            let shortened = Self.removingRuleLine(line, from: contract)
            // A prompt that shows one wording under both policies loses the line under both.
            let repairing = correcting.contract == contract ? shortened : correcting.contract
            return PromptBuilder(
                contract: shortened, contractExamples: contractExamples, blocks: blocks,
                correcting: Wording(contract: repairing, examples: correcting.examples))
        case .contractExample(let index):
            var examples = contractExamples
            examples.remove(at: index)
            let repairing = correcting.examples == contractExamples ? examples : correcting.examples
            return PromptBuilder(
                contract: contract, contractExamples: examples, blocks: blocks,
                correcting: Wording(contract: correcting.contract, examples: repairing))
        case .blockRule(let id, let line):
            guard let block = blocks[id] else { return self }
            return replacing(
                PromptBlock(
                    id: id, rules: Self.removingRuleLine(line, from: block.rules), examples: block.examples))
        case .blockExample(let id, let index):
            guard let block = blocks[id] else { return self }
            var examples = block.examples
            examples.remove(at: index)
            return replacing(PromptBlock(id: id, rules: block.rules, examples: examples))
        }
    }

    /// The estimated tokens the element adds to the instructions, counted from its own text.
    package func tokenCost(of element: PromptElement) -> Int {
        let text: String
        switch element {
        case .contractRule(let line): text = Self.ruleLines(contract)[line]
        case .blockRule(let id, let line): text = Self.ruleLines(blocks[id]?.rules ?? "")[line]
        case .contractExample(let index):
            text = contractExamples[index].rendered
        case .blockExample(let id, let index):
            text = blocks[id]?.examples[index].rendered ?? ""
        }
        return FoundationModelRequestBudget.estimatedTokens(in: text)
    }

    private func replacing(_ block: PromptBlock) -> PromptBuilder {
        var changed = blocks
        changed[block.id] = block
        return PromptBuilder(
            contract: contract, contractExamples: contractExamples, blocks: changed, correcting: correcting)
    }

    /// The non-blank lines of a rule text, which a leave-one-out run takes out one at a time.
    private static func ruleLines(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private static func removingRuleLine(_ line: Int, from text: String) -> String {
        var seen = -1
        return text.split(separator: "\n", omittingEmptySubsequences: false).filter { raw in
            guard !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return true }
            seen += 1
            return seen != line
        }.joined(separator: "\n")
    }

    /// Each element with the tokens it costs, largest first, then the whole; the pass-rate column needs a model run.
    package func ablationCostTable(grammar: GrammarPolicy = .asSpoken) -> String {
        // The repairing wording is a different prompt, so it is costed only when asked for.
        let shown =
            grammar == .repair
            ? PromptBuilder(
                contract: correcting.contract, contractExamples: correcting.examples, blocks: blocks,
                correcting: correcting) : self
        let rows = shown.elements.map { ($0, shown.tokenCost(of: $0)) }.sorted { $0.1 > $1.1 }
        let lines = rows.map { "\(String($0.1).padding(toLength: 6, withPad: " ", startingAt: 0))\($0.0)" }
        let total = rows.reduce(0) { $0 + $1.1 }
        return
            (["tokens element (\(grammar) wording)"] + lines + ["\(total) tokens over \(rows.count) elements"])
            .joined(separator: "\n")
    }
}

import Testing

@testable import UttrflowCore

@Suite("A value field keeps its words as spoken", .bug(id: 4453))
struct OneLineGrammarTests {
    private func grammar(_ context: AppContext, in destination: Destination) -> GrammarPolicy {
        let situation = Situation(app: context, insertion: context.insertionPoint, destination: destination)
        return DestinationFormatter.standard(for: situation).grammar
    }

    @Test("a search box and a recipient field are values, never corrected")
    func valueFieldsKeepTheirWords() {
        #expect(grammar(AppContext(accessibilityRole: "AXSearchField"), in: .plain) == .asSpoken)
        #expect(grammar(AppContext(fieldLabel: "To"), in: .email) == .asSpoken)
    }

    @Test("a one-line sentence, an email's subject and its body are corrected")
    func sentencesAreCorrected() {
        let field = AppContext(documentName: "Notes", accessibilityRole: "AXTextField")
        #expect(grammar(field, in: .document) == .repair)
        #expect(grammar(AppContext(fieldLabel: "Subject"), in: .email) == .repair)
        #expect(grammar(AppContext(documentName: "Draft"), in: .email) == .repair)
    }
}

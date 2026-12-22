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
        #expect(grammar(AppContext(fieldLabel: "Search"), in: .plain) == .asSpoken)
        let search = AppContext(accessibilityRole: "AXTextField", isMultiline: false, fieldLabel: "Search")
        #expect(grammar(search, in: .plain) == .asSpoken)
        #expect(grammar(AppContext(fieldLabel: "Name"), in: .plain) == .asSpoken)
        for label in ["Email", "Phone"] {
            let value = AppContext(accessibilityRole: "AXTextField", isMultiline: false, fieldLabel: label)
            #expect(grammar(value, in: .plain) == .asSpoken, "\(label)")
        }
    }

    @Test("a recipient field is a value even with no role reported, and in a Markdown editor")
    func recipientsAreValuesEverywhere() {
        #expect(grammar(AppContext(fieldLabel: "To"), in: .plain) == .asSpoken)
        let notes = AppContext(documentName: "notes.md", fieldLabel: "To")
        #expect(grammar(notes, in: .codeEditor) == .asSpoken)
    }

    @Test("a one-line sentence, an email's subject and its body are corrected")
    func sentencesAreCorrected() {
        let field = AppContext(documentName: "Notes", accessibilityRole: "AXTextField")
        #expect(grammar(field, in: .document) == .repair)
        #expect(grammar(AppContext(fieldLabel: "Subject"), in: .email) == .repair)
        #expect(grammar(AppContext(documentName: "Draft"), in: .email) == .repair)
    }
}

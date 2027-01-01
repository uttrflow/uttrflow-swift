import Testing

@testable import UttrflowAI
@testable import UttrflowCore

/// The open-weight tidier with its measured corrections, over a scripted model.
@Suite("LocalTidyTransformer")
struct LocalTidyTransformerTests {
    /// Finds a line likelier for each time it says "week".
    private static let prefersWeek = TidyTuning(lead: 3) { lines in
        lines.map { $0.contains("week") ? 10 : 0 }
    }

    private func tidier(
        _ tuning: TidyTuning? = prefersWeek, answering answer: String
    ) -> (tidier: LocalTidyTransformer, model: FakeCleanupModel) {
        let model = FakeCleanupModel(tuning: tuning) { _ in answer }
        return (TextTransformers.local(model), model)
    }

    private func request(_ text: String, to destination: Destination = .document) -> TransformationRequest {
        let app = AppContext(documentName: "Notes")
        return TransformationRequest(
            transcription: Transcription(text: text), context: app,
            situation: Situation(app: app, insertion: app.insertionPoint, destination: destination))
    }

    @Test("the model is asked about the repaired words, and the record says which were changed")
    func modelReadsTheRepairedWords() async throws {
        let (sut, model) = tidier(answering: "We ship next week and then we rest.")
        let result = try await sut.transform(request("we ship next weak and then we rest"))
        #expect(result.text == "We ship next week and then we rest.")
        #expect(result.producedBy == .localModel)
        #expect(model.calls.first?.text.contains("next week") == true)
        #expect(result.cleaning?.changes.first?.step == .soundAlikes)
        #expect(result.cleaning?.changes.first?.replaced == [.init(from: "weak", to: "week")])
        #expect(result.cleaning?.modelAnswers == ["We ship next week and then we rest."])
    }

    @Test("a refused answer keeps the repair in the rules' text, and the record says what was refused")
    func refusalKeepsTheRepair() async throws {
        let (sut, _) = tidier(answering: "Bananas are yellow and the moon is made of cheese.")
        let result = try await sut.transform(request("we ship next weak and then we rest"))
        #expect(result.text == "We ship next week and then we rest.")
        #expect(result.producedBy == .rules)
        #expect(result.cleaning?.refusals.map(\.engine) == ["localModel"])
    }

    @Test("a refused answer with nothing repaired goes to the next engine as before")
    func plainRefusalIsThrown() async {
        let (sut, _) = tidier(answering: "Bananas are yellow and the moon is made of cheese.")
        await #expect(throws: TransformationError.self) {
            try await sut.transform(request("the meeting is moved to monday morning"))
        }
    }

    @Test(
        "the rules answer alone in code, in one line, and for Devanagari",
        arguments: [
            ("delete the branch and push it", Destination.codeEditor), ("list all the files", .terminal),
            ("select all from users", .sqlEditor), ("total for the quarter", .spreadsheet),
            ("\u{939}\u{93E}\u{901} \u{920}\u{940}\u{915} \u{939}\u{948}", .document),
        ])
    func rulesAnswerAlone(text: String, destination: Destination) async throws {
        let (sut, model) = tidier(answering: "never read")
        let asked = request(text, to: destination)
        #expect(try await sut.transform(asked) == RuleBasedTransformer().transform(asked))
        #expect(model.calls.isEmpty)
    }

    @Test("an answer that lost a spoken \"and\" gives way to the rules")
    func lostAndGivesWay() async throws {
        let (sut, _) = tidier(answering: "We met today. We agreed on the plan.")
        let result = try await sut.transform(request("we met today and we agreed on the plan"))
        #expect(result.text == "We met today and we agreed on the plan.")
        #expect(result.producedBy == .rules)
    }

    @Test(
        "a quotation mark or an \"and\" the rules kept is a loss, and nothing else is",
        arguments: [
            ("She said yes", "She said \"yes\"", true),
            ("She said \u{201C}yes\u{201D}", "She said \"yes\"", false),
            ("One. Two.", "One and two.", true), ("One & two and three", "one and two", false),
        ])
    func losses(answer: String, ruled: String, isLoss: Bool) {
        #expect(LocalTidyTransformer.lostASaidMark(answer, against: ruled) == isLoss)
    }

    @Test("a model nobody measured answers alone, in its own capitals and about the words as heard")
    func untunedModelAnswersAlone() async throws {
        let (sut, model) = tidier(nil, answering: "We ship next Weak and then we rest.")
        let result = try await sut.transform(request("we ship next weak and then we rest"))
        #expect(result.text == "We ship next Weak and then we rest.")
        #expect(model.calls.first?.text.contains("weak") == true)
    }

    @Test("availability, budget and warming are the model's own")
    func forwardsToTheModel() async {
        let model = FakeCleanupModel(availability: .unsupportedLanguage(.hindi))
        let sut = TextTransformers.local(model)
        let plain = GenerativeTextTransformer(kind: .localModel, model: FakeCleanupModel())
        #expect(sut.kind == .localModel)
        #expect(await sut.availability(for: request("hello")) == .unsupportedLanguage(.hindi))
        #expect(sut.budget == plain.budget)
        #expect(sut.budget(for: request("hello")) == plain.budget(for: request("hello")))
        await sut.warm(for: nil)
        #expect(model.warmed.count == 1)
    }

    @Test(
        "takes the rules' capital on an everyday word at the same place in a sentence",
        arguments: [
            ("The Report is late.", "The report is late.", "The report is late."),
            ("the report is late", "The report is late.", "The report is late"),
            ("I saw paris today.", "I saw Paris today.", "I saw paris today."),
            ("One.\nTwo went Home.", "One two went home.", "One.\nTwo went home."),
            ("Send it. Now go.", "Send it now go.", "Send it. Now go."),
            ("API docs are ready.", "Api docs are ready.", "API docs are ready."),
            ("Api docs are ready.", "API docs are ready.", "API docs are ready."),
            ("THE report is late.", "The report is late.", "The report is late."),
            ("", "", ""),
        ])
    func capitals(answer: String, ruled: String, expected: String) {
        #expect(RuledCapitals.applied(to: answer, from: ruled) == expected)
    }
}

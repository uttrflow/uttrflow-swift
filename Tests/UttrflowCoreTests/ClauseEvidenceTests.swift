import Testing

@testable import UttrflowCore

@Suite("Whether the words both sides of a pause are clauses of their own")
struct ClauseEvidenceTests {
    /// One thought each, cut at "|" where a speaker might stop to think.
    private static let oneSentence = """
        the boxes are stacked | behind the counter
        we tried the cafe | your brother owns
        the gym is open | until ten at night
        he figured | the bus is faster
        my aunt noticed | the tap is dripping
        we were shocked | the hotel was empty
        the guide warned us | the path is steep
        i have no doubt | the team is ready
        it is obvious | the plan is weak
        she was certain | the door was locked
        let us pretend | the budget is fixed
        this is the tool | the engineers prefer
        i lost the pen | my grandfather gave me
        they sold the flat | the couple wanted
        the point is | the rules are clear
        he wore the jacket | his team gave him
        the faster you type | the more mistakes you make
        i need you to understand | the risk is real
        the teacher wrote down | the answer was wrong
        we ran the script | the wrong way round
        there is a rumour | the shop is closing
        the survey says | the users are happy
        the bag | the airline lost was mine
        one of the tyres | is flat
        the files are saved | on the shared drive
        the council approved | a new playground
        we are looking for | a quiet place
        she wants to rent | the flat for a year
        they named the dog | a silly name
        he handed the clerk | a wet form
        it was the year | they opened the bakery
        the shop closes | whenever the owner is tired
        we can walk there | or we can drive
        the food was cheap | but the service was slow
        i called the bank | and they fixed it
        the main thing is | the baby is healthy
        make a note | the filter needs a wash
        we met the man | the paper wrote about
        it felt like | the clock had stopped
        i have a feeling | the client is unhappy
        he was so tired | he missed the train
        he acts like | the rules are optional
        they were surprised | the ticket was so cheap
        i want to make it clear | the offer is final
        the reviewer pointed out | the chart is wrong
        """

    /// Two sentences each, cut at "|" where the first one ends.
    private static let twoSentences = """
        he broke his phone | can you lend him yours
        we fixed the fence | the garden looks tidy
        the queue was long | we left the shop
        my car is old | it needs a new battery
        the bins are full | please empty the kitchen one
        she took the keys | she will lock the office
        the talk was short | the room was warm
        our order is late | someone should call the store
        the bridge is closed | you must take the ferry
        the disk is full | we should remove the old photos
        the bread is stale | could you get a fresh loaf
        the heater is broken | everyone is cold
        i wrote the summary | it covers the main points
        """

    private static func rows(_ list: String) -> [String] { list.split(separator: "\n").map(String.init) }

    private func ends(_ row: String) throws -> Bool {
        let words = row.split(separator: " ").map(String.init)
        let cut = try #require(words.firstIndex(of: "|"))
        return ClauseEvidence.sentenceEnds(
            after: Array(words[..<cut]), before: Array(words[(cut + 1)...]))
    }

    @Test("a thought cut in the middle is not a sentence end", arguments: rows(oneSentence))
    func insideASentence(row: String) throws { #expect(try !ends(row)) }

    @Test(
        "a clause followed by a clause, a question or a request is a sentence end",
        arguments: rows(twoSentences))
    func betweenSentences(row: String) throws { #expect(try ends(row)) }

    @Test("too few words on either side decide nothing")
    func fragments() {
        #expect(
            !ClauseEvidence.sentenceEnds(after: ["utter", "flow"], before: ["the", "tea", "is", "ready"]))
        #expect(!ClauseEvidence.sentenceEnds(after: ["the", "tea", "is", "ready"], before: []))
        #expect(!ClauseEvidence.sentenceEnds(after: [], before: ["the", "tea", "is", "ready"]))
    }
}

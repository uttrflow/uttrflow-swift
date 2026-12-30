/// Everyday words that also have a software sense, read from `software-senses.json`. See `Docs/lexicon.md`.
package enum SoftwareSenses {
    /// One word.
    struct Row: DataTableRow {
        let id: String
        /// Whether the word is offered for a word it sounds like; a word that is not only shows that the talk is about software.
        let offered: Bool

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            id = try container.decode(String.self, forKey: .id)
            offered = try container.decodeIfPresent(Bool.self, forKey: .offered) ?? false
        }

        private enum Key: String, CodingKey {
            case id, offered
        }
    }

    /// The bundled rows; with none loaded nothing is offered.
    static let table = DataTable<Row>.load("software-senses", schema: 1, from: .module, fallback: [])

    /// Every listed word.
    package static let words = Set(table.rows.map(\.id))

    /// The words offered for a sound-alike, in file order.
    package static let offered = table.rows.filter(\.offered).map(\.id)
}

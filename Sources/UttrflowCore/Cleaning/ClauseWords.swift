/// The words that show where one clause ends and the next begins ("think", "someone"), read from `clause-words.json`.
enum ClauseWords {
    /// The part a word plays between two clauses.
    enum Role: String, Decodable, Sendable, CaseIterable {
        /// A verb or adjective whose object is often a clause with no "that": "she said | the build failed".
        case clauseTaker
        /// A word that ends a phrase and is often followed by the clause that fills it: "a feeling", "acts like".
        case clauseHead
        /// A noun that names a time, which a clause often follows when it is bare: "the day | we met".
        case timeNoun
        /// A verb that joins its subject to an adjective: "is ready", "looks good".
        case linkingVerb
        /// A pronoun that is a whole subject on its own: "someone".
        case subject
        /// A word that opens a subject as a determiner does: "each family".
        case quantifier
        /// A word that ties its clause to another one: "that", "so".
        case joining
    }

    /// One word and the parts it plays.
    struct Row: DataTableRow {
        let id: String
        let roles: Set<Role>
    }

    /// The words that play `role`.
    static func words(in role: Role) -> Set<String> { byRole[role] ?? [] }

    /// The bundled word list; a word is added by adding its row to `clause-words.json`.
    static let table = DataTable<Row>.load("clause-words", schema: 1, from: .module, fallback: [])

    private static let byRole = Dictionary(
        uniqueKeysWithValues: Role.allCases.map { role in
            (role, Set(table.rows.filter { $0.roles.contains(role) }.map(\.id)))
        })
}

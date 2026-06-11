import Foundation

/// Builds CSV text from cards, preserving the deck's original column
/// structure, custom fields, and row order so exports re-import cleanly.
enum ExportService {
    static let defaultColumns = ["front", "back", "notes", "tags", "difficulty", "source", "example"]

    /// Columns for a deck: the imported header order, or for decks created
    /// in-app (and cross-deck exports), the standard fields plus any custom
    /// keys in use.
    static func columns(for deck: Deck?, cards: [Card]) -> (headers: [String], mapping: [String: MappingTarget]) {
        if let deck, !deck.columnOrder.isEmpty {
            var headers = deck.columnOrder
            var mapping = deck.mapping
            // Custom keys added after import still need a column.
            let known = Set(headers)
            let extraKeys = Set(cards.flatMap { $0.customFields.keys }).subtracting(known).sorted()
            for key in extraKeys {
                headers.append(key)
                mapping[key] = .custom
            }
            return (headers, mapping)
        }

        var headers = defaultColumns
        var mapping: [String: MappingTarget] = [:]
        for (header, field) in zip(defaultColumns, CardField.allCases) {
            mapping[header] = .field(field)
        }
        let customKeys = Set(cards.flatMap { $0.customFields.keys }).sorted()
        headers.append(contentsOf: customKeys)
        for key in customKeys { mapping[key] = .custom }
        return (headers, mapping)
    }

    static func csv(for cards: [Card], deck: Deck?) -> String {
        let ordered = cards.sorted { ($0.rowIndex, $0.createdAt) < ($1.rowIndex, $1.createdAt) }
        let (headers, mapping) = columns(for: deck, cards: ordered)

        let rows = ordered.map { card in
            headers.map { header -> String in
                switch mapping[header] ?? .custom {
                case .field(let field): return value(of: field, on: card)
                case .custom: return card.customFields[header] ?? ""
                case .skip: return ""
                }
            }
        }
        return CSVExporter.makeCSV(headers: headers, rows: rows)
    }

    static func write(cards: [Card], deck: Deck?, to url: URL) throws {
        let text = csv(for: cards, deck: deck)
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    private static func value(of field: CardField, on card: Card) -> String {
        switch field {
        case .front: return card.front
        case .back: return card.back
        case .notes: return card.notes
        case .tags: return card.tags.joined(separator: ", ")
        case .difficulty: return card.difficulty
        case .source: return card.source
        case .example: return card.example
        }
    }
}

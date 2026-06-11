import Foundation
import SwiftData

/// Background importer. Runs on its own ModelActor executor so large CSV
/// files never block the main thread; saves in batches to bound memory.
@ModelActor
actor CSVImporter {
    struct Request: Sendable {
        var csv: ParsedCSV
        var mapping: [String: MappingTarget]
        var deckName: String
        var folderID: PersistentIdentifier?
    }

    static let batchSize = 500

    /// Imports the CSV, returning the number of cards created.
    /// `progress` is called on the actor with the count of rows processed.
    func runImport(_ request: Request,
                   progress: (@Sendable (Int) -> Void)? = nil) throws -> Int {
        let folder: Folder? = request.folderID.flatMap { modelContext.model(for: $0) as? Folder }

        let deck = Deck(name: request.deckName, folder: folder,
                        columnOrder: request.csv.headers, mapping: request.mapping)
        modelContext.insert(deck)

        // Resolve each column index to its destination once, up front.
        let destinations: [(index: Int, header: String, target: MappingTarget)] =
            request.csv.headers.enumerated().compactMap { index, header in
                let target = request.mapping[header] ?? .custom
                return target == .skip ? nil : (index, header, target)
            }

        var imported = 0
        for (rowIndex, row) in request.csv.rows.enumerated() {
            let card = Card(deck: deck, rowIndex: rowIndex)
            var custom: [String: String] = [:]

            for destination in destinations {
                let value = destination.index < row.count ? row[destination.index] : ""
                switch destination.target {
                case .field(let field):
                    apply(value, to: field, on: card)
                case .custom:
                    if !value.isEmpty { custom[destination.header] = value }
                case .skip:
                    break
                }
            }
            card.customFields = custom
            modelContext.insert(card)
            imported += 1

            if imported % Self.batchSize == 0 {
                try modelContext.save()
                progress?(imported)
            }
        }

        try modelContext.save()
        progress?(imported)
        return imported
    }

    private func apply(_ value: String, to field: CardField, on card: Card) {
        switch field {
        case .front: card.front = value
        case .back: card.back = value
        case .notes: card.notes = value
        case .tags: card.tags = Card.parseTags(value)
        case .difficulty: card.difficulty = value
        case .source: card.source = value
        case .example: card.example = value
        }
    }
}

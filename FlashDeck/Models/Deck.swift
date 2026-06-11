import Foundation
import SwiftData

/// A deck of flashcards, typically created from one imported CSV file.
@Model
final class Deck {
    /// Stable identity used for drag-and-drop payloads.
    var uuid: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var sortIndex: Int = 0

    /// Original CSV header names, in file order. Drives lossless export.
    var columnOrder: [String] = []

    /// JSON-encoded `[header: MappingTarget.storageValue]` recorded at import time.
    var mappingData: Data?

    var folder: Folder?

    @Relationship(deleteRule: .cascade, inverse: \Card.deck)
    var cards: [Card]? = []

    init(name: String, folder: Folder? = nil, columnOrder: [String] = [], mapping: [String: MappingTarget] = [:]) {
        self.name = name
        self.folder = folder
        self.columnOrder = columnOrder
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.mapping = mapping
    }

    var mapping: [String: MappingTarget] {
        get {
            guard let mappingData,
                  let raw = try? JSONDecoder().decode([String: String].self, from: mappingData)
            else { return [:] }
            return raw.mapValues { MappingTarget(storageValue: $0) }
        }
        set {
            mappingData = try? JSONEncoder().encode(newValue.mapValues(\.storageValue))
        }
    }

    var cardCount: Int { cards?.count ?? 0 }

    func dueCounts(asOf now: Date = .now) -> (new: Int, learning: Int, due: Int) {
        var newCount = 0, learning = 0, due = 0
        for card in cards ?? [] {
            switch card.state {
            case .new:
                newCount += 1
            case .learning, .relearning:
                if let date = card.dueDate, date <= now { learning += 1 }
            case .review:
                if let date = card.dueDate, date <= now { due += 1 }
            }
        }
        return (newCount, learning, due)
    }
}

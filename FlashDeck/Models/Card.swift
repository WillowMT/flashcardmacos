import Foundation
import SwiftData

/// A single flashcard with flexible schema: built-in fields plus arbitrary
/// custom fields preserved from the source CSV.
@Model
final class Card {
    // MARK: Content
    var front: String = ""
    var back: String = ""
    var notes: String = ""
    var tags: [String] = []
    var difficulty: String = ""
    var source: String = ""
    var example: String = ""

    /// JSON-encoded `[String: String]` of CSV columns that don't map to a
    /// built-in field. Never discarded; round-trips through export.
    var customData: Data?

    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    /// Original row position in the imported CSV, so exports preserve order.
    var rowIndex: Int = 0

    // MARK: Scheduling
    var stateRaw: String = CardState.new.rawValue
    var ease: Double = 2.5
    var intervalDays: Double = 0
    var dueDate: Date?
    var lapses: Int = 0
    var reps: Int = 0
    var stepIndex: Int = 0

    var deck: Deck?

    @Relationship(deleteRule: .cascade, inverse: \ReviewLog.card)
    var reviews: [ReviewLog]? = []

    init(front: String = "", back: String = "", deck: Deck? = nil, rowIndex: Int = 0) {
        self.front = front
        self.back = back
        self.deck = deck
        self.rowIndex = rowIndex
        self.createdAt = Date()
        self.modifiedAt = Date()
    }

    var state: CardState {
        get { CardState(rawValue: stateRaw) ?? .new }
        set { stateRaw = newValue.rawValue }
    }

    var customFields: [String: String] {
        get {
            guard let customData else { return [:] }
            return (try? JSONDecoder().decode([String: String].self, from: customData)) ?? [:]
        }
        set {
            customData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue)
        }
    }

    var tagsDisplay: String { tags.joined(separator: ", ") }

    var reviewCount: Int { reviews?.count ?? 0 }

    var successRate: Double? {
        guard let reviews, !reviews.isEmpty else { return nil }
        let successes = reviews.filter { $0.rating.isSuccess }.count
        return Double(successes) / Double(reviews.count)
    }

    func isDue(asOf now: Date = .now) -> Bool {
        guard state != .new, let dueDate else { return false }
        return dueDate <= now
    }

    /// Combined searchable text across every field, built-in and custom.
    var searchableText: String {
        var parts = [front, back, notes, difficulty, source, example, tags.joined(separator: " ")]
        parts.append(contentsOf: customFields.values)
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Splits a raw CSV tag cell on commas/semicolons into clean tags.
    static func parseTags(_ raw: String) -> [String] {
        raw.split(whereSeparator: { $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

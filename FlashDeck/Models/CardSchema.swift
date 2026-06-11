import Foundation

/// Lifecycle state of a card within the spaced repetition system.
enum CardState: String, Codable, CaseIterable, Sendable {
    case new
    case learning
    case review
    case relearning

    var displayName: String {
        switch self {
        case .new: return "New"
        case .learning: return "Learning"
        case .review: return "Review"
        case .relearning: return "Relearning"
        }
    }
}

/// The four review answers, mirroring Anki's grading scale.
enum ReviewRating: Int, Codable, CaseIterable, Sendable, Identifiable {
    case again = 1
    case hard = 2
    case good = 3
    case easy = 4

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .again: return "Again"
        case .hard: return "Hard"
        case .good: return "Good"
        case .easy: return "Easy"
        }
    }

    /// A passing answer for retention purposes is anything but "Again".
    var isSuccess: Bool { self != .again }

    /// Default keyboard shortcut (1–4).
    var keyboardKey: Character { Character("\(rawValue)") }
}

/// The built-in card fields a CSV column can map onto.
enum CardField: String, Codable, CaseIterable, Sendable, Identifiable {
    case front
    case back
    case notes
    case tags
    case difficulty
    case source
    case example

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .front: return "Front"
        case .back: return "Back"
        case .notes: return "Notes"
        case .tags: return "Tags"
        case .difficulty: return "Difficulty"
        case .source: return "Source"
        case .example: return "Example"
        }
    }
}

/// Where a CSV column's data should land during import.
enum MappingTarget: Equatable, Hashable, Sendable {
    case field(CardField)
    case custom
    case skip

    var displayName: String {
        switch self {
        case .field(let field): return field.displayName
        case .custom: return "Custom Field"
        case .skip: return "Skip"
        }
    }

    /// Stable string form persisted on the deck so exports can rebuild columns.
    var storageValue: String {
        switch self {
        case .field(let field): return field.rawValue
        case .custom: return "custom"
        case .skip: return "skip"
        }
    }

    init(storageValue: String) {
        if let field = CardField(rawValue: storageValue) {
            self = .field(field)
        } else if storageValue == "skip" {
            self = .skip
        } else {
            self = .custom
        }
    }

    static var allOptions: [MappingTarget] {
        CardField.allCases.map { .field($0) } + [.custom, .skip]
    }
}

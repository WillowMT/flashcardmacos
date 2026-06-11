import Foundation

/// Value-type view of a card's scheduling state. The engine never touches
/// SwiftData models, which keeps it pure, testable, and replaceable.
struct CardSnapshot: Equatable, Sendable {
    var state: CardState
    var ease: Double
    var intervalDays: Double
    var dueDate: Date?
    var lapses: Int
    var reps: Int
    var stepIndex: Int

    init(state: CardState = .new, ease: Double = 2.5, intervalDays: Double = 0,
         dueDate: Date? = nil, lapses: Int = 0, reps: Int = 0, stepIndex: Int = 0) {
        self.state = state
        self.ease = ease
        self.intervalDays = intervalDays
        self.dueDate = dueDate
        self.lapses = lapses
        self.reps = reps
        self.stepIndex = stepIndex
    }
}

/// The scheduler's verdict after grading a card.
struct SchedulingResult: Equatable, Sendable {
    var state: CardState
    var ease: Double
    var intervalDays: Double
    var dueDate: Date
    var lapses: Int
    var reps: Int
    var stepIndex: Int
}

/// Strategy interface for spaced repetition. Implementations must be
/// deterministic given the same inputs so previews match actual scheduling.
protocol SchedulingAlgorithm: Sendable {
    var name: String { get }

    /// Computes the next scheduling state for `card` answered with `rating` at `now`.
    func schedule(_ card: CardSnapshot, rating: ReviewRating, now: Date) -> SchedulingResult

    /// Human-readable preview of the delay a rating would produce (e.g. "10m", "4d").
    func previewLabel(for card: CardSnapshot, rating: ReviewRating, now: Date) -> String
}

extension SchedulingAlgorithm {
    func previewLabel(for card: CardSnapshot, rating: ReviewRating, now: Date) -> String {
        let result = schedule(card, rating: rating, now: now)
        return Self.format(interval: result.dueDate.timeIntervalSince(now))
    }

    static func format(interval: TimeInterval) -> String {
        let minute = 60.0, hour = 3600.0, day = 86400.0
        switch interval {
        case ..<hour:
            return "\(max(1, Int((interval / minute).rounded())))m"
        case ..<day:
            return "\(Int((interval / hour).rounded()))h"
        case ..<(day * 30):
            return "\(Int((interval / day).rounded()))d"
        case ..<(day * 365):
            return String(format: "%.1fmo", interval / (day * 30.44))
        default:
            return String(format: "%.1fy", interval / (day * 365.25))
        }
    }
}

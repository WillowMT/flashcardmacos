import Foundation
import SwiftUI

extension Notification.Name {
    /// Posted after reviews or bulk edits so statistics views refresh live.
    static let flashDeckDataChanged = Notification.Name("flashDeckDataChanged")
}

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }

    func adding(days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self) ?? self
    }
}

extension Double {
    var asPercent: String {
        self.formatted(.percent.precision(.fractionLength(0)))
    }
}

extension Card {
    /// Compact "due" description for table cells: "now", "in 3 days", etc.
    var dueDescription: String {
        guard state != .new else { return "—" }
        guard let dueDate else { return "—" }
        if dueDate <= .now { return "now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: dueDate, relativeTo: .now)
    }
}

extension CardState {
    var tint: Color {
        switch self {
        case .new: return .blue
        case .learning: return .orange
        case .review: return .green
        case .relearning: return .red
        }
    }
}

extension ReviewRating {
    var tint: Color {
        switch self {
        case .again: return .red
        case .hard: return .orange
        case .good: return .green
        case .easy: return .blue
        }
    }
}

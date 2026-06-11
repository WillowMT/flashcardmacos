import Foundation

/// Value-type input for the statistics engine — one per historical review.
struct ReviewSample: Sendable, Equatable {
    var date: Date
    var rating: ReviewRating
    var stateBefore: CardState
}

/// Value-type input describing a card's current scheduling, for forecasts.
struct DueSample: Sendable, Equatable {
    var state: CardState
    var dueDate: Date?
}

/// All dashboard metrics, computed in one pass over the samples.
struct StudyStatistics: Sendable, Equatable {
    var reviewsToday = 0
    var reviewsThisWeek = 0
    var reviewsThisMonth = 0
    var totalReviews = 0
    var retentionRate: Double?        // success rate on review-state cards
    var successRate: Double?          // success rate across all reviews
    var averageQuality: Double?       // mean rating value, 1...4
    var streakDays = 0
    var newCardsCompletedToday = 0
    var dueNow = 0
    var newRemaining = 0
    var reviewsPerDay: [Date: Int] = [:]          // heatmap, by start-of-day
    var ratingCounts: [ReviewRating: Int] = [:]   // answer distribution
    var forecast: [Date: Int] = [:]               // upcoming due, by day
}

/// Pure statistics computations. No SwiftData, no UI — fully unit-testable.
enum StatisticsEngine {
    static func compute(reviews: [ReviewSample], cards: [DueSample],
                        now: Date = .now, calendar: Calendar = .current,
                        forecastDays: Int = 30) -> StudyStatistics {
        var stats = StudyStatistics()
        let startOfToday = calendar.startOfDay(for: now)
        let startOfWeek = calendar.date(byAdding: .day, value: -6, to: startOfToday)!
        let startOfMonth = calendar.date(byAdding: .day, value: -29, to: startOfToday)!

        var successes = 0
        var reviewStateTotal = 0
        var reviewStateSuccesses = 0
        var qualitySum = 0

        for sample in reviews {
            stats.totalReviews += 1
            qualitySum += sample.rating.rawValue
            if sample.rating.isSuccess { successes += 1 }
            if sample.stateBefore == .review {
                reviewStateTotal += 1
                if sample.rating.isSuccess { reviewStateSuccesses += 1 }
            }

            let day = calendar.startOfDay(for: sample.date)
            stats.reviewsPerDay[day, default: 0] += 1
            stats.ratingCounts[sample.rating, default: 0] += 1

            if sample.date >= startOfToday {
                stats.reviewsToday += 1
                if sample.stateBefore == .new { stats.newCardsCompletedToday += 1 }
            }
            if sample.date >= startOfWeek { stats.reviewsThisWeek += 1 }
            if sample.date >= startOfMonth { stats.reviewsThisMonth += 1 }
        }

        if stats.totalReviews > 0 {
            stats.successRate = Double(successes) / Double(stats.totalReviews)
            stats.averageQuality = Double(qualitySum) / Double(stats.totalReviews)
        }
        if reviewStateTotal > 0 {
            stats.retentionRate = Double(reviewStateSuccesses) / Double(reviewStateTotal)
        }

        stats.streakDays = streak(reviewDays: Set(stats.reviewsPerDay.keys),
                                  now: now, calendar: calendar)

        let forecastEnd = calendar.date(byAdding: .day, value: forecastDays, to: startOfToday)!
        for card in cards {
            switch card.state {
            case .new:
                stats.newRemaining += 1
            case .learning, .relearning, .review:
                guard let due = card.dueDate else { continue }
                if due <= now { stats.dueNow += 1 }
                if due < forecastEnd {
                    // Overdue cards land in today's forecast bucket.
                    let day = max(startOfToday, calendar.startOfDay(for: due))
                    stats.forecast[day, default: 0] += 1
                }
            }
        }

        return stats
    }

    /// Consecutive days with at least one review, counting back from today
    /// (or yesterday, so an unfinished today doesn't break the streak).
    static func streak(reviewDays: Set<Date>, now: Date, calendar: Calendar = .current) -> Int {
        let today = calendar.startOfDay(for: now)
        var cursor = today
        if !reviewDays.contains(cursor) {
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
            guard reviewDays.contains(cursor) else { return 0 }
        }
        var count = 0
        while reviewDays.contains(cursor) {
            count += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        return count
    }
}

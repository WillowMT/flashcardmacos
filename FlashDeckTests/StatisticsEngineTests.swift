import XCTest
@testable import FlashDeck

final class StatisticsEngineTests: XCTestCase {
    let calendar = Calendar.current
    lazy var now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 12, hour: 15))!

    private func sample(daysAgo: Int, rating: ReviewRating = .good,
                        stateBefore: CardState = .review) -> ReviewSample {
        ReviewSample(date: calendar.date(byAdding: .day, value: -daysAgo, to: now)!,
                     rating: rating, stateBefore: stateBefore)
    }

    func testPeriodCounts() {
        let reviews = [
            sample(daysAgo: 0), sample(daysAgo: 0),
            sample(daysAgo: 3),
            sample(daysAgo: 10),
            sample(daysAgo: 45),
        ]
        let stats = StatisticsEngine.compute(reviews: reviews, cards: [], now: now)
        XCTAssertEqual(stats.reviewsToday, 2)
        XCTAssertEqual(stats.reviewsThisWeek, 3)
        XCTAssertEqual(stats.reviewsThisMonth, 4)
        XCTAssertEqual(stats.totalReviews, 5)
    }

    func testRetentionCountsOnlyReviewStateAnswers() {
        let reviews = [
            sample(daysAgo: 1, rating: .good, stateBefore: .review),
            sample(daysAgo: 1, rating: .again, stateBefore: .review),
            sample(daysAgo: 1, rating: .again, stateBefore: .new), // excluded from retention
        ]
        let stats = StatisticsEngine.compute(reviews: reviews, cards: [], now: now)
        XCTAssertEqual(stats.retentionRate!, 0.5, accuracy: 0.0001)
        XCTAssertEqual(stats.successRate!, 1.0 / 3.0, accuracy: 0.0001)
    }

    func testAverageQuality() {
        let reviews = [
            sample(daysAgo: 0, rating: .again),
            sample(daysAgo: 0, rating: .easy),
        ]
        let stats = StatisticsEngine.compute(reviews: reviews, cards: [], now: now)
        XCTAssertEqual(stats.averageQuality!, 2.5, accuracy: 0.0001)
    }

    func testStreakCountsConsecutiveDays() {
        let reviews = [sample(daysAgo: 0), sample(daysAgo: 1), sample(daysAgo: 2), sample(daysAgo: 5)]
        let stats = StatisticsEngine.compute(reviews: reviews, cards: [], now: now)
        XCTAssertEqual(stats.streakDays, 3)
    }

    func testStreakSurvivesAnUnfinishedToday() {
        let reviews = [sample(daysAgo: 1), sample(daysAgo: 2)]
        let stats = StatisticsEngine.compute(reviews: reviews, cards: [], now: now)
        XCTAssertEqual(stats.streakDays, 2)
    }

    func testBrokenStreakIsZero() {
        let reviews = [sample(daysAgo: 3)]
        let stats = StatisticsEngine.compute(reviews: reviews, cards: [], now: now)
        XCTAssertEqual(stats.streakDays, 0)
    }

    func testForecastBucketsOverdueIntoToday() {
        let cards = [
            DueSample(state: .review, dueDate: calendar.date(byAdding: .day, value: -2, to: now)),
            DueSample(state: .review, dueDate: calendar.date(byAdding: .day, value: 3, to: now)),
            DueSample(state: .review, dueDate: calendar.date(byAdding: .day, value: 60, to: now)), // beyond window
            DueSample(state: .new, dueDate: nil),
        ]
        let stats = StatisticsEngine.compute(reviews: [], cards: cards, now: now)
        let today = calendar.startOfDay(for: now)
        XCTAssertEqual(stats.forecast[today], 1)
        XCTAssertEqual(stats.forecast.values.reduce(0, +), 2)
        XCTAssertEqual(stats.dueNow, 1)
        XCTAssertEqual(stats.newRemaining, 1)
    }

    func testRatingDistribution() {
        let reviews = [
            sample(daysAgo: 0, rating: .good),
            sample(daysAgo: 0, rating: .good),
            sample(daysAgo: 0, rating: .hard),
        ]
        let stats = StatisticsEngine.compute(reviews: reviews, cards: [], now: now)
        XCTAssertEqual(stats.ratingCounts[.good], 2)
        XCTAssertEqual(stats.ratingCounts[.hard], 1)
        XCTAssertNil(stats.ratingCounts[.again])
    }
}

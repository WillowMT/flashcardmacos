import XCTest
@testable import FlashDeck

final class SM2SchedulerTests: XCTestCase {
    let scheduler = SM2Scheduler()
    let now = Date(timeIntervalSince1970: 1_750_000_000)

    func testNewCardGoodEntersSecondLearningStep() {
        let result = scheduler.schedule(CardSnapshot(), rating: .good, now: now)
        XCTAssertEqual(result.state, .learning)
        XCTAssertEqual(result.stepIndex, 1)
        XCTAssertEqual(result.dueDate, now.addingTimeInterval(600))
        XCTAssertEqual(result.reps, 1)
    }

    func testNewCardAgainStaysOnFirstStep() {
        let result = scheduler.schedule(CardSnapshot(), rating: .again, now: now)
        XCTAssertEqual(result.state, .learning)
        XCTAssertEqual(result.stepIndex, 0)
        XCTAssertEqual(result.dueDate, now.addingTimeInterval(60))
    }

    func testNewCardEasyGraduatesImmediately() {
        let result = scheduler.schedule(CardSnapshot(), rating: .easy, now: now)
        XCTAssertEqual(result.state, .review)
        XCTAssertEqual(result.intervalDays, 4)
        XCTAssertEqual(result.dueDate, now.addingTimeInterval(4 * 86400))
    }

    func testLastLearningStepGoodGraduatesAtOneDay() {
        let card = CardSnapshot(state: .learning, reps: 1, stepIndex: 1)
        let result = scheduler.schedule(card, rating: .good, now: now)
        XCTAssertEqual(result.state, .review)
        XCTAssertEqual(result.intervalDays, 1)
    }

    func testReviewGoodMultipliesByEase() {
        let card = CardSnapshot(state: .review, ease: 2.5, intervalDays: 10, reps: 5)
        let result = scheduler.schedule(card, rating: .good, now: now)
        XCTAssertEqual(result.intervalDays, 25)
        XCTAssertEqual(result.ease, 2.5)
        XCTAssertEqual(result.state, .review)
    }

    func testReviewHardUsesHardMultiplierAndDropsEase() {
        let card = CardSnapshot(state: .review, ease: 2.5, intervalDays: 10)
        let result = scheduler.schedule(card, rating: .hard, now: now)
        XCTAssertEqual(result.intervalDays, 12)
        XCTAssertEqual(result.ease, 2.35, accuracy: 0.0001)
    }

    func testReviewEasyAppliesBonusAndRaisesEase() {
        let card = CardSnapshot(state: .review, ease: 2.5, intervalDays: 10)
        let result = scheduler.schedule(card, rating: .easy, now: now)
        XCTAssertEqual(result.intervalDays, (10 * 2.5 * 1.3).rounded())
        XCTAssertEqual(result.ease, 2.65, accuracy: 0.0001)
    }

    func testReviewAgainIsALapse() {
        let card = CardSnapshot(state: .review, ease: 2.5, intervalDays: 20, lapses: 1)
        let result = scheduler.schedule(card, rating: .again, now: now)
        XCTAssertEqual(result.state, .relearning)
        XCTAssertEqual(result.lapses, 2)
        XCTAssertEqual(result.ease, 2.3, accuracy: 0.0001)
        XCTAssertEqual(result.intervalDays, 4) // 20% of 20
        XCTAssertEqual(result.dueDate, now.addingTimeInterval(600))
    }

    func testEaseNeverDropsBelowFloor() {
        var card = CardSnapshot(state: .review, ease: 1.35, intervalDays: 5)
        let result = scheduler.schedule(card, rating: .again, now: now)
        XCTAssertEqual(result.ease, 1.3, accuracy: 0.0001)

        card.ease = 1.3
        let hard = scheduler.schedule(card, rating: .hard, now: now)
        XCTAssertEqual(hard.ease, 1.3, accuracy: 0.0001)
    }

    func testRelearningGoodGraduatesWithLapsedInterval() {
        let card = CardSnapshot(state: .relearning, ease: 2.3, intervalDays: 4, lapses: 2, stepIndex: 0)
        let result = scheduler.schedule(card, rating: .good, now: now)
        XCTAssertEqual(result.state, .review)
        XCTAssertEqual(result.intervalDays, 4)
    }

    func testIntervalIsCappedAtMaximum() {
        let card = CardSnapshot(state: .review, ease: 2.5, intervalDays: 30000)
        let result = scheduler.schedule(card, rating: .good, now: now)
        XCTAssertEqual(result.intervalDays, 36500)
    }

    func testPreviewLabels() {
        XCTAssertEqual(scheduler.previewLabel(for: CardSnapshot(), rating: .again, now: now), "1m")
        XCTAssertEqual(scheduler.previewLabel(for: CardSnapshot(), rating: .good, now: now), "10m")
        XCTAssertEqual(scheduler.previewLabel(for: CardSnapshot(), rating: .easy, now: now), "4d")
    }
}

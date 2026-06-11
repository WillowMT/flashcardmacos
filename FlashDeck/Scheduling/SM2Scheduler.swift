import Foundation

/// Anki-flavored SM-2 scheduler.
///
/// New/relearning cards move through short "learning steps" before graduating
/// to day-based review intervals that grow with an ease factor. Failing a
/// review card is a lapse: ease drops, the card relearns, and its interval is
/// cut. Deterministic (no fuzz) so previews and tests are exact.
struct SM2Scheduler: SchedulingAlgorithm {
    let name = "SM-2"

    struct Configuration: Sendable {
        var learningSteps: [TimeInterval] = [60, 600]          // 1m, 10m
        var relearningSteps: [TimeInterval] = [600]            // 10m
        var graduatingIntervalDays: Double = 1
        var easyIntervalDays: Double = 4
        var startingEase: Double = 2.5
        var minimumEase: Double = 1.3
        var easyBonus: Double = 1.3
        var hardMultiplier: Double = 1.2
        var lapseEasePenalty: Double = 0.2
        var hardEasePenalty: Double = 0.15
        var easyEaseBonus: Double = 0.15
        var lapseIntervalFactor: Double = 0.2
        var minimumLapseIntervalDays: Double = 1
        var maximumIntervalDays: Double = 36500
    }

    var config: Configuration

    init(config: Configuration = Configuration()) {
        self.config = config
    }

    func schedule(_ card: CardSnapshot, rating: ReviewRating, now: Date) -> SchedulingResult {
        switch card.state {
        case .new, .learning:
            return scheduleLearning(card, rating: rating, now: now, steps: config.learningSteps)
        case .relearning:
            return scheduleRelearning(card, rating: rating, now: now)
        case .review:
            return scheduleReview(card, rating: rating, now: now)
        }
    }

    // MARK: - Learning

    private func scheduleLearning(_ card: CardSnapshot, rating: ReviewRating, now: Date,
                                  steps: [TimeInterval]) -> SchedulingResult {
        let reps = card.reps + 1
        let ease = card.state == .new ? config.startingEase : card.ease

        switch rating {
        case .again:
            return inStep(card, state: .learning, stepIndex: 0, steps: steps,
                          ease: ease, reps: reps, now: now)
        case .hard:
            // Repeat the current step.
            let index = min(card.state == .new ? 0 : card.stepIndex, steps.count - 1)
            return inStep(card, state: .learning, stepIndex: index, steps: steps,
                          ease: ease, reps: reps, now: now)
        case .good:
            let nextIndex = card.state == .new ? 1 : card.stepIndex + 1
            if nextIndex >= steps.count {
                return graduate(card, intervalDays: config.graduatingIntervalDays,
                                ease: ease, reps: reps, now: now)
            }
            return inStep(card, state: .learning, stepIndex: nextIndex, steps: steps,
                          ease: ease, reps: reps, now: now)
        case .easy:
            return graduate(card, intervalDays: config.easyIntervalDays,
                            ease: ease, reps: reps, now: now)
        }
    }

    private func scheduleRelearning(_ card: CardSnapshot, rating: ReviewRating, now: Date) -> SchedulingResult {
        let steps = config.relearningSteps
        let reps = card.reps + 1

        switch rating {
        case .again:
            return inStep(card, state: .relearning, stepIndex: 0, steps: steps,
                          ease: card.ease, reps: reps, now: now)
        case .hard:
            let index = min(card.stepIndex, steps.count - 1)
            return inStep(card, state: .relearning, stepIndex: index, steps: steps,
                          ease: card.ease, reps: reps, now: now)
        case .good, .easy:
            let nextIndex = card.stepIndex + 1
            if rating == .easy || nextIndex >= steps.count {
                // Graduate back to review with the lapsed interval already stored.
                let interval = max(config.minimumLapseIntervalDays, card.intervalDays)
                return graduate(card, intervalDays: interval, ease: card.ease, reps: reps, now: now)
            }
            return inStep(card, state: .relearning, stepIndex: nextIndex, steps: steps,
                          ease: card.ease, reps: reps, now: now)
        }
    }

    // MARK: - Review

    private func scheduleReview(_ card: CardSnapshot, rating: ReviewRating, now: Date) -> SchedulingResult {
        let reps = card.reps + 1
        let interval = max(1, card.intervalDays)

        switch rating {
        case .again:
            let ease = max(config.minimumEase, card.ease - config.lapseEasePenalty)
            let lapsedInterval = max(config.minimumLapseIntervalDays,
                                     interval * config.lapseIntervalFactor)
            let stepDelay = config.relearningSteps.first ?? 600
            return SchedulingResult(state: .relearning, ease: ease,
                                    intervalDays: lapsedInterval,
                                    dueDate: now.addingTimeInterval(stepDelay),
                                    lapses: card.lapses + 1, reps: reps, stepIndex: 0)
        case .hard:
            let ease = max(config.minimumEase, card.ease - config.hardEasePenalty)
            let next = clampInterval(interval * config.hardMultiplier)
            return reviewResult(card, intervalDays: next, ease: ease, reps: reps, now: now)
        case .good:
            let next = clampInterval(interval * card.ease)
            return reviewResult(card, intervalDays: next, ease: card.ease, reps: reps, now: now)
        case .easy:
            let ease = card.ease + config.easyEaseBonus
            let next = clampInterval(interval * card.ease * config.easyBonus)
            return reviewResult(card, intervalDays: next, ease: ease, reps: reps, now: now)
        }
    }

    // MARK: - Helpers

    private func inStep(_ card: CardSnapshot, state: CardState, stepIndex: Int,
                        steps: [TimeInterval], ease: Double, reps: Int, now: Date) -> SchedulingResult {
        let index = min(stepIndex, max(0, steps.count - 1))
        let delay = steps.isEmpty ? 60 : steps[index]
        return SchedulingResult(state: state, ease: ease, intervalDays: card.intervalDays,
                                dueDate: now.addingTimeInterval(delay),
                                lapses: card.lapses, reps: reps, stepIndex: index)
    }

    private func graduate(_ card: CardSnapshot, intervalDays: Double, ease: Double,
                          reps: Int, now: Date) -> SchedulingResult {
        let interval = clampInterval(intervalDays)
        return SchedulingResult(state: .review, ease: ease, intervalDays: interval,
                                dueDate: now.addingTimeInterval(interval * 86400),
                                lapses: card.lapses, reps: reps, stepIndex: 0)
    }

    private func reviewResult(_ card: CardSnapshot, intervalDays: Double, ease: Double,
                              reps: Int, now: Date) -> SchedulingResult {
        SchedulingResult(state: .review, ease: ease, intervalDays: intervalDays,
                         dueDate: now.addingTimeInterval(intervalDays * 86400),
                         lapses: card.lapses, reps: reps, stepIndex: 0)
    }

    private func clampInterval(_ days: Double) -> Double {
        min(config.maximumIntervalDays, max(1, days.rounded()))
    }
}

extension CardSnapshot {
    init(card: Card) {
        self.init(state: card.state, ease: card.ease, intervalDays: card.intervalDays,
                  dueDate: card.dueDate, lapses: card.lapses, reps: card.reps,
                  stepIndex: card.stepIndex)
    }
}

extension Card {
    func apply(_ result: SchedulingResult) {
        state = result.state
        ease = result.ease
        intervalDays = result.intervalDays
        dueDate = result.dueDate
        lapses = result.lapses
        reps = result.reps
        stepIndex = result.stepIndex
        modifiedAt = .now
    }
}

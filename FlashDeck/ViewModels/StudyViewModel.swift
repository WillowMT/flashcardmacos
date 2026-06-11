import Foundation
import Observation
import SwiftData

/// Drives a study session for one deck: builds the queue of due/new cards,
/// flips, grades through the scheduling engine, and logs reviews.
@MainActor
@Observable
final class StudyViewModel {
    let deck: Deck
    private let context: ModelContext
    private let scheduler: any SchedulingAlgorithm

    private(set) var queue: [Card] = []
    private(set) var current: Card?
    var isRevealed = false
    private(set) var sessionReviews = 0
    private(set) var isFinished = false
    private var cardShownAt = Date()

    init(deck: Deck, context: ModelContext, scheduler: any SchedulingAlgorithm = SM2Scheduler()) {
        self.deck = deck
        self.context = context
        self.scheduler = scheduler
    }

    var remainingCounts: (new: Int, learning: Int, due: Int) {
        var new = 0, learning = 0, due = 0
        for card in queue + (current.map { [$0] } ?? []) {
            switch card.state {
            case .new: new += 1
            case .learning, .relearning: learning += 1
            case .review: due += 1
            }
        }
        return (new, learning, due)
    }

    func start(newCardLimit: Int) {
        let now = Date()
        let cards = deck.cards ?? []

        let learning = cards
            .filter { ($0.state == .learning || $0.state == .relearning) && $0.isDue(asOf: now) }
            .sorted { ($0.dueDate ?? now) < ($1.dueDate ?? now) }
        let review = cards
            .filter { $0.state == .review && $0.isDue(asOf: now) }
            .sorted { ($0.dueDate ?? now) < ($1.dueDate ?? now) }
        let fresh = cards
            .filter { $0.state == .new }
            .sorted { ($0.rowIndex, $0.createdAt) < ($1.rowIndex, $1.createdAt) }
            .prefix(max(0, newCardLimit))

        queue = learning + review + Array(fresh)
        sessionReviews = 0
        isFinished = queue.isEmpty
        advance()
    }

    func flip() {
        guard current != nil else { return }
        isRevealed.toggle()
    }

    func previewLabel(for rating: ReviewRating) -> String {
        guard let card = current else { return "" }
        return scheduler.previewLabel(for: CardSnapshot(card: card), rating: rating, now: .now)
    }

    func rate(_ rating: ReviewRating) {
        guard let card = current, isRevealed else { return }
        let now = Date()
        let before = CardSnapshot(card: card)
        let result = scheduler.schedule(before, rating: rating, now: now)

        let log = ReviewLog(card: card, date: now, rating: rating,
                            stateBefore: before.state,
                            intervalBefore: before.intervalDays,
                            intervalAfter: result.intervalDays,
                            easeAfter: result.ease,
                            secondsElapsed: now.timeIntervalSince(cardShownAt))
        context.insert(log)
        card.apply(result)
        try? context.save()

        sessionReviews += 1

        // Cards still in a learning step come back later in this session.
        if result.state == .learning || result.state == .relearning {
            queue.append(card)
        }
        advance()
        NotificationCenter.default.post(name: .flashDeckDataChanged, object: nil)
    }

    private func advance() {
        isRevealed = false
        cardShownAt = Date()
        guard !queue.isEmpty else {
            current = nil
            isFinished = true
            return
        }
        current = queue.removeFirst()
    }
}

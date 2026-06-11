import Foundation
import Observation
import SwiftData

/// Loads review history and card scheduling state for a scope (one deck or
/// the whole library) and feeds the pure StatisticsEngine. Refreshed by views
/// on appear and whenever `.flashDeckDataChanged` fires, so numbers are live.
@MainActor
@Observable
final class StatisticsViewModel {
    enum Scope {
        case library
        case deck(PersistentIdentifier)
    }

    var scope: Scope
    private let context: ModelContext
    private(set) var stats = StudyStatistics()

    init(scope: Scope, context: ModelContext) {
        self.scope = scope
        self.context = context
    }

    func refresh() {
        let reviews: [ReviewSample]
        let cards: [DueSample]

        switch scope {
        case .library:
            let logs = (try? context.fetch(FetchDescriptor<ReviewLog>())) ?? []
            reviews = logs.map { ReviewSample(date: $0.date, rating: $0.rating, stateBefore: $0.stateBefore) }
            let all = (try? context.fetch(FetchDescriptor<Card>())) ?? []
            cards = all.map { DueSample(state: $0.state, dueDate: $0.dueDate) }
        case .deck(let id):
            guard let deck = context.model(for: id) as? Deck else {
                stats = StudyStatistics()
                return
            }
            let deckCards = deck.cards ?? []
            reviews = deckCards.flatMap { card in
                (card.reviews ?? []).map {
                    ReviewSample(date: $0.date, rating: $0.rating, stateBefore: $0.stateBefore)
                }
            }
            cards = deckCards.map { DueSample(state: $0.state, dueDate: $0.dueDate) }
        }

        stats = StatisticsEngine.compute(reviews: reviews, cards: cards)
    }
}

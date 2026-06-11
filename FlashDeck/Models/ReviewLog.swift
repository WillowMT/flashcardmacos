import Foundation
import SwiftData

/// One historical review of a card. Powers retention stats, streaks, and heatmaps.
@Model
final class ReviewLog {
    var date: Date = Date()
    var ratingRaw: Int = ReviewRating.good.rawValue
    var stateBeforeRaw: String = CardState.new.rawValue
    var intervalBeforeDays: Double = 0
    var intervalAfterDays: Double = 0
    var easeAfter: Double = 2.5
    var secondsElapsed: Double = 0

    var card: Card?

    init(card: Card?, date: Date, rating: ReviewRating, stateBefore: CardState,
         intervalBefore: Double, intervalAfter: Double, easeAfter: Double, secondsElapsed: Double = 0) {
        self.card = card
        self.date = date
        self.ratingRaw = rating.rawValue
        self.stateBeforeRaw = stateBefore.rawValue
        self.intervalBeforeDays = intervalBefore
        self.intervalAfterDays = intervalAfter
        self.easeAfter = easeAfter
        self.secondsElapsed = secondsElapsed
    }

    var rating: ReviewRating {
        ReviewRating(rawValue: ratingRaw) ?? .good
    }

    var stateBefore: CardState {
        CardState(rawValue: stateBeforeRaw) ?? .new
    }
}

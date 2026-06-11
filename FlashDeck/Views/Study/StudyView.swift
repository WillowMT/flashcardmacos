import SwiftData
import SwiftUI

/// Focused study session for one deck: one card at a time, spaced repetition
/// grading, keyboard-first (space to flip, 1–4 to grade).
struct StudyView: View {
    let deck: Deck

    @Environment(\.modelContext) private var context
    @AppStorage("newCardsPerDay") private var newCardsPerDay = 20
    @State private var viewModel: StudyViewModel?

    var body: some View {
        Group {
            if let viewModel {
                session(viewModel)
            } else {
                ProgressView()
            }
        }
        .task {
            if viewModel == nil {
                let model = StudyViewModel(deck: deck, context: context)
                model.start(newCardLimit: newCardsPerDay)
                viewModel = model
            }
        }
    }

    @ViewBuilder
    private func session(_ viewModel: StudyViewModel) -> some View {
        if let card = viewModel.current {
            VStack(spacing: 0) {
                countsHeader(viewModel)
                    .padding(.top, 12)

                FlipCardView(card: card, isRevealed: viewModel.isRevealed)
                    .padding(.horizontal, 48)
                    .padding(.vertical, 24)
                    .contentShape(Rectangle())
                    .onTapGesture { viewModel.flip() }

                controls(viewModel)
                    .padding(.bottom, 28)
            }
            .background(.background)
        } else {
            finishedView(viewModel)
        }
    }

    private func countsHeader(_ viewModel: StudyViewModel) -> some View {
        let counts = viewModel.remainingCounts
        return HStack(spacing: 14) {
            countBadge("New", count: counts.new, color: .blue)
            countBadge("Learning", count: counts.learning, color: .orange)
            countBadge("Due", count: counts.due, color: .green)
            Spacer()
            Text("\(viewModel.sessionReviews) reviewed")
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 48)
        .accessibilityElement(children: .combine)
    }

    private func countBadge(_ label: String, count: Int, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text("\(count)")
                .font(.callout.weight(.semibold))
                .monospacedDigit()
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .accessibilityLabel("\(count) \(label) cards")
    }

    @ViewBuilder
    private func controls(_ viewModel: StudyViewModel) -> some View {
        if viewModel.isRevealed {
            HStack(spacing: 12) {
                ForEach(ReviewRating.allCases) { rating in
                    ratingButton(rating, viewModel: viewModel)
                }
            }
            .frame(maxWidth: 640)
        } else {
            Button {
                viewModel.flip()
            } label: {
                Text("Show Answer")
                    .font(.headline)
                    .frame(maxWidth: 320)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.space, modifiers: [])
            .help("Show Answer (Space)")
        }
    }

    private func ratingButton(_ rating: ReviewRating, viewModel: StudyViewModel) -> some View {
        Button {
            viewModel.rate(rating)
        } label: {
            VStack(spacing: 3) {
                Text(rating.displayName)
                    .font(.headline)
                Text(viewModel.previewLabel(for: rating))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .tint(rating.tint)
        .keyboardShortcut(KeyEquivalent(rating.keyboardKey), modifiers: [])
        .help("\(rating.displayName) (\(rating.rawValue))")
        .accessibilityLabel("\(rating.displayName), next review \(viewModel.previewLabel(for: rating))")
    }

    private func finishedView(_ viewModel: StudyViewModel) -> some View {
        ContentUnavailableView {
            Label("All Caught Up", systemImage: "checkmark.seal")
        } description: {
            Text(viewModel.sessionReviews > 0
                 ? "You reviewed \(viewModel.sessionReviews) card(s) this session. Nothing more is due right now."
                 : "Nothing is due in this deck right now. Come back later, or browse the deck to add cards.")
        } actions: {
            Button("Check Again") {
                viewModel.start(newCardLimit: newCardsPerDay)
            }
        }
    }
}

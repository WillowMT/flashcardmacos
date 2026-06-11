import SwiftUI

/// Animatable 3D flip. Driving `angle` through 0→180 rotates both faces in
/// lockstep; each face is only visible on its own side of 90°, and the back
/// face is pre-rotated 180° so its text reads correctly once flipped.
private struct FlipFace: ViewModifier, Animatable {
    var angle: Double
    var isBack: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .accessibilityHidden(!isVisible)
            .rotation3DEffect(.degrees(isBack ? angle - 180 : angle),
                              axis: (x: 0, y: 1, z: 0),
                              perspective: 0.45)
    }

    private var isVisible: Bool { isBack ? angle >= 90 : angle < 90 }
}

/// The flashcard in study mode: front prompt, back with answer + metadata,
/// premium spring flip (or a crossfade when Reduce Motion is on).
struct FlipCardView: View {
    let card: Card
    let isRevealed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            face { frontContent }
                .modifier(FlipFace(angle: angle, isBack: false))
            face { backContent }
                .modifier(FlipFace(angle: angle, isBack: true))
        }
        .animation(flipAnimation, value: isRevealed)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isRevealed ? "Answer: \(card.back)" : "Question: \(card.front)")
        .accessibilityHint(isRevealed ? "Choose a rating" : "Press space to reveal the answer")
    }

    private var angle: Double { isRevealed ? 180 : 0 }

    private var flipAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.18)
            : .spring(response: 0.45, dampingFraction: 0.82)
    }

    private func face<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: 640, maxHeight: 460)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.separator, lineWidth: 1)
            }
    }

    // MARK: - Faces

    private var frontContent: some View {
        VStack(spacing: 16) {
            Text(card.front)
                .font(.system(size: 34, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.4)
                .textSelection(.enabled)
            if !card.tags.isEmpty {
                tagRow
            }
        }
        .padding(40)
    }

    private var backContent: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text(card.front)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Divider().frame(maxWidth: 220)

                Text(card.back)
                    .font(.system(size: 28, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)

                if !card.notes.isEmpty {
                    metadataBlock(title: "Notes", text: card.notes)
                }
                if !card.example.isEmpty {
                    metadataBlock(title: "Example", text: card.example)
                }
                ForEach(card.customFields.keys.sorted(), id: \.self) { key in
                    if let value = card.customFields[key], !value.isEmpty {
                        metadataBlock(title: key, text: value)
                    }
                }
                if !card.source.isEmpty {
                    Text(card.source)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                if !card.tags.isEmpty {
                    tagRow
                }
            }
            .frame(maxWidth: .infinity)
            .padding(36)
        }
    }

    private func metadataBlock(title: String, text: String) -> some View {
        VStack(spacing: 6) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .kerning(0.8)
            Text(text)
                .font(.body)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
        }
    }

    private var tagRow: some View {
        HStack(spacing: 6) {
            ForEach(card.tags.prefix(6), id: \.self) { tag in
                Text(tag)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.tint.opacity(0.12), in: Capsule())
                    .foregroundStyle(.tint)
            }
        }
        .accessibilityLabel("Tags: \(card.tagsDisplay)")
    }
}

import SwiftData
import SwiftUI

/// Full card editor shown in the browser's inspector pane. Edits write
/// straight to the model; SwiftData autosaves.
struct CardInspectorView: View {
    @Environment(AppModel.self) private var appModel
    @Bindable var card: Card

    @State private var newFieldName = ""
    @State private var showNewFieldPrompt = false

    var body: some View {
        Form {
            Section("Card") {
                labeledEditor("Front", text: $card.front)
                labeledEditor("Back", text: $card.back)
            }

            Section("Details") {
                labeledEditor("Notes", text: $card.notes)
                labeledEditor("Example", text: $card.example)
                TextField("Tags", text: tagsBinding, prompt: Text("comma, separated"))
                TextField("Difficulty", text: touched($card.difficulty))
                TextField("Source", text: touched($card.source))
            }

            Section("Custom Fields") {
                let fields = card.customFields
                if fields.isEmpty {
                    Text("No custom fields")
                        .foregroundStyle(.secondary)
                }
                ForEach(fields.keys.sorted(), id: \.self) { key in
                    HStack {
                        TextField(key, text: customBinding(key))
                        Button {
                            removeCustomField(key)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove field \(key)")
                    }
                }
                Button("Add Field…") { showNewFieldPrompt = true }
            }

            Section("Scheduling") {
                LabeledContent("State", value: card.state.displayName)
                LabeledContent("Due", value: card.dueDescription)
                LabeledContent("Ease", value: card.state == .new ? "—" : String(format: "%.2f", card.ease))
                LabeledContent("Interval", value: card.state == .new ? "—" : "\(Int(card.intervalDays))d")
                LabeledContent("Reviews", value: "\(card.reviewCount)")
                LabeledContent("Lapses", value: "\(card.lapses)")
                if let rate = card.successRate {
                    LabeledContent("Success rate", value: rate.asPercent)
                }
                LabeledContent("Created") {
                    Text(card.createdAt, style: .date)
                }
                LabeledContent("Modified") {
                    Text(card.modifiedAt, style: .date)
                }
            }

            Section {
                Button("Duplicate Card") { appModel.duplicate([card]) }
                Button("Reset Progress") { appModel.resetProgress(for: [card]) }
                Button("Delete Card", role: .destructive) { appModel.delete([card]) }
            }
        }
        .formStyle(.grouped)
        .alert("New Custom Field", isPresented: $showNewFieldPrompt) {
            TextField("Field name", text: $newFieldName)
            Button("Add") { addCustomField() }
            Button("Cancel", role: .cancel) { newFieldName = "" }
        }
    }

    private func labeledEditor(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: touched(text))
                .font(.body)
                .frame(minHeight: 48)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(title)
        }
    }

    private var tagsBinding: Binding<String> {
        Binding(get: { card.tagsDisplay },
                set: { card.tags = Card.parseTags($0); card.modifiedAt = .now })
    }

    /// Wraps a binding so any edit also bumps the modified date.
    private func touched(_ binding: Binding<String>) -> Binding<String> {
        Binding(get: { binding.wrappedValue },
                set: { binding.wrappedValue = $0; card.modifiedAt = .now })
    }

    private func customBinding(_ key: String) -> Binding<String> {
        Binding(get: { card.customFields[key] ?? "" },
                set: { value in
                    var fields = card.customFields
                    fields[key] = value
                    card.customFields = fields
                    card.modifiedAt = .now
                })
    }

    private func addCustomField() {
        let name = newFieldName.trimmingCharacters(in: .whitespaces)
        newFieldName = ""
        guard !name.isEmpty, card.customFields[name] == nil else { return }
        var fields = card.customFields
        fields[name] = ""
        card.customFields = fields
        card.modifiedAt = .now
    }

    private func removeCustomField(_ key: String) {
        var fields = card.customFields
        fields.removeValue(forKey: key)
        card.customFields = fields
        card.modifiedAt = .now
    }
}

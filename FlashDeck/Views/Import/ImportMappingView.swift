import SwiftData
import SwiftUI

/// Column-mapping sheet shown for each imported CSV: pick a deck name and
/// destination folder, then assign every detected column to a card field,
/// keep it as a custom field, or skip it.
struct ImportMappingView: View {
    @Environment(AppModel.self) private var appModel
    @Bindable var draft: ImportViewModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            mappingList
            Divider()
            footer
        }
        .frame(width: 560, height: 520)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Import CSV", systemImage: "square.and.arrow.down")
                .font(.title2.weight(.semibold))

            HStack(spacing: 12) {
                TextField("Deck name", text: $draft.deckName)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: .infinity)

                Picker("Folder", selection: $draft.folderID) {
                    Text("Library").tag(nil as PersistentIdentifier?)
                    ForEach(appModel.allFolders()) { folder in
                        Text(folder.name).tag(Optional(folder.persistentModelID))
                    }
                }
                .frame(width: 200)
            }

            Text("\(draft.rowCount) rows · \(draft.csv.headers.count) columns detected")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(20)
    }

    private var mappingList: some View {
        List {
            ForEach(draft.csv.headers, id: \.self) { header in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(header)
                            .font(.body.weight(.medium))
                        Text(draft.samples(for: header))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Picker("", selection: targetBinding(for: header)) {
                        ForEach(MappingTarget.allOptions, id: \.self) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    .accessibilityLabel("Mapping for column \(header)")
                }
                .padding(.vertical, 2)
            }
        }
        .listStyle(.inset)
    }

    private var footer: some View {
        HStack {
            if !draft.hasFrontMapping {
                Label("Map one column to Front to import.", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            } else if draft.isImporting {
                ProgressView(value: Double(draft.importedCount), total: Double(max(1, draft.rowCount)))
                    .frame(width: 180)
                Text("\(draft.importedCount) of \(draft.rowCount)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Button("Cancel") {
                appModel.cancelActiveImport()
            }
            .keyboardShortcut(.cancelAction)
            .disabled(draft.isImporting)

            Button("Import \(draft.rowCount) Cards") {
                appModel.confirmActiveImport()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(!draft.hasFrontMapping || draft.isImporting ||
                      draft.deckName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(16)
    }

    private func targetBinding(for header: String) -> Binding<MappingTarget> {
        Binding(get: { draft.target(for: header) },
                set: { draft.setTarget($0, for: header) })
    }
}

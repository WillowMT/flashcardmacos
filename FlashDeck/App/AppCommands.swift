import SwiftUI

/// Menu bar commands. Keyboard-first: every common operation has a shortcut.
struct AppCommands: Commands {
    let appModel: AppModel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Card") {
                onMain { model in
                    if let deck = model.selectedDeck {
                        model.deckTab = .browse
                        model.createCard(in: deck)
                    }
                }
            }
            .keyboardShortcut("n", modifiers: [.command])

            Button("New Deck") {
                onMain { model in
                    model.selection = .deck(model.createDeck().persistentModelID)
                }
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button("New Folder") {
                onMain { model in _ = model.createFolder() }
            }
            .keyboardShortcut("n", modifiers: [.command, .option])

            Divider()

            Button("Import CSV…") {
                onMain { model in model.presentImportPanel() }
            }
            .keyboardShortcut("i", modifiers: [.command])

            Button("Export Deck…") {
                onMain { model in
                    if let deck = model.selectedDeck {
                        model.exportCSV(cards: deck.cards ?? [], deck: deck)
                    }
                }
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
        }

        CommandMenu("Deck") {
            Button("Study") { onMain { $0.deckTab = .study } }
                .keyboardShortcut("1", modifiers: [.command])
            Button("Browse Cards") { onMain { $0.deckTab = .browse } }
                .keyboardShortcut("2", modifiers: [.command])
            Button("Deck Statistics") { onMain { $0.deckTab = .stats } }
                .keyboardShortcut("3", modifiers: [.command])
            Divider()
            Button("Library Statistics") { onMain { $0.selection = .statistics } }
                .keyboardShortcut("4", modifiers: [.command])
        }
    }

    private func onMain(_ action: @escaping @MainActor (AppModel) -> Void) {
        let model = appModel
        Task { @MainActor in action(model) }
    }
}

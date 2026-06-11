import SwiftData
import SwiftUI

@main
struct FlashDeckApp: App {
    private let container: ModelContainer
    @State private var appModel: AppModel

    init() {
        let schema = Schema([Folder.self, Deck.self, Card.self, ReviewLog.self])
        do {
            let container = try ModelContainer(for: schema,
                                               configurations: [ModelConfiguration(schema: schema)])
            self.container = container
            _appModel = State(initialValue: AppModel(container: container))
        } catch {
            fatalError("Failed to open the FlashDeck data store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appModel)
                .frame(minWidth: 900, minHeight: 560)
        }
        .modelContainer(container)
        .commands {
            AppCommands(appModel: appModel)
        }

        Settings {
            SettingsView()
        }
    }
}

struct SettingsView: View {
    @AppStorage("newCardsPerDay") private var newCardsPerDay = 20

    var body: some View {
        Form {
            Section("Study") {
                Stepper(value: $newCardsPerDay, in: 0...500, step: 5) {
                    LabeledContent("New cards per session", value: "\(newCardsPerDay)")
                }
                LabeledContent("Scheduling algorithm", value: "SM-2")
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .navigationTitle("Settings")
    }
}

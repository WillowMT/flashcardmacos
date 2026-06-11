import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        @Bindable var appModel = appModel

        NavigationSplitView {
            LibrarySidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 360)
        } detail: {
            detail
        }
        .sheet(item: importBinding) { draft in
            ImportMappingView(draft: draft)
                .interactiveDismissDisabled(draft.isImporting)
        }
        .alert("Something Went Wrong",
               isPresented: Binding(get: { appModel.errorMessage != nil },
                                    set: { if !$0 { appModel.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appModel.errorMessage ?? "")
        }
        // Drop CSV files anywhere in the window to import.
        .dropDestination(for: URL.self) { urls, _ in
            let csvs = urls.filter { $0.pathExtension.lowercased() == "csv" }
            guard !csvs.isEmpty else { return false }
            appModel.beginImport(urls: csvs)
            return true
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch appModel.selection {
        case .allCards:
            CardBrowserView(deck: nil)
                .navigationTitle("All Cards")
        case .statistics:
            StatisticsDashboardView(scope: .library)
                .navigationTitle("Statistics")
        case .deck(let id):
            if let deck = appModel.deck(for: id) {
                DeckDetailView(deck: deck)
            } else {
                emptyPlaceholder
            }
        case nil:
            emptyPlaceholder
        }
    }

    private var emptyPlaceholder: some View {
        ContentUnavailableView {
            Label("No Selection", systemImage: "rectangle.on.rectangle.angled")
        } description: {
            Text("Choose a deck in the sidebar, or import a CSV file to get started.")
        } actions: {
            Button("Import CSV…") { appModel.presentImportPanel() }
        }
    }

    /// Presents the first queued import as a sheet. Dismissal is handled by
    /// the sheet's own buttons, so the binding's setter is inert.
    private var importBinding: Binding<ImportViewModel?> {
        Binding(get: { appModel.activeImport }, set: { _ in })
    }
}

/// Detail page for one deck: segmented Study / Browse / Stats.
struct DeckDetailView: View {
    @Environment(AppModel.self) private var appModel
    let deck: Deck

    var body: some View {
        @Bindable var appModel = appModel

        Group {
            switch appModel.deckTab {
            case .study:
                StudyView(deck: deck)
            case .browse:
                CardBrowserView(deck: deck)
            case .stats:
                StatisticsDashboardView(scope: .deck(deck.persistentModelID))
            }
        }
        .id(deck.persistentModelID)
        .navigationTitle(deck.name)
        .navigationSubtitle("\(deck.cardCount) cards")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $appModel.deckTab) {
                    ForEach(DeckTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Deck view mode")
            }
        }
    }
}

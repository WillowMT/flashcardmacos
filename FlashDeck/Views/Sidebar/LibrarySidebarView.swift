import SwiftData
import SwiftUI

/// Drag payload prefixes so a single String payload can carry either kind of item.
enum SidebarDrag {
    static let deckPrefix = "flashdeck-deck:"
    static let folderPrefix = "flashdeck-folder:"

    static func deckUUID(from payload: String) -> UUID? {
        payload.hasPrefix(deckPrefix) ? UUID(uuidString: String(payload.dropFirst(deckPrefix.count))) : nil
    }

    static func folderUUID(from payload: String) -> UUID? {
        payload.hasPrefix(folderPrefix) ? UUID(uuidString: String(payload.dropFirst(folderPrefix.count))) : nil
    }
}

private let rootFolderDescriptor: FetchDescriptor<Folder> = {
    let predicate: Predicate<Folder> = #Predicate { $0.parent == nil }
    let sort: [SortDescriptor<Folder>] = [SortDescriptor(\.sortIndex), SortDescriptor(\.name)]
    return FetchDescriptor<Folder>(predicate: predicate, sortBy: sort)
}()

private let rootDeckDescriptor: FetchDescriptor<Deck> = {
    let predicate: Predicate<Deck> = #Predicate { $0.folder == nil }
    let sort: [SortDescriptor<Deck>] = [SortDescriptor(\.sortIndex), SortDescriptor(\.name)]
    return FetchDescriptor<Deck>(predicate: predicate, sortBy: sort)
}()

/// Finder-style library sidebar: nested folders, decks with due badges,
/// drag-and-drop reorganization, and context menus for every operation.
struct LibrarySidebarView: View {
    @Environment(AppModel.self) private var appModel

    @Query(rootFolderDescriptor) private var rootFolders: [Folder]
    @Query(rootDeckDescriptor) private var rootDecks: [Deck]

    var body: some View {
        @Bindable var appModel = appModel

        List(selection: $appModel.selection) {
            Section("Library") {
                Label("All Cards", systemImage: "square.stack")
                    .tag(SidebarItem.allCards)
                Label("Statistics", systemImage: "chart.bar.xaxis")
                    .tag(SidebarItem.statistics)
            }

            Section("Decks") {
                ForEach(rootFolders) { folder in
                    FolderRow(folder: folder)
                }
                ForEach(rootDecks) { deck in
                    DeckRow(deck: deck)
                }
            }
            .dropDestination(for: String.self) { payloads, _ in
                handleDrop(payloads, into: nil)
            }
        }
        .listStyle(.sidebar)
        .contextMenu {
            Button("New Folder") { appModel.createFolder() }
            Button("New Deck") { appModel.createDeck() }
            Divider()
            Button("Import CSV…") { appModel.presentImportPanel() }
        }
        .toolbar {
            ToolbarItem {
                Menu {
                    Button("New Folder", systemImage: "folder.badge.plus") {
                        appModel.createFolder()
                    }
                    Button("New Deck", systemImage: "rectangle.stack.badge.plus") {
                        appModel.createDeck()
                    }
                    Divider()
                    Button("Import CSV…", systemImage: "square.and.arrow.down") {
                        appModel.presentImportPanel()
                    }
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .accessibilityLabel("Add folder, deck, or import")
            }
        }
    }

    private func handleDrop(_ payloads: [String], into folder: Folder?) -> Bool {
        var handled = false
        for payload in payloads {
            if let uuid = SidebarDrag.deckUUID(from: payload), let deck = fetchDeck(uuid) {
                appModel.moveDeck(deck, into: folder)
                handled = true
            } else if let uuid = SidebarDrag.folderUUID(from: payload), let dragged = fetchFolder(uuid) {
                appModel.moveFolder(dragged, into: folder)
                handled = true
            }
        }
        return handled
    }

    private func fetchDeck(_ uuid: UUID) -> Deck? {
        var descriptor = FetchDescriptor<Deck>(predicate: #Predicate { $0.uuid == uuid })
        descriptor.fetchLimit = 1
        return try? appModel.context.fetch(descriptor).first
    }

    private func fetchFolder(_ uuid: UUID) -> Folder? {
        var descriptor = FetchDescriptor<Folder>(predicate: #Predicate { $0.uuid == uuid })
        descriptor.fetchLimit = 1
        return try? appModel.context.fetch(descriptor).first
    }
}

// MARK: - Folder row (recursive)

private struct FolderRow: View {
    @Environment(AppModel.self) private var appModel
    let folder: Folder

    @State private var isExpanded = true
    @State private var isRenaming = false
    @State private var draftName = ""
    @State private var confirmDelete = false
    @FocusState private var renameFocused: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            ForEach(folder.sortedChildren) { child in
                FolderRow(folder: child)
            }
            ForEach(folder.sortedDecks) { deck in
                DeckRow(deck: deck)
            }
        } label: {
            label
        }
        .draggable(SidebarDrag.folderPrefix + folder.uuid.uuidString)
        .dropDestination(for: String.self) { payloads, _ in
            drop(payloads)
        }
        .dropDestination(for: URL.self) { urls, _ in
            let csvs = urls.filter { $0.pathExtension.lowercased() == "csv" }
            guard !csvs.isEmpty else { return false }
            appModel.beginImport(urls: csvs, into: folder)
            return true
        }
        .contextMenu { menu }
        .confirmationDialog("Delete “\(folder.name)” and everything inside it?",
                            isPresented: $confirmDelete) {
            Button("Delete Folder", role: .destructive) {
                appModel.deleteFolder(folder)
            }
        } message: {
            Text("This deletes \(folder.totalDeckCount) deck(s) and their review history. This can't be undone.")
        }
    }

    @ViewBuilder
    private var label: some View {
        if isRenaming {
            TextField("Folder name", text: $draftName)
                .focused($renameFocused)
                .onSubmit { commitRename() }
                .onExitCommand { isRenaming = false }
        } else {
            Label {
                Text(folder.name)
            } icon: {
                Image(systemName: "folder")
            }
            .badge(folder.totalDeckCount)
            .accessibilityLabel("Folder \(folder.name), \(folder.totalDeckCount) decks")
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button("New Deck") { appModel.createDeck(in: folder) }
        Button("New Subfolder") { appModel.createFolder(in: folder) }
        Button("Import CSV Here…") { appModel.presentImportPanel(into: folder) }
        Divider()
        Button("Rename") { beginRename() }
        Button("Delete", role: .destructive) { confirmDelete = true }
    }

    private func beginRename() {
        draftName = folder.name
        isRenaming = true
        renameFocused = true
    }

    private func commitRename() {
        appModel.renameFolder(folder, to: draftName)
        isRenaming = false
    }

    private func drop(_ payloads: [String]) -> Bool {
        var handled = false
        for payload in payloads {
            if let uuid = SidebarDrag.deckUUID(from: payload),
               let deck = fetch(Deck.self, uuid: uuid) {
                appModel.moveDeck(deck, into: folder)
                handled = true
            } else if let uuid = SidebarDrag.folderUUID(from: payload),
                      let dragged = fetch(Folder.self, uuid: uuid),
                      dragged !== folder {
                appModel.moveFolder(dragged, into: folder)
                handled = true
            }
        }
        return handled
    }

    private func fetch<T: PersistentModel>(_ type: T.Type, uuid: UUID) -> T? {
        if type == Deck.self {
            var descriptor = FetchDescriptor<Deck>(predicate: #Predicate { $0.uuid == uuid })
            descriptor.fetchLimit = 1
            return (try? appModel.context.fetch(descriptor).first) as? T
        }
        var descriptor = FetchDescriptor<Folder>(predicate: #Predicate { $0.uuid == uuid })
        descriptor.fetchLimit = 1
        return (try? appModel.context.fetch(descriptor).first) as? T
    }
}

// MARK: - Deck row

private struct DeckRow: View {
    @Environment(AppModel.self) private var appModel
    let deck: Deck

    @State private var isRenaming = false
    @State private var draftName = ""
    @State private var confirmDelete = false
    @FocusState private var renameFocused: Bool

    var body: some View {
        row
            .tag(SidebarItem.deck(deck.persistentModelID))
            .draggable(SidebarDrag.deckPrefix + deck.uuid.uuidString)
            .contextMenu { menu }
            .confirmationDialog("Delete “\(deck.name)”?", isPresented: $confirmDelete) {
                Button("Delete Deck", role: .destructive) {
                    appModel.deleteDeck(deck)
                }
            } message: {
                Text("This deletes \(deck.cardCount) card(s) and their review history. This can't be undone.")
            }
    }

    @ViewBuilder
    private var row: some View {
        if isRenaming {
            TextField("Deck name", text: $draftName)
                .focused($renameFocused)
                .onSubmit { commitRename() }
                .onExitCommand { isRenaming = false }
        } else {
            Label {
                Text(deck.name)
            } icon: {
                Image(systemName: "rectangle.stack")
            }
            .badge(dueBadge)
            .accessibilityLabel(accessibilityText)
        }
    }

    private var dueBadge: Int {
        let counts = deck.dueCounts()
        return counts.new + counts.learning + counts.due
    }

    private var accessibilityText: String {
        let counts = deck.dueCounts()
        return "Deck \(deck.name), \(deck.cardCount) cards, \(counts.due) due, \(counts.new) new"
    }

    @ViewBuilder
    private var menu: some View {
        Button("Study") {
            appModel.selection = .deck(deck.persistentModelID)
            appModel.deckTab = .study
        }
        Divider()
        Button("Rename") { beginRename() }
        moveMenu
        Button("Export CSV…") {
            appModel.exportCSV(cards: deck.cards ?? [], deck: deck)
        }
        Divider()
        Button("Delete", role: .destructive) { confirmDelete = true }
    }

    private var moveMenu: some View {
        Menu("Move To") {
            Button("Library (top level)") { appModel.moveDeck(deck, into: nil) }
            ForEach(appModel.allFolders()) { folder in
                Button(folder.name) { appModel.moveDeck(deck, into: folder) }
            }
        }
    }

    private func beginRename() {
        draftName = deck.name
        isRenaming = true
        renameFocused = true
    }

    private func commitRename() {
        appModel.renameDeck(deck, to: draftName)
        isRenaming = false
    }
}

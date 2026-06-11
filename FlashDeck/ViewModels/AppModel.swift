import AppKit
import Foundation
import Observation
import SwiftData
import UniformTypeIdentifiers

/// What's selected in the sidebar.
enum SidebarItem: Hashable {
    case allCards
    case statistics
    case deck(PersistentIdentifier)
}

/// Tabs within a deck's detail view.
enum DeckTab: String, CaseIterable, Identifiable {
    case study = "Study"
    case browse = "Browse"
    case stats = "Stats"
    var id: String { rawValue }
}

/// App-wide state and library operations: selection, folder/deck CRUD,
/// import orchestration, and export. Owned by the App and injected into the
/// environment.
@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    var selection: SidebarItem? = .allCards

    /// Tab and search state survive relaunches.
    var deckTab: DeckTab = DeckTab(rawValue: UserDefaults.standard.string(forKey: "deckTab") ?? "") ?? .study {
        didSet { UserDefaults.standard.set(deckTab.rawValue, forKey: "deckTab") }
    }
    var searchText: String = UserDefaults.standard.string(forKey: "searchText") ?? "" {
        didSet { UserDefaults.standard.set(searchText, forKey: "searchText") }
    }

    /// Imports waiting for the user to confirm column mapping, shown one at a time.
    var pendingImports: [ImportViewModel] = []
    var activeImport: ImportViewModel? { pendingImports.first }

    var errorMessage: String?

    init(container: ModelContainer) {
        self.container = container
    }

    // MARK: - Lookup

    func deck(for id: PersistentIdentifier) -> Deck? {
        context.model(for: id) as? Deck
    }

    func folder(for id: PersistentIdentifier) -> Folder? {
        context.model(for: id) as? Folder
    }

    var selectedDeck: Deck? {
        if case .deck(let id) = selection { return deck(for: id) }
        return nil
    }

    func rootFolders() -> [Folder] {
        let descriptor = FetchDescriptor<Folder>(
            predicate: #Predicate { $0.parent == nil },
            sortBy: [SortDescriptor(\.sortIndex), SortDescriptor(\.name)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    func rootDecks() -> [Deck] {
        let descriptor = FetchDescriptor<Deck>(
            predicate: #Predicate { $0.folder == nil },
            sortBy: [SortDescriptor(\.sortIndex), SortDescriptor(\.name)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    func allFolders() -> [Folder] {
        let descriptor = FetchDescriptor<Folder>(sortBy: [SortDescriptor(\.name)])
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - Folder operations

    @discardableResult
    func createFolder(named name: String = "New Folder", in parent: Folder? = nil) -> Folder {
        let folder = Folder(name: uniqueFolderName(base: name, in: parent), parent: parent)
        context.insert(folder)
        save()
        return folder
    }

    func renameFolder(_ folder: Folder, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        folder.name = trimmed
        save()
    }

    func deleteFolder(_ folder: Folder) {
        clearSelectionIfInside(folder: folder)
        context.delete(folder)
        save()
    }

    func moveFolder(_ folder: Folder, into destination: Folder?) {
        // Refuse cycles: can't move a folder into itself or a descendant.
        if let destination, folder.isSelfOrDescendant(destination) { return }
        folder.parent = destination
        save()
    }

    private func uniqueFolderName(base: String, in parent: Folder?) -> String {
        let siblings = Set((parent?.children ?? rootFolders()).map(\.name))
        if !siblings.contains(base) { return base }
        var counter = 2
        while siblings.contains("\(base) \(counter)") { counter += 1 }
        return "\(base) \(counter)"
    }

    private func clearSelectionIfInside(folder: Folder) {
        guard let deck = selectedDeck else { return }
        var cursor = deck.folder
        while let current = cursor {
            if current === folder {
                selection = .allCards
                return
            }
            cursor = current.parent
        }
    }

    // MARK: - Deck operations

    @discardableResult
    func createDeck(named name: String = "New Deck", in folder: Folder? = nil) -> Deck {
        let deck = Deck(name: name, folder: folder)
        context.insert(deck)
        save()
        return deck
    }

    func renameDeck(_ deck: Deck, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        deck.name = trimmed
        deck.modifiedAt = .now
        save()
    }

    func deleteDeck(_ deck: Deck) {
        if case .deck(let id) = selection, id == deck.persistentModelID {
            selection = .allCards
        }
        context.delete(deck)
        save()
    }

    func moveDeck(_ deck: Deck, into folder: Folder?) {
        deck.folder = folder
        save()
    }

    // MARK: - Card operations

    @discardableResult
    func createCard(in deck: Deck) -> Card {
        let nextRow = (deck.cards ?? []).map(\.rowIndex).max().map { $0 + 1 } ?? 0
        let card = Card(front: "", back: "", deck: deck, rowIndex: nextRow)
        context.insert(card)
        deck.modifiedAt = .now
        save()
        return card
    }

    func duplicate(_ cards: [Card]) {
        for original in cards {
            guard let deck = original.deck else { continue }
            let copy = Card(front: original.front, back: original.back, deck: deck,
                            rowIndex: ((deck.cards ?? []).map(\.rowIndex).max() ?? 0) + 1)
            copy.notes = original.notes
            copy.tags = original.tags
            copy.difficulty = original.difficulty
            copy.source = original.source
            copy.example = original.example
            copy.customFields = original.customFields
            context.insert(copy)
        }
        save()
    }

    func delete(_ cards: [Card]) {
        for card in cards { context.delete(card) }
        save()
    }

    func addTags(_ raw: String, to cards: [Card]) {
        let newTags = Card.parseTags(raw)
        guard !newTags.isEmpty else { return }
        for card in cards {
            var tags = card.tags
            for tag in newTags where !tags.contains(tag) { tags.append(tag) }
            card.tags = tags
            card.modifiedAt = .now
        }
        save()
    }

    func setDifficulty(_ difficulty: String, for cards: [Card]) {
        for card in cards {
            card.difficulty = difficulty
            card.modifiedAt = .now
        }
        save()
    }

    func move(_ cards: [Card], to deck: Deck) {
        for card in cards {
            card.deck = deck
            card.modifiedAt = .now
        }
        save()
    }

    func resetProgress(for cards: [Card]) {
        for card in cards {
            card.state = .new
            card.ease = 2.5
            card.intervalDays = 0
            card.dueDate = nil
            card.lapses = 0
            card.reps = 0
            card.stepIndex = 0
        }
        save()
    }

    // MARK: - Import

    /// Reads and parses CSV files off the main thread, then queues mapping sheets.
    func beginImport(urls: [URL], into folder: Folder? = nil) {
        let folderID = folder?.persistentModelID
        Task {
            for url in urls {
                let needsAccess = url.startAccessingSecurityScopedResource()
                defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let csv = try await Task.detached(priority: .userInitiated) {
                        try CSVParser.parse(data: data)
                    }.value
                    let draft = ImportViewModel(
                        csv: csv,
                        deckName: url.deletingPathExtension().lastPathComponent,
                        folderID: folderID
                    )
                    pendingImports.append(draft)
                } catch {
                    errorMessage = "Couldn't import “\(url.lastPathComponent)”: \(error.localizedDescription)"
                }
            }
        }
    }

    func presentImportPanel(into folder: Folder? = nil) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = true
        panel.message = "Choose CSV files to import as decks"
        panel.prompt = "Import"
        guard panel.runModal() == .OK else { return }
        beginImport(urls: panel.urls, into: folder)
    }

    /// Runs the confirmed import in the background actor, then selects the new deck.
    func confirmActiveImport() {
        guard let draft = activeImport else { return }
        Task {
            do {
                let deckID = try await draft.run(container: container)
                pendingImports.removeFirst()
                if let deckID {
                    selection = .deck(deckID)
                    deckTab = .browse
                }
                NotificationCenter.default.post(name: .flashDeckDataChanged, object: nil)
            } catch {
                pendingImports.removeFirst()
                errorMessage = "Import failed: \(error.localizedDescription)"
            }
        }
    }

    func cancelActiveImport() {
        guard !pendingImports.isEmpty else { return }
        pendingImports.removeFirst()
    }

    // MARK: - Export

    func exportCSV(cards: [Card], deck: Deck?, suggestedName: String? = nil) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = (suggestedName ?? deck?.name ?? "Cards") + ".csv"
        panel.message = "Export \(cards.count) card\(cards.count == 1 ? "" : "s") as CSV"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try ExportService.write(cards: cards, deck: deck, to: url)
        } catch {
            errorMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Persistence

    func save() {
        do {
            try context.save()
        } catch {
            errorMessage = "Couldn't save changes: \(error.localizedDescription)"
        }
    }
}

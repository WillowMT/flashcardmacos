import SwiftData
import SwiftUI

/// Sort key covering built-in columns and dynamic custom-field columns, so
/// the whole Table shares one comparator type.
struct CardSortComparator: SortComparator, Hashable {
    enum Key: Hashable {
        case front, back, tags, state, difficulty, due, ease, reviews, created, modified
        case custom(String)
    }

    var key: Key
    var order: SortOrder = .forward

    func compare(_ lhs: Card, _ rhs: Card) -> ComparisonResult {
        let result = ascendingCompare(lhs, rhs)
        return order == .forward ? result : result.flipped
    }

    private func ascendingCompare(_ lhs: Card, _ rhs: Card) -> ComparisonResult {
        switch key {
        case .front: return compareText(lhs.front, rhs.front)
        case .back: return compareText(lhs.back, rhs.back)
        case .tags: return compareText(lhs.tagsDisplay, rhs.tagsDisplay)
        case .state: return compareText(lhs.stateRaw, rhs.stateRaw)
        case .difficulty: return compareText(lhs.difficulty, rhs.difficulty)
        case .due:
            let l = lhs.dueDate ?? .distantFuture, r = rhs.dueDate ?? .distantFuture
            return l == r ? .orderedSame : (l < r ? .orderedAscending : .orderedDescending)
        case .ease:
            return lhs.ease == rhs.ease ? .orderedSame
                : (lhs.ease < rhs.ease ? .orderedAscending : .orderedDescending)
        case .reviews:
            let l = lhs.reviewCount, r = rhs.reviewCount
            return l == r ? .orderedSame : (l < r ? .orderedAscending : .orderedDescending)
        case .created:
            return lhs.createdAt == rhs.createdAt ? .orderedSame
                : (lhs.createdAt < rhs.createdAt ? .orderedAscending : .orderedDescending)
        case .modified:
            return lhs.modifiedAt == rhs.modifiedAt ? .orderedSame
                : (lhs.modifiedAt < rhs.modifiedAt ? .orderedAscending : .orderedDescending)
        case .custom(let field):
            return compareText(lhs.customFields[field] ?? "", rhs.customFields[field] ?? "")
        }
    }

    private func compareText(_ lhs: String, _ rhs: String) -> ComparisonResult {
        lhs.localizedStandardCompare(rhs)
    }
}

private extension ComparisonResult {
    var flipped: ComparisonResult {
        switch self {
        case .orderedAscending: return .orderedDescending
        case .orderedDescending: return .orderedAscending
        case .orderedSame: return .orderedSame
        }
    }
}

private struct CustomColumn: Identifiable {
    let name: String
    var id: String { name }
}

/// Spreadsheet-like card browser: sortable columns, inline editing,
/// multi-select with bulk actions, filter-aware export, and an inspector.
struct CardBrowserView: View {
    /// nil shows every card in the library.
    let deck: Deck?

    @Environment(AppModel.self) private var appModel
    @Query(sort: [SortDescriptor(\Card.rowIndex)]) private var libraryCards: [Card]

    @State private var selection: Set<PersistentIdentifier> = []
    @State private var sortOrder: [CardSortComparator] = [CardSortComparator(key: .front)]
    @State private var showInspector = false
    @State private var showTagPrompt = false
    @State private var tagPromptText = ""
    @State private var confirmDelete = false

    var body: some View {
        @Bindable var appModel = appModel

        table
            .searchable(text: $appModel.searchText,
                        prompt: "Search — try tag:japanese due:today status:new")
            .inspector(isPresented: $showInspector) {
                inspector
                    .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
            }
            .toolbar { toolbarContent }
            .alert("Add Tags", isPresented: $showTagPrompt) {
                TextField("Comma-separated tags", text: $tagPromptText)
                Button("Add") {
                    appModel.addTags(tagPromptText, to: selectedCards)
                    tagPromptText = ""
                }
                Button("Cancel", role: .cancel) { tagPromptText = "" }
            } message: {
                Text("Tags will be added to \(selection.count) selected card(s).")
            }
            .confirmationDialog("Delete \(selection.count) card(s)?", isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) {
                    appModel.delete(selectedCards)
                    selection.removeAll()
                }
            }
            .overlay {
                if visibleCards.isEmpty {
                    emptyState
                }
            }
    }

    // MARK: - Data

    private var sourceCards: [Card] {
        if let deck { return deck.cards ?? [] }
        return libraryCards
    }

    private var visibleCards: [Card] {
        let filter = SearchFilter.parse(appModel.searchText)
        let filtered = filter.isEmpty ? sourceCards : sourceCards.filter { filter.matches($0) }
        return filtered.sorted(using: sortOrder)
    }

    private var selectedCards: [Card] {
        visibleCards.filter { selection.contains($0.persistentModelID) }
    }

    private var singleSelectedCard: Card? {
        guard selection.count == 1 else { return nil }
        return selectedCards.first
    }

    /// Custom-field columns come from the deck's import mapping, so the
    /// table doesn't have to scan every card's JSON.
    private var customColumns: [CustomColumn] {
        guard let deck else { return [] }
        return deck.columnOrder
            .filter { (deck.mapping[$0] ?? .custom) == .custom }
            .map(CustomColumn.init(name:))
    }

    // MARK: - Table

    private var table: some View {
        Table(of: Card.self, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Front", sortUsing: CardSortComparator(key: .front)) { card in
                editableCell(card, \.front)
            }
            .width(min: 120, ideal: 220)

            TableColumn("Back", sortUsing: CardSortComparator(key: .back)) { card in
                editableCell(card, \.back)
            }
            .width(min: 120, ideal: 220)

            TableColumn("Tags", sortUsing: CardSortComparator(key: .tags)) { card in
                tagsCell(card)
            }
            .width(min: 80, ideal: 140)

            TableColumn("State", sortUsing: CardSortComparator(key: .state)) { card in
                HStack(spacing: 6) {
                    Circle().fill(card.state.tint).frame(width: 7, height: 7)
                    Text(card.state.displayName)
                }
                .foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 90)

            TableColumn("Due", sortUsing: CardSortComparator(key: .due)) { card in
                Text(card.dueDescription).foregroundStyle(.secondary)
            }
            .width(min: 60, ideal: 90)

            TableColumn("Ease", sortUsing: CardSortComparator(key: .ease)) { card in
                Text(card.state == .new ? "—" : String(format: "%.2f", card.ease))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 44, ideal: 56)

            TableColumn("Reviews", sortUsing: CardSortComparator(key: .reviews)) { card in
                Text("\(card.reviewCount)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 50, ideal: 64)

            TableColumnForEach(customColumns) { column in
                TableColumn(column.name,
                            sortUsing: CardSortComparator(key: .custom(column.name))) { card in
                    customFieldCell(card, key: column.name)
                }
                .width(min: 80, ideal: 140)
            }
        } rows: {
            ForEach(visibleCards) { card in
                TableRow(card)
            }
        }
        .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
            rowContextMenu(for: ids)
        } primaryAction: { ids in
            selection = ids
            showInspector = true
        }
    }

    private func editableCell(_ card: Card, _ keyPath: ReferenceWritableKeyPath<Card, String>) -> some View {
        TextField("", text: Binding(
            get: { card[keyPath: keyPath] },
            set: { card[keyPath: keyPath] = $0; card.modifiedAt = .now }
        ))
        .textFieldStyle(.plain)
    }

    private func tagsCell(_ card: Card) -> some View {
        TextField("", text: Binding(
            get: { card.tagsDisplay },
            set: { card.tags = Card.parseTags($0); card.modifiedAt = .now }
        ))
        .textFieldStyle(.plain)
        .foregroundStyle(.secondary)
    }

    private func customFieldCell(_ card: Card, key: String) -> some View {
        TextField("", text: Binding(
            get: { card.customFields[key] ?? "" },
            set: { value in
                var fields = card.customFields
                if value.isEmpty { fields.removeValue(forKey: key) } else { fields[key] = value }
                card.customFields = fields
                card.modifiedAt = .now
            }
        ))
        .textFieldStyle(.plain)
    }

    // MARK: - Menus & toolbar

    @ViewBuilder
    private func rowContextMenu(for ids: Set<PersistentIdentifier>) -> some View {
        let cards = visibleCards.filter { ids.contains($0.persistentModelID) }
        Button("Edit in Inspector") {
            selection = ids
            showInspector = true
        }
        Divider()
        Button("Duplicate") { appModel.duplicate(cards) }
        Button("Add Tags…") {
            selection = ids
            showTagPrompt = true
        }
        Menu("Set Difficulty") {
            ForEach(["easy", "medium", "hard"], id: \.self) { level in
                Button(level.capitalized) { appModel.setDifficulty(level, for: cards) }
            }
            Button("Clear") { appModel.setDifficulty("", for: cards) }
        }
        moveToDeckMenu(cards: cards)
        Button("Reset Progress") { appModel.resetProgress(for: cards) }
        Divider()
        Button("Export \(cards.count) Card(s)…") {
            appModel.exportCSV(cards: cards, deck: deck, suggestedName: exportName(suffix: "Selection"))
        }
        Divider()
        Button("Delete", role: .destructive) {
            selection = ids
            confirmDelete = true
        }
    }

    private func moveToDeckMenu(cards: [Card]) -> some View {
        Menu("Move to Deck") {
            ForEach(allDecks()) { target in
                Button(target.name) { appModel.move(cards, to: target) }
            }
        }
    }

    private func allDecks() -> [Deck] {
        let descriptor = FetchDescriptor<Deck>(sortBy: [SortDescriptor(\.name)])
        return (try? appModel.context.fetch(descriptor)) ?? []
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            if let deck {
                Button {
                    let card = appModel.createCard(in: deck)
                    selection = [card.persistentModelID]
                    showInspector = true
                } label: {
                    Label("New Card", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: [.command])
                .help("New Card (⌘N)")
            }

            Menu {
                Button("Export All Shown (\(visibleCards.count))…") {
                    appModel.exportCSV(cards: visibleCards, deck: deck,
                                       suggestedName: exportName(suffix: appModel.searchText.isEmpty ? nil : "Filtered"))
                }
                Button("Export Selected (\(selection.count))…") {
                    appModel.exportCSV(cards: selectedCards, deck: deck,
                                       suggestedName: exportName(suffix: "Selection"))
                }
                .disabled(selection.isEmpty)
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .help("Export cards as CSV")

            Button {
                showInspector.toggle()
            } label: {
                Label("Inspector", systemImage: "sidebar.trailing")
            }
            .help("Show or hide the card inspector")
        }
    }

    private func exportName(suffix: String?) -> String {
        let base = deck?.name ?? "All Cards"
        guard let suffix else { return base }
        return "\(base) – \(suffix)"
    }

    // MARK: - Empty states

    @ViewBuilder
    private var emptyState: some View {
        if sourceCards.isEmpty {
            ContentUnavailableView {
                Label("No Cards", systemImage: "rectangle.stack.badge.plus")
            } description: {
                Text(deck == nil
                     ? "Import a CSV file to create your first deck."
                     : "This deck is empty. Add a card or import a CSV file.")
            } actions: {
                if let deck {
                    Button("New Card") {
                        let card = appModel.createCard(in: deck)
                        selection = [card.persistentModelID]
                        showInspector = true
                    }
                }
                Button("Import CSV…") { appModel.presentImportPanel() }
            }
        } else {
            ContentUnavailableView.search(text: appModel.searchText)
        }
    }

    @ViewBuilder
    private var inspector: some View {
        if let card = singleSelectedCard {
            CardInspectorView(card: card)
        } else if selection.count > 1 {
            ContentUnavailableView {
                Label("\(selection.count) Cards Selected", systemImage: "square.stack.3d.up")
            } description: {
                Text("Right-click the selection for bulk actions: tags, difficulty, move, export, delete.")
            }
        } else {
            ContentUnavailableView {
                Label("No Card Selected", systemImage: "rectangle.on.rectangle")
            } description: {
                Text("Select a card to view and edit its fields.")
            }
        }
    }
}

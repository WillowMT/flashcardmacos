import Foundation
import SwiftData

/// A Finder-style folder that can contain decks and nested folders.
@Model
final class Folder {
    /// Stable identity used for drag-and-drop payloads.
    var uuid: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date()
    var sortIndex: Int = 0

    var parent: Folder?

    @Relationship(deleteRule: .cascade, inverse: \Folder.parent)
    var children: [Folder]? = []

    @Relationship(deleteRule: .cascade, inverse: \Deck.folder)
    var decks: [Deck]? = []

    init(name: String, parent: Folder? = nil, sortIndex: Int = 0) {
        self.name = name
        self.parent = parent
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var sortedChildren: [Folder] {
        (children ?? []).sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
    }

    var sortedDecks: [Deck] {
        (decks ?? []).sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
    }

    /// Total number of decks in this folder and all descendants.
    var totalDeckCount: Int {
        (decks?.count ?? 0) + (children ?? []).reduce(0) { $0 + $1.totalDeckCount }
    }

    /// True if `candidate` is this folder or any descendant; used to prevent
    /// dropping a folder into its own subtree.
    func isSelfOrDescendant(_ candidate: Folder) -> Bool {
        if candidate === self { return true }
        return (children ?? []).contains { $0.isSelfOrDescendant(candidate) }
    }
}

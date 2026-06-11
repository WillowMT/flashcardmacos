import Foundation

/// Parsed search query supporting structured tokens combined with free text:
///
///     tag:japanese difficulty:hard due:today status:new folder:languages kanji
///
/// All terms combine with AND. Free text matches fuzzily across every field.
struct SearchFilter: Equatable {
    enum DueScope: String, Equatable {
        case today, tomorrow, week, overdue, any
    }

    var textTerms: [String] = []
    var tagTerms: [String] = []
    var difficultyTerms: [String] = []
    var states: Set<CardState> = []
    var dueScopes: Set<DueScope> = []
    var folderTerms: [String] = []
    var deckTerms: [String] = []

    var isEmpty: Bool {
        textTerms.isEmpty && tagTerms.isEmpty && difficultyTerms.isEmpty &&
        states.isEmpty && dueScopes.isEmpty && folderTerms.isEmpty && deckTerms.isEmpty
    }

    // MARK: Parsing

    static func parse(_ query: String) -> SearchFilter {
        var filter = SearchFilter()
        for token in tokenize(query) {
            guard let colon = token.firstIndex(of: ":"),
                  colon != token.startIndex, token.index(after: colon) != token.endIndex
            else {
                filter.textTerms.append(token)
                continue
            }

            let key = token[..<colon].lowercased()
            let value = String(token[token.index(after: colon)...])
            switch key {
            case "tag", "tags":
                filter.tagTerms.append(value)
            case "difficulty", "diff":
                filter.difficultyTerms.append(value)
            case "status", "state":
                if value.lowercased() == "due" {
                    filter.dueScopes.insert(.any)
                } else if let state = CardState(rawValue: value.lowercased()) {
                    filter.states.insert(state)
                } else {
                    filter.textTerms.append(token)
                }
            case "due":
                if let scope = DueScope(rawValue: value.lowercased()) {
                    filter.dueScopes.insert(scope)
                } else {
                    filter.textTerms.append(token)
                }
            case "folder":
                filter.folderTerms.append(value)
            case "deck":
                filter.deckTerms.append(value)
            default:
                filter.textTerms.append(token)
            }
        }
        return filter
    }

    /// Splits on whitespace, keeping "quoted phrases" (and key:"quoted values") together.
    static func tokenize(_ query: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var inQuotes = false
        for char in query {
            switch char {
            case "\"":
                inQuotes.toggle()
            case " ", "\t", "\n":
                if inQuotes {
                    current.append(char)
                } else if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
            default:
                current.append(char)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    // MARK: Matching

    func matches(_ card: Card, now: Date = .now) -> Bool {
        for term in textTerms where !FuzzyMatcher.matches(term, in: card.searchableText) {
            return false
        }
        for term in tagTerms {
            let folded = FuzzyMatcher.fold(term)
            guard card.tags.contains(where: { FuzzyMatcher.fold($0).contains(folded) }) else {
                return false
            }
        }
        for term in difficultyTerms {
            guard FuzzyMatcher.fold(card.difficulty).contains(FuzzyMatcher.fold(term)) else {
                return false
            }
        }
        if !states.isEmpty && !states.contains(card.state) { return false }
        for scope in dueScopes where !Self.satisfies(scope, dueDate: card.dueDate, state: card.state, now: now) {
            return false
        }
        for term in folderTerms {
            guard let name = card.deck?.folder?.name,
                  FuzzyMatcher.fold(name).contains(FuzzyMatcher.fold(term)) else {
                return false
            }
        }
        for term in deckTerms {
            guard let name = card.deck?.name,
                  FuzzyMatcher.fold(name).contains(FuzzyMatcher.fold(term)) else {
                return false
            }
        }
        return true
    }

    static func satisfies(_ scope: DueScope, dueDate: Date?, state: CardState, now: Date) -> Bool {
        guard state != .new, let dueDate else { return false }
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        switch scope {
        case .any:
            return dueDate <= now
        case .overdue:
            return dueDate < startOfToday
        case .today:
            return dueDate < calendar.date(byAdding: .day, value: 1, to: startOfToday)!
        case .tomorrow:
            let start = calendar.date(byAdding: .day, value: 1, to: startOfToday)!
            let end = calendar.date(byAdding: .day, value: 2, to: startOfToday)!
            return dueDate >= start && dueDate < end
        case .week:
            return dueDate < calendar.date(byAdding: .day, value: 7, to: startOfToday)!
        }
    }
}

import Foundation

/// Tolerant text matching: exact substring first (case/diacritic-insensitive),
/// then bounded edit distance against individual words so short typos still
/// hit ("recieve" finds "receive") without matching everything.
enum FuzzyMatcher {
    static func matches(_ needle: String, in haystack: String) -> Bool {
        let needle = fold(needle)
        guard !needle.isEmpty else { return true }
        let haystack = fold(haystack)

        if haystack.contains(needle) { return true }

        let tolerance = allowedDistance(forLength: needle.count)
        guard tolerance > 0 else { return false }

        for word in haystack.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            if abs(word.count - needle.count) <= tolerance,
               editDistance(needle, String(word), limit: tolerance) <= tolerance {
                return true
            }
        }
        return false
    }

    static func allowedDistance(forLength length: Int) -> Int {
        switch length {
        case ..<4: return 0
        case ..<7: return 1
        default: return 2
        }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Levenshtein distance with early exit once `limit` is exceeded.
    static func editDistance(_ a: String, _ b: String, limit: Int) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }

        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)

        for i in 1...a.count {
            current[0] = i
            var rowMin = current[0]
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                rowMin = min(rowMin, current[j])
            }
            if rowMin > limit { return rowMin }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}

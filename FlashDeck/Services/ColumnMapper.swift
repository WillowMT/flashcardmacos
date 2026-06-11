import Foundation

/// Suggests a mapping from CSV headers to card fields by matching common
/// column names. Unrecognized columns become custom fields (never discarded).
enum ColumnMapper {
    private static let synonyms: [CardField: Set<String>] = [
        .front: ["front", "question", "q", "prompt", "term", "word", "kanji", "expression"],
        .back: ["back", "answer", "a", "definition", "meaning", "translation", "response"],
        .notes: ["notes", "note", "extra", "comment", "comments", "description", "detail", "details"],
        .tags: ["tags", "tag", "category", "categories", "label", "labels", "topic", "topics"],
        .difficulty: ["difficulty", "level", "hardness", "grade"],
        .source: ["source", "origin", "reference", "ref", "book", "chapter", "url"],
        .example: ["example", "examples", "usage", "sentence", "sample", "context"],
    ]

    static func suggestMapping(for headers: [String]) -> [String: MappingTarget] {
        var mapping: [String: MappingTarget] = [:]
        var assigned: Set<CardField> = []

        for header in headers {
            let key = header.lowercased().trimmingCharacters(in: .whitespaces)
            if let field = synonyms.first(where: { $0.value.contains(key) })?.key,
               !assigned.contains(field) {
                mapping[header] = .field(field)
                assigned.insert(field)
            } else {
                mapping[header] = .custom
            }
        }

        // A usable deck needs front/back. If detection failed, assume the
        // first two unassigned columns are front and back — the user can
        // still override in the mapping sheet.
        if !assigned.contains(.front) {
            if let header = headers.first(where: { mapping[$0] == .custom }) {
                mapping[header] = .field(.front)
                assigned.insert(.front)
            }
        }
        if !assigned.contains(.back) {
            if let header = headers.first(where: { mapping[$0] == .custom }) {
                mapping[header] = .field(.back)
                assigned.insert(.back)
            }
        }
        return mapping
    }
}

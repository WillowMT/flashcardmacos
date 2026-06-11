import Foundation
import Observation
import SwiftData

/// State for one pending CSV import: parsed data, editable column mapping,
/// deck name, destination folder, and progress while the actor runs.
@MainActor
@Observable
final class ImportViewModel: Identifiable {
    let id = UUID()
    let csv: ParsedCSV
    var deckName: String
    var mapping: [String: MappingTarget]
    var folderID: PersistentIdentifier?

    var isImporting = false
    var importedCount = 0

    init(csv: ParsedCSV, deckName: String, folderID: PersistentIdentifier?) {
        self.csv = csv
        self.deckName = deckName
        self.folderID = folderID
        self.mapping = ColumnMapper.suggestMapping(for: csv.headers)
    }

    var rowCount: Int { csv.rows.count }

    var previewRows: [[String]] { Array(csv.rows.prefix(5)) }

    var hasFrontMapping: Bool {
        mapping.values.contains(.field(.front))
    }

    /// Sample values for one column, for the mapping table.
    func samples(for header: String) -> String {
        guard let index = csv.headers.firstIndex(of: header) else { return "" }
        let values = csv.rows.prefix(3).compactMap { row -> String? in
            guard index < row.count, !row[index].isEmpty else { return nil }
            return row[index]
        }
        return values.joined(separator: " · ")
    }

    func target(for header: String) -> MappingTarget {
        mapping[header] ?? .custom
    }

    func setTarget(_ target: MappingTarget, for header: String) {
        // Built-in fields can only be fed by one column; demote any other
        // column currently mapped to the same field.
        if case .field = target {
            for (other, existing) in mapping where other != header && existing == target {
                mapping[other] = .custom
            }
        }
        mapping[header] = target
    }

    /// Executes the import on the background actor. Returns the new deck's ID.
    func run(container: ModelContainer) async throws -> PersistentIdentifier? {
        isImporting = true
        defer { isImporting = false }

        let request = CSVImporter.Request(csv: csv, mapping: mapping,
                                          deckName: deckName, folderID: folderID)
        let importer = CSVImporter(modelContainer: container)
        _ = try await importer.runImport(request) { count in
            Task { @MainActor [weak self] in self?.importedCount = count }
        }

        // Find the deck we just created on the main context.
        let name = deckName
        var descriptor = FetchDescriptor<Deck>(
            predicate: #Predicate { $0.name == name },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try container.mainContext.fetch(descriptor).first?.persistentModelID
    }
}

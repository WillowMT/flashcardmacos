import SwiftData
import XCTest
@testable import FlashDeck

/// End-to-end: CSV text → background import actor → SwiftData → CSV export.
final class ImportExportIntegrationTests: XCTestCase {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([Folder.self, Deck.self, Card.self, ReviewLog.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    func testImportCreatesDeckCardsAndCustomFields() async throws {
        let container = try makeContainer()
        let csv = try CSVParser.parse(text: """
        question,answer,tags,mnemonic
        What is DNS?,Domain Name System,"networking, basics",think phone book
        What is ARP?,Address Resolution Protocol,networking,
        """)

        let importer = CSVImporter(modelContainer: container)
        let request = CSVImporter.Request(csv: csv,
                                          mapping: ColumnMapper.suggestMapping(for: csv.headers),
                                          deckName: "Networking", folderID: nil)
        let count = try await importer.runImport(request)
        XCTAssertEqual(count, 2)

        let context = ModelContext(container)
        let decks = try context.fetch(FetchDescriptor<Deck>())
        XCTAssertEqual(decks.count, 1)
        let deck = try XCTUnwrap(decks.first)
        XCTAssertEqual(deck.name, "Networking")
        XCTAssertEqual(deck.columnOrder, ["question", "answer", "tags", "mnemonic"])

        let cards = (deck.cards ?? []).sorted { $0.rowIndex < $1.rowIndex }
        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(cards[0].front, "What is DNS?")
        XCTAssertEqual(cards[0].back, "Domain Name System")
        XCTAssertEqual(cards[0].tags, ["networking", "basics"])
        XCTAssertEqual(cards[0].customFields["mnemonic"], "think phone book")
        XCTAssertEqual(cards[1].customFields["mnemonic"], nil)
        XCTAssertEqual(cards[0].state, .new)
    }

    func testExportPreservesColumnStructureAndRoundTrips() async throws {
        let container = try makeContainer()
        let original = """
        question,answer,tags,mnemonic
        "Hello, world",greeting,"a, b",think of a wave
        日本語,Japanese,language,
        """
        let csv = try CSVParser.parse(text: original)
        let importer = CSVImporter(modelContainer: container)
        _ = try await importer.runImport(CSVImporter.Request(
            csv: csv, mapping: ColumnMapper.suggestMapping(for: csv.headers),
            deckName: "RoundTrip", folderID: nil))

        let context = ModelContext(container)
        let deck = try XCTUnwrap(try context.fetch(FetchDescriptor<Deck>()).first)
        let exported = ExportService.csv(for: deck.cards ?? [], deck: deck)
        let reparsed = try CSVParser.parse(text: exported)

        XCTAssertEqual(reparsed.headers, csv.headers)
        XCTAssertEqual(reparsed.rows, csv.rows)
    }

    func testSkippedColumnsAreOmitted() async throws {
        let container = try makeContainer()
        let csv = try CSVParser.parse(text: "front,back,junk\nq,a,ignore me\n")
        var mapping = ColumnMapper.suggestMapping(for: csv.headers)
        mapping["junk"] = .skip

        let importer = CSVImporter(modelContainer: container)
        _ = try await importer.runImport(CSVImporter.Request(
            csv: csv, mapping: mapping, deckName: "Skips", folderID: nil))

        let context = ModelContext(container)
        let card = try XCTUnwrap(try context.fetch(FetchDescriptor<Card>()).first)
        XCTAssertTrue(card.customFields.isEmpty)
    }

    func testLargeImportBatches() async throws {
        let container = try makeContainer()
        let rows = (0..<2500).map { "q\($0),a\($0)" }.joined(separator: "\n")
        let csv = try CSVParser.parse(text: "front,back\n" + rows)

        let importer = CSVImporter(modelContainer: container)
        let count = try await importer.runImport(CSVImporter.Request(
            csv: csv, mapping: ColumnMapper.suggestMapping(for: csv.headers),
            deckName: "Big", folderID: nil))
        XCTAssertEqual(count, 2500)

        let context = ModelContext(container)
        let total = try context.fetchCount(FetchDescriptor<Card>())
        XCTAssertEqual(total, 2500)
    }

    func testExportForDeckCreatedInApp() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let deck = Deck(name: "Manual")
        context.insert(deck)
        let card = Card(front: "f", back: "b", deck: deck)
        card.notes = "n"
        card.customFields = ["extra": "value"]
        context.insert(card)
        try context.save()

        let exported = ExportService.csv(for: [card], deck: deck)
        let parsed = try CSVParser.parse(text: exported)
        XCTAssertEqual(parsed.headers,
                       ["front", "back", "notes", "tags", "difficulty", "source", "example", "extra"])
        XCTAssertEqual(parsed.rows[0][0], "f")
        XCTAssertEqual(parsed.rows[0][2], "n")
        XCTAssertEqual(parsed.rows[0][7], "value")
    }
}

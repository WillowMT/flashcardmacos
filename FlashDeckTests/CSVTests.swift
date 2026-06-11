import XCTest
@testable import FlashDeck

final class CSVParserTests: XCTestCase {
    func testSimpleParse() throws {
        let csv = try CSVParser.parse(text: "question,answer\nWhat is DNS?,Domain Name System\n")
        XCTAssertEqual(csv.headers, ["question", "answer"])
        XCTAssertEqual(csv.rows, [["What is DNS?", "Domain Name System"]])
    }

    func testQuotedCommaAndEscapedQuotes() throws {
        let text = "front,back\n\"Hello, world\",\"She said \"\"hi\"\"\"\n"
        let csv = try CSVParser.parse(text: text)
        XCTAssertEqual(csv.rows, [["Hello, world", "She said \"hi\""]])
    }

    func testEmbeddedNewlineInQuotedField() throws {
        let text = "front,back\n\"line one\nline two\",answer\n"
        let csv = try CSVParser.parse(text: text)
        XCTAssertEqual(csv.rows, [["line one\nline two", "answer"]])
    }

    func testCRLFAndCRLineEndings() throws {
        let crlf = try CSVParser.parse(text: "a,b\r\n1,2\r\n3,4\r\n")
        XCTAssertEqual(crlf.rows, [["1", "2"], ["3", "4"]])

        let cr = try CSVParser.parse(text: "a,b\r1,2\r")
        XCTAssertEqual(cr.rows, [["1", "2"]])
    }

    func testUTF8BOMIsStripped() throws {
        let data = Data([0xEF, 0xBB, 0xBF]) + Data("front,back\nq,a\n".utf8)
        let csv = try CSVParser.parse(data: data)
        XCTAssertEqual(csv.headers, ["front", "back"])
        XCTAssertEqual(csv.rows, [["q", "a"]])
    }

    func testRaggedRowsArePaddedAndTruncated() throws {
        let csv = try CSVParser.parse(text: "a,b,c\n1,2\n1,2,3,4\n")
        XCTAssertEqual(csv.rows, [["1", "2", ""], ["1", "2", "3"]])
    }

    func testBlankLinesAreSkipped() throws {
        let csv = try CSVParser.parse(text: "a,b\n1,2\n\n\n3,4\n")
        XCTAssertEqual(csv.rows, [["1", "2"], ["3", "4"]])
    }

    func testEmptyHeadersGetPlaceholderNames() throws {
        let csv = try CSVParser.parse(text: "a,,c\n1,2,3\n")
        XCTAssertEqual(csv.headers, ["a", "Column 2", "c"])
    }

    func testEmptyFileThrows() {
        XCTAssertThrowsError(try CSVParser.parse(text: ""))
    }

    func testUnicodeContent() throws {
        let csv = try CSVParser.parse(text: "front,back\n日本語,Japanese 🇯🇵\n")
        XCTAssertEqual(csv.rows, [["日本語", "Japanese 🇯🇵"]])
    }
}

final class CSVExporterTests: XCTestCase {
    func testEscaping() {
        XCTAssertEqual(CSVExporter.escape("plain"), "plain")
        XCTAssertEqual(CSVExporter.escape("a,b"), "\"a,b\"")
        XCTAssertEqual(CSVExporter.escape("say \"hi\""), "\"say \"\"hi\"\"\"")
        XCTAssertEqual(CSVExporter.escape("line\nbreak"), "\"line\nbreak\"")
    }

    func testRoundTripThroughParser() throws {
        let headers = ["front", "back", "notes"]
        let rows = [
            ["Hello, world", "greeting", "has \"quotes\""],
            ["multi\nline", "", "日本語"],
        ]
        let text = CSVExporter.makeCSV(headers: headers, rows: rows)
        let parsed = try CSVParser.parse(text: text)
        XCTAssertEqual(parsed.headers, headers)
        XCTAssertEqual(parsed.rows, rows)
    }
}

final class ColumnMapperTests: XCTestCase {
    func testCommonHeadersAreDetected() {
        let mapping = ColumnMapper.suggestMapping(for: ["question", "answer", "notes", "tags"])
        XCTAssertEqual(mapping["question"], .field(.front))
        XCTAssertEqual(mapping["answer"], .field(.back))
        XCTAssertEqual(mapping["notes"], .field(.notes))
        XCTAssertEqual(mapping["tags"], .field(.tags))
    }

    func testUnknownHeadersBecomeCustom() {
        let mapping = ColumnMapper.suggestMapping(for: ["front", "back", "mnemonic"])
        XCTAssertEqual(mapping["mnemonic"], .custom)
    }

    func testFallbackAssignsFirstTwoColumns() {
        let mapping = ColumnMapper.suggestMapping(for: ["kolumna1", "kolumna2", "kolumna3"])
        XCTAssertEqual(mapping["kolumna1"], .field(.front))
        XCTAssertEqual(mapping["kolumna2"], .field(.back))
        XCTAssertEqual(mapping["kolumna3"], .custom)
    }

    func testNoDuplicateFieldAssignments() {
        let mapping = ColumnMapper.suggestMapping(for: ["question", "prompt", "answer"])
        let frontCount = mapping.values.filter { $0 == .field(.front) }.count
        XCTAssertEqual(frontCount, 1)
    }

    func testCaseInsensitiveDetection() {
        let mapping = ColumnMapper.suggestMapping(for: ["Question", "ANSWER"])
        XCTAssertEqual(mapping["Question"], .field(.front))
        XCTAssertEqual(mapping["ANSWER"], .field(.back))
    }
}

import Foundation

/// A parsed CSV document: header row plus data rows, all padded to the
/// header's column count.
struct ParsedCSV: Equatable, Sendable {
    var headers: [String]
    var rows: [[String]]
}

enum CSVError: LocalizedError {
    case undecodable
    case empty

    var errorDescription: String? {
        switch self {
        case .undecodable: return "The file could not be read as text. FlashDeck supports UTF-8 CSV files."
        case .empty: return "The CSV file contains no data."
        }
    }
}

/// RFC 4180 CSV parser implemented as a character state machine.
/// Handles quoted fields, escaped quotes (""), embedded commas and newlines,
/// CR / LF / CRLF line endings, and a leading UTF-8 BOM.
enum CSVParser {
    /// Parses raw text into rows of fields.
    static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var field = ""
        var row: [String] = []
        var inQuotes = false

        var iterator = text.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar? = iterator.next()

        // Strip BOM.
        if pending == "\u{FEFF}" { pending = iterator.next() }

        func endField() {
            row.append(field)
            field = ""
        }
        func endRow() {
            endField()
            rows.append(row)
            row = []
        }

        while let scalar = pending {
            pending = iterator.next()
            if inQuotes {
                if scalar == "\"" {
                    if pending == "\"" {
                        field.unicodeScalars.append("\"")
                        pending = iterator.next()
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                }
            } else {
                switch scalar {
                case "\"":
                    inQuotes = true
                case ",":
                    endField()
                case "\r":
                    if pending == "\n" { pending = iterator.next() }
                    endRow()
                case "\n":
                    endRow()
                default:
                    field.unicodeScalars.append(scalar)
                }
            }
        }

        // Flush a final unterminated row.
        if !field.isEmpty || !row.isEmpty {
            endRow()
        }

        // Drop rows that are entirely empty (e.g. trailing blank lines).
        return rows.filter { row in !row.allSatisfy(\.isEmpty) }
    }

    /// Parses file data into headers + rows. Tries UTF-8 first, then Latin-1.
    static func parse(data: Data) throws -> ParsedCSV {
        guard let text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1) else {
            throw CSVError.undecodable
        }
        return try parse(text: text)
    }

    static func parse(text: String) throws -> ParsedCSV {
        let rows = parseRows(text)
        guard let headerRow = rows.first else { throw CSVError.empty }

        let headers = headerRow.enumerated().map { index, name -> String in
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? "Column \(index + 1)" : trimmed
        }

        let width = headers.count
        let body = rows.dropFirst().map { row -> [String] in
            if row.count == width { return row }
            if row.count < width { return row + Array(repeating: "", count: width - row.count) }
            return Array(row.prefix(width))
        }
        return ParsedCSV(headers: headers, rows: Array(body))
    }
}

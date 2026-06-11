import Foundation

/// Serializes rows back to RFC 4180 CSV with proper escaping.
enum CSVExporter {
    /// Quotes a field when it contains a comma, quote, or line break.
    static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    static func makeCSV(headers: [String], rows: [[String]]) -> String {
        var lines = [headers.map(escape).joined(separator: ",")]
        lines.append(contentsOf: rows.map { row in
            row.map(escape).joined(separator: ",")
        })
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}

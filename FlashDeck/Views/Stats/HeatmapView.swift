import SwiftUI

/// GitHub-style activity heatmap: the last 26 weeks as columns, weekdays as
/// rows, color intensity proportional to review count.
struct HeatmapView: View {
    let reviewsPerDay: [Date: Int]

    private let weeks = 26
    private let cellSize: CGFloat = 13
    private let cellSpacing: CGFloat = 3

    var body: some View {
        let grid = buildGrid()
        let peak = max(1, grid.flatMap { $0 }.compactMap { $0?.count }.max() ?? 1)

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: cellSpacing) {
                ForEach(grid.indices, id: \.self) { weekIndex in
                    VStack(spacing: cellSpacing) {
                        ForEach(0..<7, id: \.self) { dayIndex in
                            cell(grid[weekIndex][dayIndex], peak: peak)
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityLabel("Heatmap of daily review activity for the last \(weeks) weeks")
    }

    private struct Day {
        let date: Date
        let count: Int
    }

    /// `weeks` columns × 7 rows, oldest week first; nil for future days.
    private func buildGrid() -> [[Day?]] {
        let calendar = Calendar.current
        let today = Date.now.startOfDay
        let weekday = calendar.component(.weekday, from: today) // 1...7
        let thisWeekStart = today.adding(days: -(weekday - 1))
        let firstWeekStart = thisWeekStart.adding(days: -7 * (weeks - 1))

        return (0..<weeks).map { week in
            (0..<7).map { day -> Day? in
                let date = firstWeekStart.adding(days: week * 7 + day)
                guard date <= today else { return nil }
                return Day(date: date, count: reviewsPerDay[date] ?? 0)
            }
        }
    }

    @ViewBuilder
    private func cell(_ day: Day?, peak: Int) -> some View {
        if let day {
            RoundedRectangle(cornerRadius: 3)
                .fill(color(for: day.count, peak: peak))
                .frame(width: cellSize, height: cellSize)
                .help("\(day.count) review\(day.count == 1 ? "" : "s") on \(day.date.formatted(date: .abbreviated, time: .omitted))")
        } else {
            Color.clear
                .frame(width: cellSize, height: cellSize)
        }
    }

    private func color(for count: Int, peak: Int) -> Color {
        guard count > 0 else { return Color.primary.opacity(0.07) }
        let intensity = 0.25 + 0.75 * min(1, Double(count) / Double(peak))
        return Color.accentColor.opacity(intensity)
    }
}

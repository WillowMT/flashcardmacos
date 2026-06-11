import Charts
import Combine
import SwiftData
import SwiftUI

/// Live statistics dashboard: metric tiles, review activity line chart,
/// answer distribution, due forecast, and a yearly heatmap.
struct StatisticsDashboardView: View {
    let scope: StatisticsViewModel.Scope

    @Environment(\.modelContext) private var context
    @State private var viewModel: StatisticsViewModel?

    private let tileColumns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        ScrollView {
            if let viewModel {
                dashboard(viewModel.stats)
                    .padding(20)
            } else {
                ProgressView()
                    .padding(60)
            }
        }
        .background(.background)
        .task {
            if viewModel == nil {
                viewModel = StatisticsViewModel(scope: scope, context: context)
            }
            viewModel?.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .flashDeckDataChanged)) { _ in
            viewModel?.refresh()
        }
    }

    private func dashboard(_ stats: StudyStatistics) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            LazyVGrid(columns: tileColumns, spacing: 12) {
                StatTile(title: "Today", value: "\(stats.reviewsToday)",
                         subtitle: "reviews", icon: "sun.max", color: .orange)
                StatTile(title: "This Week", value: "\(stats.reviewsThisWeek)",
                         subtitle: "reviews", icon: "calendar", color: .blue)
                StatTile(title: "This Month", value: "\(stats.reviewsThisMonth)",
                         subtitle: "reviews", icon: "calendar.badge.clock", color: .indigo)
                StatTile(title: "All Time", value: "\(stats.totalReviews)",
                         subtitle: "reviews", icon: "infinity", color: .purple)
                StatTile(title: "Retention", value: stats.retentionRate?.asPercent ?? "—",
                         subtitle: "review-stage recall", icon: "brain.head.profile", color: .green)
                StatTile(title: "Success Rate", value: stats.successRate?.asPercent ?? "—",
                         subtitle: "all answers", icon: "checkmark.circle", color: .teal)
                StatTile(title: "Avg Quality",
                         value: stats.averageQuality.map { String(format: "%.2f", $0) } ?? "—",
                         subtitle: "1 = again · 4 = easy", icon: "dial.medium", color: .pink)
                StatTile(title: "Streak", value: "\(stats.streakDays)",
                         subtitle: stats.streakDays == 1 ? "day" : "days", icon: "flame", color: .red)
                StatTile(title: "Due Now", value: "\(stats.dueNow)",
                         subtitle: "cards waiting", icon: "clock.badge.exclamationmark", color: .orange)
                StatTile(title: "New Done Today", value: "\(stats.newCardsCompletedToday)",
                         subtitle: "of \(stats.newRemaining) remaining", icon: "sparkles", color: .blue)
            }

            chartCard("Review Activity — Last 30 Days") {
                activityChart(stats)
            }

            HStack(alignment: .top, spacing: 16) {
                chartCard("Answer Distribution") {
                    distributionChart(stats)
                }
                chartCard("Due Forecast — Next 30 Days") {
                    forecastChart(stats)
                }
            }

            chartCard("Yearly Heatmap") {
                HeatmapView(reviewsPerDay: stats.reviewsPerDay)
            }
        }
    }

    // MARK: - Charts

    private func activityChart(_ stats: StudyStatistics) -> some View {
        let days = (0..<30).reversed().map { offset -> (day: Date, count: Int) in
            let day = Date.now.startOfDay.adding(days: -offset)
            return (day, stats.reviewsPerDay[day] ?? 0)
        }
        return Chart(days, id: \.day) { point in
            AreaMark(x: .value("Day", point.day, unit: .day),
                     y: .value("Reviews", point.count))
                .foregroundStyle(.linearGradient(colors: [.accentColor.opacity(0.32), .clear],
                                                 startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Day", point.day, unit: .day),
                     y: .value("Reviews", point.count))
                .foregroundStyle(Color.accentColor)
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2))
        }
        .frame(height: 180)
        .accessibilityLabel("Line chart of reviews per day over the last 30 days")
    }

    private func distributionChart(_ stats: StudyStatistics) -> some View {
        Chart(ReviewRating.allCases) { rating in
            BarMark(x: .value("Answer", rating.displayName),
                    y: .value("Count", stats.ratingCounts[rating] ?? 0))
                .foregroundStyle(rating.tint.gradient)
                .cornerRadius(4)
        }
        .frame(height: 170)
        .accessibilityLabel("Bar chart of answer ratings")
    }

    private func forecastChart(_ stats: StudyStatistics) -> some View {
        let days = (0..<30).map { offset -> (day: Date, count: Int) in
            let day = Date.now.startOfDay.adding(days: offset)
            return (day, stats.forecast[day] ?? 0)
        }
        return Chart(days, id: \.day) { point in
            BarMark(x: .value("Day", point.day, unit: .day),
                    y: .value("Cards due", point.count))
                .foregroundStyle(Color.green.gradient)
                .cornerRadius(2)
        }
        .frame(height: 170)
        .accessibilityLabel("Bar chart of cards becoming due over the next 30 days")
    }

    private func chartCard<Content: View>(_ title: String,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.separator.opacity(0.6), lineWidth: 1)
        }
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.separator.opacity(0.6), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value) \(subtitle)")
    }
}

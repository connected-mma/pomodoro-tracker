import SwiftUI
import Charts

struct StatsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: Settings

    var body: some View {
        let stats = Stats(sessions: store.sessions)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    tile("Today", formatDuration(stats.todaySeconds), "\(stats.todayCount) sessions")
                    tile("This week", formatDuration(stats.weekSeconds), "\(stats.weekCount) sessions")
                    tile("Streak", "\(stats.streak)", stats.streak == 1 ? "day" : "days")
                }

                WeekSummaryCard(stats: stats)

                Text("Last 16 weeks").font(.subheadline).foregroundStyle(.secondary)
                HeatmapView(weeks: stats.heatmap(weeks: 16))

                InsightsRow(stats: stats)

                Text("Last 7 days (minutes)").font(.subheadline).foregroundStyle(.secondary)
                Chart(stats.last7Days) { d in
                    BarMark(x: .value("Day", d.day, unit: .day), y: .value("Minutes", d.minutes))
                        .foregroundStyle(Color.red.gradient)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                    }
                }
                .frame(height: 110)

                if settings.dailyGoal > 0 {
                    Text("Daily goal (\(settings.dailyGoal) sessions) hit on \(stats.daysGoalReached(target: settings.dailyGoal)) of the last 7 days")
                        .font(.callout)
                }

                Text("This week by task").font(.subheadline).foregroundStyle(.secondary)
                if stats.perTask.isEmpty {
                    Text("No sessions yet.").foregroundStyle(.tertiary)
                } else {
                    ForEach(stats.perTask) { t in
                        HStack {
                            Text(t.task).lineLimit(1)
                            Spacer()
                            Text(formatDuration(t.seconds)).foregroundStyle(.secondary)
                        }
                        .font(.callout)
                    }
                }
            }
        }
    }

    private func tile(_ title: String, _ value: String, _ sub: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold))
            Text(sub).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct WeekSummaryCard: View {
    let stats: Stats

    var body: some View {
        let this = stats.weekSummary()
        let last = stats.weekSummary(weeksAgo: 1)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("This week").font(.headline)
                Spacer()
                if let change = this.percentChange(comparedTo: last) {
                    Label("\(abs(change))% \(change >= 0 ? "more" : "less") than last week",
                          systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.caption)
                        .foregroundStyle(change >= 0 ? Color.green : Color.orange)
                } else if last.seconds == 0 {
                    Text("No data for last week").font(.caption).foregroundStyle(.secondary)
                }
            }
            if this.seconds == 0 {
                Text("No focus time yet this week.").font(.callout).foregroundStyle(.secondary)
            } else {
                Text("\(formatDuration(this.seconds)) across \(this.sessions) sessions on \(this.activeDays) \(this.activeDays == 1 ? "day" : "days")")
                    .font(.callout)
                if let best = this.bestDay {
                    Text("Best day: \(best.day.formatted(.dateTime.weekday(.wide))) (\(formatDuration(best.minutes * 60)))")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let top = this.topTask {
                    Text("Most focused on: \(top.task) (\(formatDuration(top.seconds)))")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct HeatmapView: View {
    let weeks: [[HeatCell]]

    private func color(for cell: HeatCell) -> Color {
        if cell.isFuture { return Color.clear }
        switch cell.level {
        case 0: return Color.secondary.opacity(0.15)
        case 1: return Color.red.opacity(0.3)
        case 2: return Color.red.opacity(0.5)
        case 3: return Color.red.opacity(0.75)
        default: return Color.red
        }
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                VStack(spacing: 3) {
                    ForEach(week) { cell in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(color(for: cell))
                            .frame(width: 14, height: 14)
                            .help(cell.isFuture ? "" :
                                  "\(cell.date.formatted(date: .abbreviated, time: .omitted)): \(formatDuration(cell.focusSeconds)), \(cell.sessions) sessions")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct InsightsRow: View {
    let stats: Stats

    var body: some View {
        HStack(alignment: .top) {
            insight("Longest streak", stats.longestStreak == 0 ? "–" : "\(stats.longestStreak) \(stats.longestStreak == 1 ? "day" : "days")")
            insight("Best time", stats.bestHour.map(hourRangeLabel) ?? "–")
            insight("Avg per day", stats.averageSessionsPerActiveDay.map { String(format: "%.1f", $0) } ?? "–")
        }
    }

    private func insight(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
    }
}

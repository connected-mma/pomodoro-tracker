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

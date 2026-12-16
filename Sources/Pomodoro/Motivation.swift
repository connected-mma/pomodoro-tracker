import Foundation

/// Progress toward the daily session goal. A target of 0 means the goal is switched off.
struct DailyGoal: Equatable {
    let completed: Int
    let target: Int

    var isEnabled: Bool { target > 0 }
    var isReached: Bool { isEnabled && completed >= target }
    var remaining: Int { max(0, target - completed) }
    var fraction: Double { isEnabled ? min(1, Double(completed) / Double(target)) : 0 }
    var label: String { isEnabled ? "\(completed)/\(target)" : "\(completed)" }
}

/// What to tell the user right after a focus session is completed.
struct CompletionMessage: Equatable {
    let text: String
    /// True only for the session that reaches the goal exactly, so the celebration happens once a day.
    let reachedGoalNow: Bool

    static func make(completedToday: Int, target: Int) -> CompletionMessage {
        guard target > 0 else {
            let noun = completedToday == 1 ? "session" : "sessions"
            return CompletionMessage(text: "\(completedToday) \(noun) today.", reachedGoalNow: false)
        }
        if completedToday < target {
            return CompletionMessage(text: "\(completedToday) down, \(target - completedToday) to go.", reachedGoalNow: false)
        }
        if completedToday == target {
            return CompletionMessage(text: "Daily goal reached! 🎉", reachedGoalNow: true)
        }
        return CompletionMessage(text: "Bonus session! \(completedToday) today.", reachedGoalNow: false)
    }
}

enum StreakSummary {
    static func text(streak: Int, completedToday: Int) -> String {
        if streak == 0 { return "Start a streak today" }
        let base = "🔥 \(streak)-day streak"
        return completedToday > 0 ? base : "\(base) · keep it going today"
    }
}

extension Stats {
    /// How many of the last 7 days (including today) had at least `target` completed sessions.
    func daysGoalReached(target: Int) -> Int {
        guard target > 0 else { return 0 }
        return (0..<7).filter { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: startOfToday)!
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            return sessions.filter { $0.completed && $0.start >= day && $0.start < next }.count >= target
        }.count
    }
}

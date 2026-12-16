import Foundation

// MARK: - Heatmap

struct HeatCell: Identifiable, Equatable {
    let date: Date
    let focusSeconds: TimeInterval
    let sessions: Int
    let isFuture: Bool
    var id: Date { date }

    var level: Int { HeatCell.level(forMinutes: focusSeconds / 60) }

    /// 0 = nothing, 1...4 = increasing amounts of focus.
    static func level(forMinutes minutes: Double) -> Int {
        switch minutes {
        case ..<1: return 0
        case ..<25: return 1
        case ..<50: return 2
        case ..<100: return 3
        default: return 4
        }
    }
}

// MARK: - Weekly summary

struct WeekSummary {
    let weekStart: Date
    let seconds: TimeInterval
    let sessions: Int
    let activeDays: Int
    let bestDay: Stats.DayTotal?
    let topTask: Stats.TaskTotal?

    /// Whole-number percentage change versus a previous week, or nil if there is nothing to compare against.
    func percentChange(comparedTo previous: WeekSummary) -> Int? {
        guard previous.seconds > 0 else { return nil }
        return Int(((seconds - previous.seconds) / previous.seconds * 100).rounded())
    }
}

// MARK: - Stats extensions

extension Stats {
    /// Columns of weeks (oldest first); each column has 7 cells starting on the calendar's first weekday.
    func heatmap(weeks: Int = 16) -> [[HeatCell]] {
        guard weeks > 0 else { return [] }
        let firstWeek = calendar.date(byAdding: .day, value: -7 * (weeks - 1), to: startOfWeek)!
        return (0..<weeks).map { week in
            (0..<7).map { dayIndex in
                let date = calendar.date(byAdding: .day, value: week * 7 + dayIndex, to: firstWeek)!
                let next = calendar.date(byAdding: .day, value: 1, to: date)!
                let day = focus.filter { $0.start >= date && $0.start < next }
                return HeatCell(date: date,
                                focusSeconds: day.reduce(0) { $0 + $1.seconds },
                                sessions: day.filter(\.completed).count,
                                isFuture: date > startOfToday)
            }
        }
    }

    func weekSummary(weeksAgo: Int = 0) -> WeekSummary {
        let start = calendar.date(byAdding: .day, value: -7 * weeksAgo, to: startOfWeek)!
        let end = calendar.date(byAdding: .day, value: 7, to: start)!
        let inWeek = focus.filter { $0.start >= start && $0.start < end }

        var perDay: [Date: TimeInterval] = [:]
        for s in inWeek { perDay[calendar.startOfDay(for: s.start), default: 0] += s.seconds }
        let best = perDay.max { a, b in a.value < b.value || (a.value == b.value && a.key > b.key) }

        var perTask: [String: TimeInterval] = [:]
        for s in inWeek where !s.task.isEmpty { perTask[s.task, default: 0] += s.seconds }
        let top = perTask.max { a, b in a.value < b.value || (a.value == b.value && a.key > b.key) }

        return WeekSummary(
            weekStart: start,
            seconds: inWeek.reduce(0) { $0 + $1.seconds },
            sessions: inWeek.filter(\.completed).count,
            activeDays: perDay.count,
            bestDay: best.map { DayTotal(day: $0.key, minutes: $0.value / 60) },
            topTask: top.map { TaskTotal(task: $0.key, seconds: $0.value) })
    }

    /// Longest run of consecutive days with at least one completed session, over all history.
    var longestStreak: Int {
        let days = Set(sessions.filter(\.completed).map { calendar.startOfDay(for: $0.start) }).sorted()
        var longest = 0, current = 0
        var previous: Date?
        for day in days {
            if let previous, calendar.date(byAdding: .day, value: 1, to: previous) == day {
                current += 1
            } else {
                current = 1
            }
            longest = max(longest, current)
            previous = day
        }
        return longest
    }

    /// The hour of day (0...23) in which the most focus time was started. Ties go to the earlier hour.
    var bestHour: Int? {
        var perHour: [Int: TimeInterval] = [:]
        for s in focus { perHour[calendar.component(.hour, from: s.start), default: 0] += s.seconds }
        return perHour.max { a, b in a.value < b.value || (a.value == b.value && a.key > b.key) }?.key
    }

    var averageSessionsPerActiveDay: Double? {
        let done = sessions.filter(\.completed)
        let days = Set(done.map { calendar.startOfDay(for: $0.start) })
        guard !days.isEmpty else { return nil }
        return Double(done.count) / Double(days.count)
    }
}

/// "9–10 AM", "11 AM–12 PM", "11 PM–12 AM".
func hourRangeLabel(_ hour: Int) -> String {
    func parts(_ h: Int) -> (number: Int, suffix: String) {
        let h = ((h % 24) + 24) % 24
        let number = h % 12 == 0 ? 12 : h % 12
        return (number, h < 12 ? "AM" : "PM")
    }
    let start = parts(hour), end = parts(hour + 1)
    return start.suffix == end.suffix
        ? "\(start.number)–\(end.number) \(end.suffix)"
        : "\(start.number) \(start.suffix)–\(end.number) \(end.suffix)"
}

// MARK: - Adding and editing sessions by hand

struct SessionDraft: Identifiable, Equatable {
    enum Problem: Equatable {
        case durationTooShort, durationTooLong, endsInFuture

        var message: String {
            switch self {
            case .durationTooShort: return "Duration must be at least 1 minute."
            case .durationTooLong: return "Duration can't be longer than \(SessionDraft.maxMinutes / 60) hours."
            case .endsInFuture: return "That session would end in the future."
            }
        }
    }

    static let maxMinutes = 240

    let id: UUID
    let isNew: Bool
    var task: String
    var start: Date
    var minutes: Int
    var completed: Bool

    /// A blank draft for a session that just finished (starting `defaultMinutes` ago).
    static func new(now: Date = Date(), defaultMinutes: Int = 25) -> SessionDraft {
        SessionDraft(id: UUID(), isNew: true, task: "",
                     start: now.addingTimeInterval(-TimeInterval(defaultMinutes * 60)),
                     minutes: defaultMinutes, completed: true)
    }

    init(id: UUID, isNew: Bool, task: String, start: Date, minutes: Int, completed: Bool) {
        self.id = id; self.isNew = isNew; self.task = task
        self.start = start; self.minutes = minutes; self.completed = completed
    }

    init(editing record: SessionRecord) {
        self.init(id: record.id, isNew: false, task: record.task, start: record.start,
                  minutes: max(1, Int((record.seconds / 60).rounded())), completed: record.completed)
    }

    func problems(now: Date = Date()) -> [Problem] {
        var result: [Problem] = []
        if minutes < 1 { result.append(.durationTooShort) }
        if minutes > Self.maxMinutes { result.append(.durationTooLong) }
        if start.addingTimeInterval(TimeInterval(max(minutes, 0) * 60)) > now { result.append(.endsInFuture) }
        return result
    }

    func isValid(now: Date = Date()) -> Bool { problems(now: now).isEmpty }

    func makeRecord() -> SessionRecord {
        SessionRecord(id: id, task: task.trimmingCharacters(in: .whitespacesAndNewlines),
                      start: start, seconds: TimeInterval(minutes * 60), completed: completed)
    }
}

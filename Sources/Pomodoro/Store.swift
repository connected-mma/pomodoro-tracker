import Foundation

struct SessionRecord: Codable, Identifiable {
    var id = UUID()
    var task: String
    var start: Date
    var seconds: TimeInterval
    var completed: Bool
}

final class Store: ObservableObject {
    @Published private(set) var sessions: [SessionRecord] = []
    private let url: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pomodoro", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("sessions.json")
        load()
    }

    init(url: URL) {
        self.url = url
        load()
    }

    /// Keeps the list newest-first by start time, so a backdated session lands in the right place.
    func add(_ record: SessionRecord) {
        let index = sessions.firstIndex { $0.start <= record.start } ?? sessions.count
        sessions.insert(record, at: index)
        save()
    }

    /// Replaces the record with the same id. Returns false if it no longer exists.
    @discardableResult
    func update(_ record: SessionRecord) -> Bool {
        guard let existing = sessions.firstIndex(where: { $0.id == record.id }) else { return false }
        sessions.remove(at: existing)
        let index = sessions.firstIndex { $0.start <= record.start } ?? sessions.count
        sessions.insert(record, at: index)
        save()
        return true
    }

    func delete(_ record: SessionRecord) {
        sessions.removeAll { $0.id == record.id }
        save()
    }

    func clear() {
        sessions = []
        save()
    }

    var recentTasks: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for s in sessions where !s.task.isEmpty && seen.insert(s.task).inserted {
            result.append(s.task)
            if result.count == 8 { break }
        }
        return result
    }

    private func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        sessions = ((try? decoder.decode([SessionRecord].self, from: data)) ?? [])
            .sorted { $0.start > $1.start }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(sessions) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

struct Stats {
    let sessions: [SessionRecord]
    var calendar = Calendar.current
    var now = Date()

    var focus: [SessionRecord] { sessions.filter { $0.seconds > 0 } }

    func seconds(since date: Date) -> TimeInterval {
        focus.filter { $0.start >= date }.reduce(0) { $0 + $1.seconds }
    }

    func completedCount(since date: Date) -> Int {
        sessions.filter { $0.completed && $0.start >= date }.count
    }

    var startOfToday: Date { calendar.startOfDay(for: now) }
    var startOfWeek: Date { calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday }

    var todaySeconds: TimeInterval { seconds(since: startOfToday) }
    var weekSeconds: TimeInterval { seconds(since: startOfWeek) }
    var todayCount: Int { completedCount(since: startOfToday) }
    var weekCount: Int { completedCount(since: startOfWeek) }

    var streak: Int {
        let days = Set(sessions.filter(\.completed).map { calendar.startOfDay(for: $0.start) })
        var day = startOfToday
        if !days.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), days.contains(yesterday) else { return 0 }
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    struct DayTotal: Identifiable {
        let day: Date
        let minutes: Double
        var id: Date { day }
    }

    var last7Days: [DayTotal] {
        (0..<7).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: startOfToday)!
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            let total = focus.filter { $0.start >= day && $0.start < next }.reduce(0) { $0 + $1.seconds }
            return DayTotal(day: day, minutes: total / 60)
        }
    }

    struct TaskTotal: Identifiable {
        let task: String
        let seconds: TimeInterval
        var id: String { task }
    }

    var perTask: [TaskTotal] {
        var totals: [String: TimeInterval] = [:]
        for s in focus where s.start >= startOfWeek {
            totals[s.task.isEmpty ? "No label" : s.task, default: 0] += s.seconds
        }
        return totals.map { TaskTotal(task: $0.key, seconds: $0.value) }.sorted { $0.seconds > $1.seconds }
    }
}

func formatDuration(_ seconds: TimeInterval) -> String {
    let minutes = Int((seconds / 60).rounded())
    if minutes < 60 { return "\(minutes)m" }
    return "\(minutes / 60)h \(minutes % 60)m"
}

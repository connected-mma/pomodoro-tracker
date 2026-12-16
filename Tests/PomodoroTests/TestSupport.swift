import Foundation
@testable import Pomodoro

/// Controllable clock so engine tests never wait in real time.
final class FakeClock {
    var now: Date
    init(_ start: Date = TestDates.now) { now = start }
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

enum TestDates {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2 // Monday
        return c
    }()

    /// Wednesday 2026-12-16 12:00 UTC (week starts Monday 2026-12-14).
    static let now = date(2026, 12, 16, 12)

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    /// A date `days` before `now`, at the same time of day.
    static func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: now)!
    }
}

func makeSession(_ task: String = "", start: Date = TestDates.now, minutes: Double = 25, completed: Bool = true) -> SessionRecord {
    SessionRecord(task: task, start: start, seconds: minutes * 60, completed: completed)
}

func makeStats(_ sessions: [SessionRecord]) -> Stats {
    Stats(sessions: sessions, calendar: TestDates.calendar, now: TestDates.now)
}

/// A Settings instance backed by a throwaway UserDefaults suite.
func makeSettings() -> (Settings, UserDefaults, String) {
    let name = "pomodoro.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    return (Settings(defaults: defaults), defaults, name)
}

func makeTempStoreURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("pomodoro-tests-\(UUID().uuidString)")
        .appendingPathComponent("sessions.json")
}

func makeStore(url: URL = makeTempStoreURL()) -> Store {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    return Store(url: url)
}

/// Deterministic random numbers (SplitMix64) so shuffling tests are repeatable.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

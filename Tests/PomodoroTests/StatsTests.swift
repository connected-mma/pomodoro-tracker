import Testing
import Foundation
@testable import Pomodoro

@Suite("Stats")
struct StatsTests {
    @Test func emptyHistoryIsAllZero() {
        let stats = makeStats([])
        #expect(stats.todaySeconds == 0)
        #expect(stats.weekSeconds == 0)
        #expect(stats.todayCount == 0)
        #expect(stats.weekCount == 0)
        #expect(stats.streak == 0)
        #expect(stats.perTask.isEmpty)
    }

    @Test func todayCountsOnlyTodaysSessions() {
        let stats = makeStats([
            makeSession(start: TestDates.now, minutes: 25),
            makeSession(start: TestDates.now, minutes: 10),
            makeSession(start: TestDates.daysAgo(1), minutes: 25),
        ])
        #expect(stats.todaySeconds == 35 * 60)
        #expect(stats.todayCount == 2)
    }

    @Test func skippedSessionsAddTimeButNotCount() {
        let stats = makeStats([
            makeSession(minutes: 25, completed: true),
            makeSession(minutes: 7, completed: false),
        ])
        #expect(stats.todaySeconds == 32 * 60)
        #expect(stats.todayCount == 1)
    }

    @Test func weekStartsOnConfiguredFirstWeekday() {
        let stats = makeStats([])
        #expect(stats.startOfWeek == TestDates.date(2026, 12, 14, 0))
        #expect(stats.startOfToday == TestDates.date(2026, 12, 16, 0))
    }

    @Test func weekIncludesMondayButNotSunday() {
        let stats = makeStats([
            makeSession(start: TestDates.date(2026, 12, 14, 0, 0), minutes: 25),   // Monday 00:00
            makeSession(start: TestDates.date(2026, 12, 13, 23, 59), minutes: 25), // Sunday night
        ])
        #expect(stats.weekCount == 1)
        #expect(stats.weekSeconds == 25 * 60)
    }

    // MARK: streak

    @Test func streakIsOneWhenOnlyTodayHasASession() {
        #expect(makeStats([makeSession(start: TestDates.now)]).streak == 1)
    }

    @Test func streakSurvivesIfYesterdayWasLastActiveDay() {
        let stats = makeStats([
            makeSession(start: TestDates.daysAgo(1)),
            makeSession(start: TestDates.daysAgo(2)),
        ])
        #expect(stats.streak == 2)
    }

    @Test func streakCountsConsecutiveDays() {
        let stats = makeStats((0..<5).map { makeSession(start: TestDates.daysAgo($0)) })
        #expect(stats.streak == 5)
    }

    @Test func streakBreaksOnAGap() {
        let stats = makeStats([
            makeSession(start: TestDates.daysAgo(0)),
            makeSession(start: TestDates.daysAgo(1)),
            makeSession(start: TestDates.daysAgo(3)),
        ])
        #expect(stats.streak == 2)
    }

    @Test func streakIsZeroIfLastSessionWasTwoDaysAgo() {
        #expect(makeStats([makeSession(start: TestDates.daysAgo(2))]).streak == 0)
    }

    @Test func skippedSessionsDoNotCountTowardStreak() {
        #expect(makeStats([makeSession(start: TestDates.now, completed: false)]).streak == 0)
    }

    @Test func multipleSessionsInADayCountOnce() {
        let stats = makeStats([
            makeSession(start: TestDates.date(2026, 12, 16, 8)),
            makeSession(start: TestDates.date(2026, 12, 16, 9)),
            makeSession(start: TestDates.date(2026, 12, 16, 10)),
        ])
        #expect(stats.streak == 1)
    }

    // MARK: chart

    @Test func last7DaysHasSevenEntriesOldestFirstEndingToday() {
        let days = makeStats([]).last7Days
        #expect(days.count == 7)
        #expect(days.first?.day == TestDates.calendar.startOfDay(for: TestDates.daysAgo(6)))
        #expect(days.last?.day == TestDates.calendar.startOfDay(for: TestDates.now))
        #expect(days.map(\.day) == days.map(\.day).sorted())
    }

    @Test func last7DaysSumsMinutesPerDayAndIgnoresOlderSessions() {
        let days = makeStats([
            makeSession(start: TestDates.now, minutes: 25),
            makeSession(start: TestDates.now, minutes: 5),
            makeSession(start: TestDates.daysAgo(6), minutes: 40),
            makeSession(start: TestDates.daysAgo(7), minutes: 99),
        ]).last7Days
        #expect(days.last?.minutes == 30)
        #expect(days.first?.minutes == 40)
        #expect(days.dropFirst().dropLast().allSatisfy { $0.minutes == 0 })
    }

    // MARK: per task

    @Test func perTaskGroupsAndSortsByTimeDescending() {
        let tasks = makeStats([
            makeSession("Write", minutes: 25),
            makeSession("Read", minutes: 50),
            makeSession("Write", minutes: 25, completed: false),
            makeSession("Write", minutes: 5),
        ]).perTask
        #expect(tasks.map(\.task) == ["Write", "Read"])
        #expect(tasks.first?.seconds == 55.0 * 60)
        #expect(tasks.last?.seconds == 50.0 * 60)
    }

    @Test func perTaskNamesUnlabelledSessions() {
        let tasks = makeStats([makeSession("", minutes: 25)]).perTask
        #expect(tasks.map(\.task) == ["No label"])
    }

    @Test func perTaskOnlyIncludesThisWeek() {
        let tasks = makeStats([
            makeSession("Old", start: TestDates.date(2026, 12, 13), minutes: 25),
            makeSession("New", start: TestDates.date(2026, 12, 14), minutes: 25),
        ]).perTask
        #expect(tasks.map(\.task) == ["New"])
    }
}

@Suite("formatDuration")
struct FormatDurationTests {
    struct Case: Sendable {
        let seconds: Double
        let expected: String
    }

    static let cases: [Case] = [
        Case(seconds: 0, expected: "0m"),
        Case(seconds: 29, expected: "0m"),
        Case(seconds: 30, expected: "1m"),
        Case(seconds: 25 * 60, expected: "25m"),
        Case(seconds: 59 * 60, expected: "59m"),
        Case(seconds: 60 * 60, expected: "1h 0m"),
        Case(seconds: 90 * 60, expected: "1h 30m"),
        Case(seconds: 125 * 60, expected: "2h 5m"),
    ]

    @Test(arguments: cases)
    func formats(_ c: Case) {
        #expect(formatDuration(c.seconds) == c.expected)
    }
}

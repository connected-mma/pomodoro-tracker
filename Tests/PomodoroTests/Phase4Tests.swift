import Testing
import Foundation
@testable import Pomodoro

// MARK: - Store: ordering and updating

@Suite("Store – backdated sessions and editing")
struct StoreEditingTests {
    @Test func backdatedSessionsLandInTheirChronologicalPlace() {
        let store = makeStore()
        store.add(makeSession("today", start: TestDates.now))
        store.add(makeSession("three days ago", start: TestDates.daysAgo(3)))
        store.add(makeSession("yesterday", start: TestDates.daysAgo(1)))
        #expect(store.sessions.map(\.task) == ["today", "yesterday", "three days ago"])
    }

    @Test func aFutureDatedAddGoesToTheFront() {
        let store = makeStore()
        store.add(makeSession("a", start: TestDates.now))
        store.add(makeSession("b", start: TestDates.now.addingTimeInterval(3600)))
        #expect(store.sessions.map(\.task) == ["b", "a"])
    }

    @Test func orderSurvivesAReload() {
        let url = makeTempStoreURL()
        let store = makeStore(url: url)
        store.add(makeSession("new", start: TestDates.now))
        store.add(makeSession("old", start: TestDates.daysAgo(5)))
        #expect(Store(url: url).sessions.map(\.task) == ["new", "old"])
    }

    @Test func aBackdatedSessionDoesNotBecomeTheMostRecentTask() {
        let store = makeStore()
        store.add(makeSession("current", start: TestDates.now))
        store.add(makeSession("forgotten", start: TestDates.daysAgo(2)))
        #expect(store.recentTasks == ["current", "forgotten"])
    }

    @Test func updateChangesTheFieldsAndPersists() {
        let url = makeTempStoreURL()
        let store = makeStore(url: url)
        let original = makeSession("before", start: TestDates.now, minutes: 25, completed: true)
        store.add(original)

        var edited = original
        edited.task = "after"
        edited.seconds = 40 * 60
        edited.completed = false
        #expect(store.update(edited))

        let reloaded = Store(url: url).sessions
        #expect(reloaded.count == 1)
        #expect(reloaded[0].id == original.id)
        #expect(reloaded[0].task == "after")
        #expect(reloaded[0].seconds == 40.0 * 60)
        #expect(reloaded[0].completed == false)
    }

    @Test func updatingTheStartTimeMovesTheSession() {
        let store = makeStore()
        let a = makeSession("a", start: TestDates.now)
        let b = makeSession("b", start: TestDates.daysAgo(1))
        store.add(a); store.add(b)
        #expect(store.sessions.map(\.task) == ["a", "b"])

        var moved = a
        moved.start = TestDates.daysAgo(3)
        store.update(moved)
        #expect(store.sessions.map(\.task) == ["b", "a"])
    }

    @Test func updatingAnUnknownSessionDoesNothing() {
        let store = makeStore()
        store.add(makeSession("only"))
        #expect(store.update(makeSession("ghost")) == false)
        #expect(store.sessions.map(\.task) == ["only"])
    }

    @Test func updateDoesNotDuplicate() {
        let store = makeStore()
        let record = makeSession("x")
        store.add(record)
        store.update(record)
        store.update(record)
        #expect(store.sessions.count == 1)
    }
}

// MARK: - Heatmap

@Suite("HeatCell levels")
struct HeatLevelTests {
    struct Case: Sendable { let minutes: Double; let level: Int }
    static let cases: [Case] = [
        Case(minutes: 0, level: 0), Case(minutes: 0.9, level: 0),
        Case(minutes: 1, level: 1), Case(minutes: 24.9, level: 1),
        Case(minutes: 25, level: 2), Case(minutes: 49.9, level: 2),
        Case(minutes: 50, level: 3), Case(minutes: 99.9, level: 3),
        Case(minutes: 100, level: 4), Case(minutes: 600, level: 4),
    ]

    @Test(arguments: cases)
    func levels(_ c: Case) {
        #expect(HeatCell.level(forMinutes: c.minutes) == c.level)
    }
}

@Suite("Stats.heatmap")
struct HeatmapTests {
    @Test func shapeIsWeeksByDays() {
        let grid = makeStats([]).heatmap(weeks: 16)
        #expect(grid.count == 16)
        #expect(grid.allSatisfy { $0.count == 7 })
    }

    @Test func zeroWeeksIsEmpty() {
        #expect(makeStats([]).heatmap(weeks: 0).isEmpty)
    }

    @Test func columnsRunOldestToNewestStartingOnTheFirstWeekday() {
        let stats = makeStats([])
        let grid = stats.heatmap(weeks: 16)
        #expect(grid.last?.first?.date == TestDates.date(2026, 12, 14, 0))         // Monday of this week
        #expect(grid.first?.first?.date == TestDates.calendar.date(byAdding: .day, value: -105, to: stats.startOfWeek))
    }

    @Test func cellsAreConsecutiveDays() {
        let cells = makeStats([]).heatmap(weeks: 4).flatMap { $0 }
        for (a, b) in zip(cells, cells.dropFirst()) {
            #expect(TestDates.calendar.date(byAdding: .day, value: 1, to: a.date) == b.date)
        }
    }

    @Test func daysAfterTodayAreMarkedAsFuture() {
        let thisWeek = makeStats([]).heatmap(weeks: 2).last!
        #expect(thisWeek.map(\.isFuture) == [false, false, false, true, true, true, true]) // Mon Tue Wed | Thu...Sun
    }

    @Test func todaysCellHoldsTodaysFocus() {
        let thisWeek = makeStats([makeSession(start: TestDates.now, minutes: 30)]).heatmap(weeks: 2).last!
        let today = thisWeek[2]
        #expect(today.focusSeconds == 30.0 * 60)
        #expect(today.sessions == 1)
        #expect(today.level == 2)
        #expect(thisWeek[1].focusSeconds == 0)
    }

    @Test func skippedTimeCountsAsFocusButNotAsASession() {
        let today = makeStats([makeSession(minutes: 10, completed: false)]).heatmap(weeks: 1).last![2]
        #expect(today.focusSeconds == 10.0 * 60)
        #expect(today.sessions == 0)
    }

    @Test func multipleSessionsOnADayAreSummed() {
        let today = makeStats([makeSession(minutes: 25), makeSession(minutes: 25), makeSession(minutes: 50)])
            .heatmap(weeks: 1).last![2]
        #expect(today.focusSeconds == 100.0 * 60)
        #expect(today.sessions == 3)
        #expect(today.level == 4)
    }

    @Test func sessionsOutsideTheWindowAreIgnored() {
        let old = makeSession(start: TestDates.daysAgo(200))
        #expect(makeStats([old]).heatmap(weeks: 4).flatMap { $0 }.allSatisfy { $0.focusSeconds == 0 })
    }

    @Test func theFirstDayOfTheWindowIsIncluded() {
        let stats = makeStats([])
        let firstDay = stats.heatmap(weeks: 3).first!.first!.date
        let grid = makeStats([makeSession(start: firstDay.addingTimeInterval(3600))]).heatmap(weeks: 3)
        #expect(grid.first!.first!.focusSeconds == 25.0 * 60)
    }
}

// MARK: - Weekly summary

@Suite("Stats.weekSummary")
struct WeekSummaryTests {
    @Test func emptyWeek() {
        let w = makeStats([]).weekSummary()
        #expect(w.seconds == 0)
        #expect(w.sessions == 0)
        #expect(w.activeDays == 0)
        #expect(w.bestDay == nil)
        #expect(w.topTask == nil)
    }

    @Test func totalsForThisWeek() {
        let w = makeStats([
            makeSession("a", start: TestDates.date(2026, 12, 14, 9), minutes: 25),
            makeSession("a", start: TestDates.date(2026, 12, 14, 10), minutes: 25),
            makeSession("b", start: TestDates.date(2026, 12, 16, 9), minutes: 50),
            makeSession("b", start: TestDates.date(2026, 12, 16, 11), minutes: 10, completed: false),
        ]).weekSummary()
        #expect(w.seconds == 110.0 * 60)
        #expect(w.sessions == 3)
        #expect(w.activeDays == 2)
    }

    @Test func bestDayIsTheOneWithMostFocus() {
        let w = makeStats([
            makeSession(start: TestDates.date(2026, 12, 14), minutes: 25),
            makeSession(start: TestDates.date(2026, 12, 15), minutes: 75),
            makeSession(start: TestDates.date(2026, 12, 16, 8), minutes: 25),
        ]).weekSummary()
        #expect(w.bestDay?.day == TestDates.date(2026, 12, 15, 0))
        #expect(w.bestDay?.minutes == 75)
    }

    @Test func bestDayTieGoesToTheEarlierDay() {
        let w = makeStats([
            makeSession(start: TestDates.date(2026, 12, 16, 8), minutes: 25),
            makeSession(start: TestDates.date(2026, 12, 14), minutes: 25),
        ]).weekSummary()
        #expect(w.bestDay?.day == TestDates.date(2026, 12, 14, 0))
    }

    @Test func topTaskIgnoresUnlabelledSessions() {
        let w = makeStats([
            makeSession("", minutes: 100),
            makeSession("Write", minutes: 25),
            makeSession("Read", minutes: 50),
            makeSession("Write", minutes: 20),
        ]).weekSummary()
        #expect(w.topTask?.task == "Read")
        #expect(w.topTask?.seconds == 50.0 * 60)
    }

    @Test func noTopTaskWhenNothingIsLabelled() {
        #expect(makeStats([makeSession("", minutes: 25)]).weekSummary().topTask == nil)
    }

    @Test func topTaskTieGoesAlphabetically() {
        let w = makeStats([makeSession("Zed", minutes: 25), makeSession("Alpha", minutes: 25)]).weekSummary()
        #expect(w.topTask?.task == "Alpha")
    }

    @Test func lastWeekIsASeparateWindow() {
        let stats = makeStats([
            makeSession("this", start: TestDates.date(2026, 12, 14, 0), minutes: 25),       // Monday 00:00
            makeSession("last", start: TestDates.date(2026, 12, 13, 23, 59), minutes: 40),  // Sunday night
            makeSession("last", start: TestDates.date(2026, 12, 7, 0), minutes: 20),        // previous Monday
            makeSession("older", start: TestDates.date(2026, 12, 6, 23), minutes: 99),
        ])
        #expect(stats.weekSummary().seconds == 25.0 * 60)
        #expect(stats.weekSummary(weeksAgo: 1).seconds == 60.0 * 60)
        #expect(stats.weekSummary(weeksAgo: 1).weekStart == TestDates.date(2026, 12, 7, 0))
        #expect(stats.weekSummary(weeksAgo: 1).topTask?.task == "last")
    }

    @Test func percentChange() {
        func week(_ minutes: Double) -> WeekSummary {
            makeStats(minutes == 0 ? [] : [makeSession(minutes: minutes)]).weekSummary()
        }
        #expect(week(150).percentChange(comparedTo: week(100)) == 50)
        #expect(week(75).percentChange(comparedTo: week(100)) == -25)
        #expect(week(100).percentChange(comparedTo: week(100)) == 0)
        #expect(week(100).percentChange(comparedTo: week(0)) == nil)
        #expect(week(0).percentChange(comparedTo: week(100)) == -100)
        #expect(week(100).percentChange(comparedTo: week(75)) == 33)
    }
}

// MARK: - Other insights

@Suite("Stats – longest streak, best hour, averages")
struct InsightTests {
    @Test func longestStreakOfNothingIsZero() {
        #expect(makeStats([]).longestStreak == 0)
    }

    @Test func singleDayIsOne() {
        #expect(makeStats([makeSession()]).longestStreak == 1)
    }

    @Test func picksTheLongestRunNotTheMostRecent() {
        let early = (10...14).map { makeSession(start: TestDates.daysAgo($0)) }   // 5 in a row
        let recent = (0...2).map { makeSession(start: TestDates.daysAgo($0)) }    // 3 in a row
        #expect(makeStats(early + recent).longestStreak == 5)
    }

    @Test func gapsBreakARun() {
        let days = [0, 1, 3, 4, 6].map { makeSession(start: TestDates.daysAgo($0)) }
        #expect(makeStats(days).longestStreak == 2)
    }

    @Test func skippedSessionsDoNotExtendARun() {
        let all = [makeSession(start: TestDates.daysAgo(0)), makeSession(start: TestDates.daysAgo(1), completed: false)]
        #expect(makeStats(all).longestStreak == 1)
    }

    @Test func severalSessionsInADayCountOnce() {
        let all = (0..<4).map { makeSession(start: TestDates.date(2026, 12, 16, 8 + $0)) }
        #expect(makeStats(all).longestStreak == 1)
    }

    @Test func bestHourIsNilWithoutSessions() {
        #expect(makeStats([]).bestHour == nil)
    }

    @Test func bestHourIsTheHourWithTheMostFocus() {
        let all = [
            makeSession(start: TestDates.date(2026, 12, 14, 9), minutes: 25),
            makeSession(start: TestDates.date(2026, 12, 15, 9), minutes: 25),
            makeSession(start: TestDates.date(2026, 12, 16, 14), minutes: 25),
        ]
        #expect(makeStats(all).bestHour == 9)
    }

    @Test func bestHourWeighsByDurationNotCount() {
        let all = [
            makeSession(start: TestDates.date(2026, 12, 14, 9), minutes: 10),
            makeSession(start: TestDates.date(2026, 12, 15, 9), minutes: 10),
            makeSession(start: TestDates.date(2026, 12, 16, 14), minutes: 50),
        ]
        #expect(makeStats(all).bestHour == 14)
    }

    @Test func bestHourTieGoesToTheEarlierHour() {
        let all = [makeSession(start: TestDates.date(2026, 12, 16, 15)), makeSession(start: TestDates.date(2026, 12, 16, 8))]
        #expect(makeStats(all).bestHour == 8)
    }

    @Test func averagePerActiveDay() {
        #expect(makeStats([]).averageSessionsPerActiveDay == nil)
        let all = [
            makeSession(start: TestDates.daysAgo(0)), makeSession(start: TestDates.daysAgo(0)),
            makeSession(start: TestDates.daysAgo(1)),
            makeSession(start: TestDates.daysAgo(2), completed: false),
        ]
        #expect(makeStats(all).averageSessionsPerActiveDay == 1.5)
    }
}

@Suite("hourRangeLabel")
struct HourLabelTests {
    struct Case: Sendable { let hour: Int; let label: String }
    static let cases: [Case] = [
        Case(hour: 0, label: "12–1 AM"), Case(hour: 1, label: "1–2 AM"), Case(hour: 9, label: "9–10 AM"),
        Case(hour: 11, label: "11 AM–12 PM"), Case(hour: 12, label: "12–1 PM"), Case(hour: 13, label: "1–2 PM"),
        Case(hour: 23, label: "11 PM–12 AM"), Case(hour: 24, label: "12–1 AM"), Case(hour: -1, label: "11 PM–12 AM"),
    ]

    @Test(arguments: cases)
    func labels(_ c: Case) {
        #expect(hourRangeLabel(c.hour) == c.label)
    }
}

// MARK: - Adding and editing sessions

@Suite("SessionDraft")
struct SessionDraftTests {
    private let now = TestDates.now

    private func draft(minutes: Int = 25, endingAt end: Date? = nil, task: String = "t") -> SessionDraft {
        let finish = end ?? now.addingTimeInterval(-60)
        return SessionDraft(id: UUID(), isNew: true, task: task,
                            start: finish.addingTimeInterval(-TimeInterval(minutes * 60)),
                            minutes: minutes, completed: true)
    }

    @Test func newDraftDefaultsToTheSessionThatJustEnded() {
        let d = SessionDraft.new(now: now)
        #expect(d.isNew)
        #expect(d.minutes == 25)
        #expect(d.completed)
        #expect(d.task == "")
        #expect(d.start == now.addingTimeInterval(-25 * 60))
        #expect(d.isValid(now: now))
    }

    @Test func editingCopiesTheRecord() {
        let record = makeSession("Write", start: TestDates.daysAgo(1), minutes: 40, completed: false)
        let d = SessionDraft(editing: record)
        #expect(d.id == record.id)
        #expect(d.isNew == false)
        #expect(d.task == "Write")
        #expect(d.start == record.start)
        #expect(d.minutes == 40)
        #expect(d.completed == false)
    }

    @Test func editingRoundsSecondsToWholeMinutesWithAMinimumOfOne() {
        #expect(SessionDraft(editing: SessionRecord(task: "", start: TestDates.now, seconds: 89, completed: true)).minutes == 1)
        #expect(SessionDraft(editing: SessionRecord(task: "", start: TestDates.now, seconds: 10, completed: true)).minutes == 1)
        #expect(SessionDraft(editing: SessionRecord(task: "", start: TestDates.now, seconds: 25 * 60 + 29, completed: true)).minutes == 25)
    }

    @Test func aNormalPastSessionIsValid() {
        #expect(draft().problems(now: now).isEmpty)
    }

    @Test func durationBoundaries() {
        #expect(draft(minutes: 1).isValid(now: now))
        #expect(draft(minutes: 240).isValid(now: now))
        #expect(draft(minutes: 0).problems(now: now).contains(.durationTooShort))
        #expect(draft(minutes: -5).problems(now: now).contains(.durationTooShort))
        #expect(draft(minutes: 241).problems(now: now).contains(.durationTooLong))
    }

    @Test func aSessionEndingExactlyNowIsAllowed() {
        #expect(draft(endingAt: now).isValid(now: now))
    }

    @Test func aSessionEndingInTheFutureIsRejected() {
        let d = draft(endingAt: now.addingTimeInterval(1))
        #expect(d.problems(now: now) == [.endsInFuture])
        #expect(!d.isValid(now: now))
    }

    @Test func aSessionStartedInThePastButStillRunningIsRejected() {
        var d = draft()
        d.start = now.addingTimeInterval(-10 * 60)
        d.minutes = 25
        #expect(d.problems(now: now) == [.endsInFuture])
    }

    @Test func multipleProblemsAreAllReported() {
        let d = draft(minutes: 300, endingAt: now.addingTimeInterval(3600))
        #expect(Set(d.problems(now: now)) == [.durationTooLong, .endsInFuture])
    }

    @Test func everyProblemHasAMessage() {
        for problem in [SessionDraft.Problem.durationTooShort, .durationTooLong, .endsInFuture] {
            #expect(!problem.message.isEmpty)
        }
    }

    @Test func makeRecordTrimsAndConverts() {
        var d = draft(minutes: 30, task: "  Write report \n")
        d.completed = false
        let record = d.makeRecord()
        #expect(record.task == "Write report")
        #expect(record.seconds == 30.0 * 60)
        #expect(record.completed == false)
        #expect(record.id == d.id)
        #expect(record.start == d.start)
    }

    @Test func addingADraftFeedsHistoryAndStats() {
        let store = makeStore()
        store.add(makeSession("today", start: TestDates.now))
        var d = SessionDraft.new(now: TestDates.daysAgo(1))
        d.task = "forgot to track"
        store.add(d.makeRecord())

        #expect(store.sessions.map(\.task) == ["today", "forgot to track"])
        let stats = Stats(sessions: store.sessions, calendar: TestDates.calendar, now: TestDates.now)
        #expect(stats.streak == 2)
        #expect(stats.weekSummary().sessions == 2)
    }

    @Test func editingADraftUpdatesTheSameRecord() {
        let store = makeStore()
        let record = makeSession("draft me", start: TestDates.daysAgo(1), minutes: 25)
        store.add(record)

        var d = SessionDraft(editing: record)
        d.minutes = 45
        d.task = "renamed"
        #expect(d.isValid(now: TestDates.now))
        store.update(d.makeRecord())

        #expect(store.sessions.count == 1)
        #expect(store.sessions[0].seconds == 45.0 * 60)
        #expect(store.sessions[0].task == "renamed")
    }
}

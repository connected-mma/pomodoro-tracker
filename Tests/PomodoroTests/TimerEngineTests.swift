import Testing
import Foundation
@testable import Pomodoro

struct Notification: Equatable {
    let title: String
    let body: String
    let banner: Bool
}

struct PlayedSound: Equatable {
    let chime: Chime
    let volume: Double
}

/// Bundles an engine with its fake clock, store, settings and recorded side effects.
@MainActor
final class Harness {
    let clock = FakeClock()
    let settings: Settings
    let store: Store
    let engine: TimerEngine
    private(set) var notifications: [Notification] = []
    private(set) var sounds: [PlayedSound] = []
    private(set) var badges: [String?] = []

    /// Picks the first non-repeating suggestion, so tests can predict it.
    static let firstSuggestion: BreakSuggester = { phase, previous in
        BreakSuggestions.suggestion(for: phase, previous: previous, index: { _ in 0 })
    }

    init(suggest: @escaping BreakSuggester = Harness.firstSuggestion,
         quotes: QuoteSource? = nil,
         configure: (Settings) -> Void = { _ in }) {
        let (settings, _, _) = makeSettings()
        configure(settings)
        self.settings = settings
        self.store = makeStore()
        var notified: ((Notification) -> Void)?
        var badged: ((String?) -> Void)?
        var played: ((PlayedSound) -> Void)?
        let clock = self.clock
        self.engine = TimerEngine(
            settings: settings,
            store: store,
            now: { clock.now },
            calendar: TestDates.calendar,
            notify: { notified?(Notification(title: $0, body: $1, banner: $2)) },
            playSound: { played?(PlayedSound(chime: $0, volume: $1)) },
            suggestBreak: suggest,
            quoteSource: quotes,
            setDockBadge: { badged?($0) })
        notified = { [unowned self] in self.notifications.append($0) }
        badged = { [unowned self] in self.badges.append($0) }
        played = { [unowned self] in self.sounds.append($0) }
    }

    /// Advance the fake clock and let the engine observe it.
    func elapse(_ seconds: TimeInterval) {
        clock.advance(seconds)
        engine.tick()
    }

    /// Run a full focus session to completion.
    func completeWorkSession() {
        engine.start()
        elapse(TimeInterval(settings.workMinutes * 60))
    }

    /// Run a full break to completion (engine must be on a break and not auto-started).
    func completeBreak() {
        engine.start()
        elapse(engine.total)
    }
}

@MainActor
@Suite("TimerEngine – basics")
struct TimerEngineBasicTests {
    @Test func initialState() {
        let h = Harness()
        #expect(h.engine.phase == .work)
        #expect(h.engine.remaining == 25 * 60)
        #expect(h.engine.isRunning == false)
        #expect(h.engine.hasStarted == false)
        #expect(h.engine.progress == 0)
        #expect(h.engine.completedWork == 0)
        #expect(h.engine.positionInCycle == 0)
        #expect(h.engine.menuTitle == "🍅")
    }

    @Test func startBeginsRunning() {
        let h = Harness()
        h.engine.start()
        #expect(h.engine.isRunning)
        #expect(h.engine.hasStarted)
        #expect(h.engine.menuTitle == "🍅 25:00")
    }

    @Test func startingTwiceIsHarmless() {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.engine.start()
        h.elapse(60)
        #expect(h.engine.remaining == 23 * 60)
    }

    @Test func tickReducesRemainingAndProgress() {
        let h = Harness()
        h.engine.start()
        h.elapse(5 * 60)
        #expect(h.engine.remaining == 20 * 60)
        #expect(abs(h.engine.progress - 0.2) < 0.0001)
        #expect(h.engine.menuTitle == "🍅 20:00")
    }

    @Test func pauseFreezesTheCountdown() {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.engine.pause()
        h.clock.advance(10 * 60)
        h.engine.tick()
        #expect(h.engine.isRunning == false)
        #expect(h.engine.hasStarted)
        #expect(h.engine.remaining == 24 * 60)
    }

    @Test func resumeContinuesFromWhereItPaused() {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.engine.pause()
        h.clock.advance(10 * 60)
        h.engine.start()
        h.elapse(60)
        #expect(h.engine.remaining == 23 * 60)
        #expect(h.engine.isRunning)
    }

    @Test func toggleSwitchesBetweenRunAndPause() {
        let h = Harness()
        h.engine.toggle()
        #expect(h.engine.isRunning)
        h.engine.toggle()
        #expect(h.engine.isRunning == false)
    }

    @Test func pauseWhenNotRunningDoesNothing() {
        let h = Harness()
        h.engine.pause()
        #expect(h.engine.hasStarted == false)
        #expect(h.engine.remaining == 25 * 60)
    }

    @Test func formatRoundsUpAndClampsAtZero() {
        let h = Harness()
        #expect(h.engine.format(1500) == "25:00")
        #expect(h.engine.format(1499.2) == "25:00")
        #expect(h.engine.format(61) == "01:01")
        #expect(h.engine.format(59.01) == "01:00")
        #expect(h.engine.format(0) == "00:00")
        #expect(h.engine.format(-3) == "00:00")
    }

    @Test func durationsComeFromSettings() {
        let h = Harness { $0.workMinutes = 50; $0.shortBreakMinutes = 10; $0.longBreakMinutes = 20 }
        #expect(h.engine.duration(for: .work) == 50 * 60)
        #expect(h.engine.duration(for: .shortBreak) == 10 * 60)
        #expect(h.engine.duration(for: .longBreak) == 20 * 60)
        #expect(h.engine.remaining == 50 * 60)
    }
}

@MainActor
@Suite("TimerEngine – finishing a session")
struct TimerEngineFinishTests {
    @Test func completingWorkRecordsASessionWithTrimmedTask() {
        let h = Harness()
        h.engine.task = "  Write report  "
        let startedAt = h.clock.now
        h.completeWorkSession()

        #expect(h.store.sessions.count == 1)
        let record = h.store.sessions[0]
        #expect(record.task == "Write report")
        #expect(record.completed)
        #expect(record.seconds == 25 * 60)
        #expect(record.start == startedAt)
    }

    @Test func completingWorkMovesToShortBreakAndStops() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.remaining == 5 * 60)
        #expect(h.engine.isRunning == false)
        #expect(h.engine.hasStarted == false)
        #expect(h.engine.completedWork == 1)
        #expect(h.engine.positionInCycle == 1)
        #expect(h.engine.menuTitle == "🍅")
    }

    @Test func completingWorkSendsANotification() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.notifications == [
            Notification(title: "Focus session complete",
                         body: "1 down, 3 to go. Time for a short break. \(BreakSuggestions.short[0])",
                         banner: true)
        ])
    }

    @Test func bannerSettingIsHonoured() {
        let h = Harness { $0.notificationsEnabled = false }
        h.completeWorkSession()
        #expect(h.notifications.first?.banner == false)
    }

    @Test func soundSettingIsHonoured() {
        let h = Harness { $0.soundEnabled = false }
        h.completeWorkSession()
        #expect(h.sounds.isEmpty)
        #expect(h.notifications.count == 1)
    }

    @Test func completingABreakReturnsToWorkWithoutRecording() {
        let h = Harness()
        h.completeWorkSession()
        h.completeBreak()
        #expect(h.engine.phase == .work)
        #expect(h.engine.remaining == 25 * 60)
        #expect(h.store.sessions.count == 1)
        #expect(h.notifications.last == Notification(title: "Break is over",
                                                     body: "Ready for the next focus session?",
                                                     banner: true))
    }

    @Test func longBreakComesAfterConfiguredNumberOfSessions() {
        let h = Harness()
        for i in 1...4 {
            h.completeWorkSession()
            if i < 4 {
                #expect(h.engine.phase == .shortBreak)
                h.completeBreak()
            }
        }
        #expect(h.engine.phase == .longBreak)
        #expect(h.engine.remaining == 15 * 60)
        #expect(h.engine.completedWork == 4)
        #expect(h.engine.positionInCycle == 0)
        #expect(h.notifications.last?.body.contains("Time for a long break.") == true)
    }

    @Test func longBreakFrequencyIsConfigurable() {
        let h = Harness { $0.sessionsUntilLongBreak = 2 }
        h.completeWorkSession()
        #expect(h.engine.phase == .shortBreak)
        h.completeBreak()
        h.completeWorkSession()
        #expect(h.engine.phase == .longBreak)
    }

    @Test func cycleRestartsAfterLongBreak() {
        let h = Harness { $0.sessionsUntilLongBreak = 2 }
        h.completeWorkSession(); h.completeBreak()
        h.completeWorkSession(); h.completeBreak() // long break
        #expect(h.engine.phase == .work)
        h.completeWorkSession()
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.positionInCycle == 1)
    }

    @Test func autoStartBeginsNextPhaseImmediately() {
        let h = Harness { $0.autoStartNext = true }
        h.completeWorkSession()
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.isRunning)
        h.elapse(60)
        #expect(h.engine.remaining == 4 * 60)
    }

    @Test func overshootingTheEndStillFinishesOnce() {
        let h = Harness()
        h.engine.start()
        h.elapse(60 * 60)
        #expect(h.store.sessions.count == 1)
        #expect(h.notifications.count == 1)
        #expect(h.engine.phase == .shortBreak)
    }

    @Test func recordedSessionUsesFullConfiguredDuration() {
        let h = Harness { $0.workMinutes = 40 }
        h.completeWorkSession()
        #expect(h.store.sessions.first?.seconds == 40.0 * 60)
    }
}

@MainActor
@Suite("TimerEngine – reset and skip")
struct TimerEngineResetSkipTests {
    @Test func resetRestoresFullTimeAndStops() {
        let h = Harness()
        h.engine.start()
        h.elapse(5 * 60)
        h.engine.reset()
        #expect(h.engine.isRunning == false)
        #expect(h.engine.hasStarted == false)
        #expect(h.engine.remaining == 25 * 60)
        #expect(h.engine.phase == .work)
    }

    @Test func resetAfterPartialWorkRecordsNothing() {
        let h = Harness()
        h.engine.task = "Draft"
        h.engine.start()
        h.elapse(5 * 60)
        h.engine.reset()
        #expect(h.store.sessions.isEmpty)
    }

    @Test func resetWhilePausedRecordsNothing() {
        let h = Harness()
        h.engine.start()
        h.elapse(3 * 60)
        h.engine.pause()
        h.clock.advance(30 * 60)
        h.engine.reset()
        #expect(h.store.sessions.isEmpty)
    }

    @Test func resetDoesNotAffectStats() {
        let h = Harness()
        h.engine.start()
        h.elapse(10 * 60)
        h.engine.reset()
        let stats = Stats(sessions: h.store.sessions, calendar: TestDates.calendar, now: TestDates.now)
        #expect(stats.todaySeconds == 0)
        #expect(stats.todayCount == 0)
        #expect(stats.streak == 0)
    }

    @Test func resetDoesNotNotify() {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.engine.reset()
        #expect(h.notifications.isEmpty)
    }

    @Test func resettingThenRestartingTimesTheNewSessionFromScratch() {
        let h = Harness()
        h.engine.start()
        h.elapse(10 * 60)
        h.engine.reset()
        h.engine.start()
        h.elapse(25 * 60)
        #expect(h.store.sessions.count == 1)
        #expect(h.store.sessions[0].seconds == 25 * 60)
        #expect(h.store.sessions[0].completed)
    }

    @Test func resetKeepsPreviouslyRecordedSessions() {
        let h = Harness()
        h.completeWorkSession(); h.completeBreak()
        h.engine.start()
        h.elapse(5 * 60)
        h.engine.reset()
        #expect(h.store.sessions.count == 1)
        #expect(h.store.sessions[0].completed)
    }

    @Test func resetBeforeStartingRecordsNothing() {
        let h = Harness()
        h.engine.reset()
        #expect(h.store.sessions.isEmpty)
    }

    @Test func resetWithLessThanOneSecondElapsedRecordsNothing() {
        let h = Harness()
        h.engine.start()
        h.elapse(0.5)
        h.engine.reset()
        #expect(h.store.sessions.isEmpty)
    }

    @Test func resetDuringABreakRecordsNothingAndStaysOnBreak() {
        let h = Harness()
        h.completeWorkSession()
        h.engine.start()
        h.elapse(60)
        h.engine.reset()
        #expect(h.store.sessions.count == 1)
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.remaining == 5 * 60)
    }

    @Test func skippingWorkRecordsPartialSessionAndStartsBreak() {
        let h = Harness()
        h.engine.start()
        h.elapse(10 * 60)
        h.engine.skip()
        #expect(h.store.sessions.count == 1)
        #expect(h.store.sessions[0].completed == false)
        #expect(h.store.sessions[0].seconds == 10 * 60)
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.isRunning == false)
    }

    @Test func skippingWorkBeforeStartingRecordsNothing() {
        let h = Harness()
        h.engine.skip()
        #expect(h.store.sessions.isEmpty)
        #expect(h.engine.phase == .shortBreak)
    }

    @Test func skippingABreakGoesBackToWork() {
        let h = Harness()
        h.completeWorkSession()
        h.engine.skip()
        #expect(h.engine.phase == .work)
        #expect(h.engine.completedWork == 1)
        #expect(h.store.sessions.count == 1)
    }

    @Test func skipDoesNotNotify() {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.engine.skip()
        #expect(h.notifications.isEmpty)
    }

    @Test func skippedWorkDoesNotAdvanceTheLongBreakCycle() {
        let h = Harness { $0.sessionsUntilLongBreak = 2 }
        h.engine.skip()           // work -> short break (not counted)
        h.engine.skip()           // break -> work
        h.engine.skip()           // work -> short break (not counted)
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.completedWork == 0)
        #expect(h.engine.positionInCycle == 0)
    }

    @Test func skippedWorkNeverTriggersALongBreakEvenAtACycleBoundary() {
        let h = Harness { $0.sessionsUntilLongBreak = 2 }
        h.completeWorkSession(); h.completeBreak()
        h.completeWorkSession()                 // 2 completed -> long break
        #expect(h.engine.phase == .longBreak)
        h.engine.skip()                         // back to work
        h.engine.skip()                         // skip work: completedWork % 2 == 0 but must stay short
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.completedWork == 2)
    }

    @Test func completedSessionsStillCountAfterASkippedOne() {
        let h = Harness { $0.sessionsUntilLongBreak = 2 }
        h.engine.skip()                         // skipped work
        h.engine.skip()                         // skip break
        h.completeWorkSession()                 // 1 completed
        #expect(h.engine.phase == .shortBreak)
        h.completeBreak()
        h.completeWorkSession()                 // 2 completed
        #expect(h.engine.phase == .longBreak)
    }

    @Test func resetKeepsTheCycleUntouched() {
        let h = Harness()
        h.completeWorkSession()
        h.completeBreak()
        h.engine.start()
        h.elapse(60)
        h.engine.reset()
        #expect(h.engine.completedWork == 1)
        #expect(h.engine.phase == .work)
    }
}

@MainActor
@Suite("TimerEngine – settings and side effects")
struct TimerEngineSideEffectTests {
    @Test func changingDurationBeforeStartUpdatesRemaining() async {
        let h = Harness()
        h.settings.workMinutes = 30
        await settle()
        #expect(h.engine.remaining == 30 * 60)
    }

    @Test func changingDurationAfterStartDoesNotDisturbTheRunningSession() async {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.settings.workMinutes = 50
        await settle()
        #expect(h.engine.remaining == 24 * 60)
    }

    @Test func dockBadgeShowsCountdownWhileStartedAndClearsOnReset() {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        #expect(h.badges.last == "24:00")
        h.engine.reset()
        #expect(h.badges.last == .some(nil))
    }

    @Test func dockBadgeClearsWhenAPhaseEnds() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.badges.last == .some(nil))
    }

    @Test func dockBadgeOnlyUpdatesWhenTheTextChanges() {
        let h = Harness()
        h.engine.start()
        h.elapse(0.1)
        h.elapse(0.1)
        h.elapse(0.1)
        let afterStart = h.badges.count
        h.elapse(0.1)
        #expect(h.badges.count == afterStart)
    }

    @Test func menuTitleUsesBreakEmojiDuringBreaks() {
        let h = Harness()
        h.completeWorkSession()
        h.engine.start()
        h.elapse(30)
        #expect(h.engine.menuTitle == "☕️ 04:30")
    }

    @Test func phaseLabels() {
        #expect(Phase.work.label == "Focus")
        #expect(Phase.shortBreak.label == "Short break")
        #expect(Phase.longBreak.label == "Long break")
    }

    private func settle() async {
        try? await Task.sleep(for: .milliseconds(50))
    }
}

@MainActor
@Suite("TimerEngine – last task prefill")
struct TimerEngineTaskPrefillTests {
    @Test func startsEmptyWithNoHistory() {
        #expect(Harness().engine.task == "")
    }

    @Test func prefillsWithTheMostRecentLabel() {
        let url = makeTempStoreURL()
        let store = makeStore(url: url)
        store.add(makeSession("Older", start: TestDates.daysAgo(2)))
        store.add(makeSession("Latest", start: TestDates.now))
        let (settings, _, _) = makeSettings()
        let engine = TimerEngine(settings: settings, store: Store(url: url), now: { TestDates.now },
                                 notify: { _, _, _ in }, setDockBadge: { _ in })
        #expect(engine.task == "Latest")
    }

    @Test func skipsEmptyLabelsWhenPrefilling() {
        let url = makeTempStoreURL()
        let store = makeStore(url: url)
        store.add(makeSession("Real task", start: TestDates.daysAgo(1)))
        store.add(makeSession("", start: TestDates.now))
        let (settings, _, _) = makeSettings()
        let engine = TimerEngine(settings: settings, store: Store(url: url), now: { TestDates.now },
                                 notify: { _, _, _ in }, setDockBadge: { _ in })
        #expect(engine.task == "Real task")
    }

    @Test func labelIsKeptAcrossSessions() {
        let h = Harness()
        h.engine.task = "Write"
        h.completeWorkSession(); h.completeBreak()
        h.completeWorkSession()
        #expect(h.engine.task == "Write")
        #expect(h.store.sessions.map(\.task) == ["Write", "Write"])
    }
}

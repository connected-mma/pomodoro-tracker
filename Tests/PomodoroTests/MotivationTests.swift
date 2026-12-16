import Testing
import Foundation
@testable import Pomodoro

@Suite("DailyGoal")
struct DailyGoalTests {
    @Test func progressTowardTheTarget() {
        let goal = DailyGoal(completed: 1, target: 4)
        #expect(goal.isEnabled)
        #expect(goal.fraction == 0.25)
        #expect(goal.remaining == 3)
        #expect(goal.isReached == false)
        #expect(goal.label == "1/4")
    }

    @Test func reachedExactlyAtTheTarget() {
        let goal = DailyGoal(completed: 4, target: 4)
        #expect(goal.isReached)
        #expect(goal.fraction == 1)
        #expect(goal.remaining == 0)
    }

    @Test func fractionIsClampedWhenExceeded() {
        let goal = DailyGoal(completed: 7, target: 4)
        #expect(goal.fraction == 1)
        #expect(goal.remaining == 0)
        #expect(goal.isReached)
    }

    @Test func zeroSessionsIsEmpty() {
        let goal = DailyGoal(completed: 0, target: 4)
        #expect(goal.fraction == 0)
        #expect(goal.isReached == false)
    }

    @Test func aTargetOfZeroDisablesTheGoal() {
        let goal = DailyGoal(completed: 3, target: 0)
        #expect(goal.isEnabled == false)
        #expect(goal.isReached == false)
        #expect(goal.fraction == 0)
        #expect(goal.label == "3")
    }
}

@Suite("CompletionMessage")
struct CompletionMessageTests {
    @Test func countsDownTowardTheGoal() {
        #expect(CompletionMessage.make(completedToday: 1, target: 4) ==
                CompletionMessage(text: "1 down, 3 to go.", reachedGoalNow: false))
        #expect(CompletionMessage.make(completedToday: 3, target: 4) ==
                CompletionMessage(text: "3 down, 1 to go.", reachedGoalNow: false))
    }

    @Test func celebratesExactlyWhenTheGoalIsReached() {
        let message = CompletionMessage.make(completedToday: 4, target: 4)
        #expect(message.text == "Daily goal reached! 🎉")
        #expect(message.reachedGoalNow)
    }

    @Test func goalOfOneIsReachedByTheFirstSession() {
        #expect(CompletionMessage.make(completedToday: 1, target: 1).reachedGoalNow)
    }

    @Test func extraSessionsAreBonusesWithoutAnotherCelebration() {
        let message = CompletionMessage.make(completedToday: 5, target: 4)
        #expect(message.text == "Bonus session! 5 today.")
        #expect(message.reachedGoalNow == false)
    }

    @Test func withTheGoalOffItJustCounts() {
        #expect(CompletionMessage.make(completedToday: 1, target: 0).text == "1 session today.")
        #expect(CompletionMessage.make(completedToday: 3, target: 0).text == "3 sessions today.")
        #expect(CompletionMessage.make(completedToday: 3, target: 0).reachedGoalNow == false)
    }
}

@Suite("StreakSummary")
struct StreakSummaryTests {
    @Test func noStreakInvitesYouToStart() {
        #expect(StreakSummary.text(streak: 0, completedToday: 0) == "Start a streak today")
    }

    @Test func activeStreakWithTodayDone() {
        #expect(StreakSummary.text(streak: 3, completedToday: 2) == "🔥 3-day streak")
    }

    @Test func streakAtRiskNudgesYouToKeepGoing() {
        #expect(StreakSummary.text(streak: 5, completedToday: 0) == "🔥 5-day streak · keep it going today")
    }

    @Test func firstDayStreak() {
        #expect(StreakSummary.text(streak: 1, completedToday: 1) == "🔥 1-day streak")
    }
}

@Suite("Stats.daysGoalReached")
struct DaysGoalReachedTests {
    private func sessions(onDaysAgo day: Int, count: Int, completed: Bool = true) -> [SessionRecord] {
        (0..<count).map { _ in makeSession(start: TestDates.daysAgo(day), completed: completed) }
    }

    @Test func noSessionsMeansNoDays() {
        #expect(makeStats([]).daysGoalReached(target: 4) == 0)
    }

    @Test func countsDaysThatMeetTheTarget() {
        let all = sessions(onDaysAgo: 0, count: 4) + sessions(onDaysAgo: 1, count: 5) + sessions(onDaysAgo: 2, count: 3)
        #expect(makeStats(all).daysGoalReached(target: 4) == 2)
    }

    @Test func onlyLooksAtTheLastSevenDays() {
        let all = sessions(onDaysAgo: 6, count: 4) + sessions(onDaysAgo: 7, count: 4)
        #expect(makeStats(all).daysGoalReached(target: 4) == 1)
    }

    @Test func skippedSessionsDoNotCount() {
        let all = sessions(onDaysAgo: 0, count: 3) + sessions(onDaysAgo: 0, count: 5, completed: false)
        #expect(makeStats(all).daysGoalReached(target: 4) == 0)
    }

    @Test func aTargetOfZeroIsAlwaysZero() {
        #expect(makeStats(sessions(onDaysAgo: 0, count: 9)).daysGoalReached(target: 0) == 0)
    }

    @Test func aTargetOfOneCountsEveryActiveDay() {
        let all = (0..<7).flatMap { sessions(onDaysAgo: $0, count: 1) }
        #expect(makeStats(all).daysGoalReached(target: 1) == 7)
    }
}

@MainActor
@Suite("TimerEngine – daily goal and completion messages")
struct EngineGoalTests {
    @Test func completedTodayCountsOnlyFinishedSessions() {
        let h = Harness()
        h.completeWorkSession(); h.completeBreak()
        h.engine.start(); h.elapse(5 * 60); h.engine.skip()
        #expect(h.engine.completedToday == 1)
    }

    @Test func noCompletionMessageBeforeAnythingIsFinished() {
        #expect(Harness().engine.lastCompletion == nil)
    }

    @Test func messageCountsDownAcrossTheDay() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.engine.lastCompletion?.text == "1 down, 3 to go.")
        h.completeBreak(); h.completeWorkSession()
        #expect(h.engine.lastCompletion?.text == "2 down, 2 to go.")
    }

    @Test func messageStaysVisibleDuringTheBreak() {
        let h = Harness()
        h.completeWorkSession()
        h.engine.start()
        h.elapse(60)
        #expect(h.engine.lastCompletion?.text == "1 down, 3 to go.")
    }

    @Test func messageClearsWhenTheNextFocusSessionStarts() {
        let h = Harness()
        h.completeWorkSession(); h.completeBreak()
        #expect(h.engine.lastCompletion != nil)
        h.engine.start()
        #expect(h.engine.lastCompletion == nil)
    }

    @Test func finishingABreakDoesNotCreateAMessage() {
        let h = Harness()
        h.completeWorkSession()
        h.engine.skip() // break -> work, clears the message
        #expect(h.engine.lastCompletion == nil)
    }

    @Test func skipAndResetDoNotProduceOrKeepAMessage() {
        let h = Harness()
        h.engine.start(); h.elapse(60); h.engine.skip()   // skip work -> break
        #expect(h.engine.lastCompletion == nil)
        h.engine.skip()                                   // skip break -> work
        h.completeWorkSession()
        #expect(h.engine.lastCompletion != nil)
        h.engine.reset()
        #expect(h.engine.lastCompletion == nil)
    }

    @Test func reachingTheGoalCelebratesOnceWithADifferentNotification() {
        let h = Harness()
        for i in 1...5 {
            h.completeWorkSession()
            if i < 5 { h.completeBreak() }
        }
        let focus = h.notifications.filter { $0.title != "Break is over" }
        #expect(focus.count == 5)
        #expect(h.sounds.filter { $0.chime == .hero }.count == 1)
        #expect(h.sounds.filter { $0.chime == .glass }.count == h.sounds.count - 1)
        #expect(focus[3].title == "Daily goal reached 🎉")
        #expect(focus[3].body.hasPrefix("Daily goal reached! 🎉"))
        #expect(focus[4].body.hasPrefix("Bonus session! 5 today."))
    }

    @Test func ordinaryNotificationsAreNotCelebrations() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.sounds.map(\.chime) == [.glass])
        h.completeBreak()
        #expect(h.sounds.map(\.chime) == [.glass, .glass])
    }

    @Test func goalOfOneIsCelebratedImmediately() {
        let h = Harness { $0.dailyGoal = 1 }
        h.completeWorkSession()
        #expect(h.engine.lastCompletion?.reachedGoalNow == true)
        #expect(h.sounds.first?.chime == .hero)
    }

    @Test func goalOffNeverCelebrates() {
        let h = Harness { $0.dailyGoal = 0 }
        h.completeWorkSession()
        #expect(h.engine.lastCompletion?.text == "1 session today.")
        #expect(h.sounds.first?.chime == .glass)
        #expect(h.notifications.first?.title == "Focus session complete")
    }

    @Test func notificationBodyIncludesTheBreakHint() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.notifications.first?.body == "1 down, 3 to go. Time for a short break. \(BreakSuggestions.short[0])")
    }

    @Test func sessionsFromEarlierDaysDoNotCountTowardToday() {
        let h = Harness()
        h.store.add(makeSession(start: TestDates.daysAgo(1)))
        h.store.add(makeSession(start: TestDates.daysAgo(2)))
        h.completeWorkSession()
        #expect(h.engine.lastCompletion?.text == "1 down, 3 to go.")
    }
}

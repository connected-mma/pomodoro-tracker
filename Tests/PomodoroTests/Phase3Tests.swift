import AppKit
import Testing
import Foundation
@testable import Pomodoro

// MARK: - Chimes

@Suite("Chime")
struct ChimeTests {
    @Test func defaultIsGlass() {
        #expect(Chime.default == .glass)
    }

    @Test func rawValuesAreTheSystemSoundNames() {
        #expect(Chime.glass.rawValue == "Glass")
        #expect(Chime.hero.rawValue == "Hero")
        #expect(Chime.allCases.allSatisfy { $0.displayName == $0.rawValue })
    }

    @Test func allChimesAreUnique() {
        #expect(Set(Chime.allCases.map(\.rawValue)).count == Chime.allCases.count)
        #expect(Chime.allCases.count >= 10)
    }

    @Test func celebrationIsHeroUnlessThatIsAlreadyTheChime() {
        #expect(Chime.celebration(avoiding: .glass) == .hero)
        #expect(Chime.celebration(avoiding: .ping) == .hero)
        #expect(Chime.celebration(avoiding: .hero) == .glass)
    }

    @Test func celebrationAlwaysDiffersFromTheRegularChime() {
        for chime in Chime.allCases {
            #expect(Chime.celebration(avoiding: chime) != chime)
        }
    }

    @Test func everyChimeExistsOnThisMac() {
        for chime in Chime.allCases {
            #expect(NSSound(named: chime.rawValue) != nil, "Missing system sound: \(chime.rawValue)")
        }
    }
}

@Suite("Sound settings")
struct SoundSettingsTests {
    @Test func defaults() {
        let (s, _, _) = makeSettings()
        #expect(s.chime == .glass)
        #expect(s.chimeVolume == 0.8)
        #expect(s.showBreakSuggestions == true)
    }

    @Test func chimeVolumeAndSuggestionsPersist() {
        let (s, defaults, _) = makeSettings()
        s.chime = .submarine
        s.chimeVolume = 0.35
        s.showBreakSuggestions = false
        let reloaded = Settings(defaults: defaults)
        #expect(reloaded.chime == .submarine)
        #expect(reloaded.chimeVolume == 0.35)
        #expect(reloaded.showBreakSuggestions == false)
    }

    @Test func unknownStoredChimeFallsBackToTheDefault() {
        let defaults = UserDefaults(suiteName: "pomodoro.tests.\(UUID().uuidString)")!
        defaults.set("NotARealSound", forKey: "chime")
        #expect(Settings(defaults: defaults).chime == .glass)
    }

    @Test func storedVolumeIsClamped() {
        let defaults = UserDefaults(suiteName: "pomodoro.tests.\(UUID().uuidString)")!
        defaults.set(5.0, forKey: "chimeVolume")
        #expect(Settings(defaults: defaults).chimeVolume == 1)
        defaults.set(0.0, forKey: "chimeVolume")
        #expect(Settings(defaults: defaults).chimeVolume == 0.1)
    }
}

@MainActor
@Suite("Engine – chimes")
struct EngineChimeTests {
    @Test func playsTheChosenChimeAtTheChosenVolume() {
        let h = Harness { $0.chime = .submarine; $0.chimeVolume = 0.5 }
        h.completeWorkSession()
        #expect(h.sounds == [PlayedSound(chime: .submarine, volume: 0.5)])
    }

    @Test func playsTheSameChimeWhenABreakEnds() {
        let h = Harness { $0.chime = .ping }
        h.completeWorkSession(); h.completeBreak()
        #expect(h.sounds.map(\.chime) == [.ping, .ping])
    }

    @Test func celebrationUsesADifferentChime() {
        let h = Harness { $0.dailyGoal = 1; $0.chime = .ping }
        h.completeWorkSession()
        #expect(h.sounds.map(\.chime) == [.hero])
    }

    @Test func celebrationAvoidsHeroWhenThatIsTheChosenChime() {
        let h = Harness { $0.dailyGoal = 1; $0.chime = .hero }
        h.completeWorkSession()
        #expect(h.sounds.map(\.chime) == [.glass])
    }

    @Test func noSoundWhenDisabledButBannerStillShows() {
        let h = Harness { $0.soundEnabled = false }
        h.completeWorkSession()
        #expect(h.sounds.isEmpty)
        #expect(h.notifications.first?.banner == true)
    }

    @Test func skippingAndResettingAreSilent() {
        let h = Harness()
        h.engine.start(); h.elapse(60); h.engine.skip()
        h.engine.start(); h.elapse(60); h.engine.reset()
        #expect(h.sounds.isEmpty)
    }
}

// MARK: - Break suggestions

@Suite("BreakSuggestions")
struct BreakSuggestionTests {
    @Test func poolsAreNonEmptyAndUnique() {
        #expect(BreakSuggestions.short.count >= 5)
        #expect(BreakSuggestions.long.count >= 4)
        #expect(Set(BreakSuggestions.short).count == BreakSuggestions.short.count)
        #expect(Set(BreakSuggestions.long).count == BreakSuggestions.long.count)
    }

    @Test func longBreaksUseTheLongPoolAndShortBreaksTheShortPool() {
        #expect(BreakSuggestions.pool(for: .longBreak) == BreakSuggestions.long)
        #expect(BreakSuggestions.pool(for: .shortBreak) == BreakSuggestions.short)
    }

    @Test func suggestionComesFromTheMatchingPool() {
        for i in 0..<20 {
            #expect(BreakSuggestions.short.contains(BreakSuggestions.suggestion(for: .shortBreak, previous: nil, index: { _ in i })))
            #expect(BreakSuggestions.long.contains(BreakSuggestions.suggestion(for: .longBreak, previous: nil, index: { _ in i })))
        }
    }

    @Test func indexSelectsDeterministically() {
        #expect(BreakSuggestions.suggestion(for: .shortBreak, previous: nil, index: { _ in 0 }) == BreakSuggestions.short[0])
        #expect(BreakSuggestions.suggestion(for: .shortBreak, previous: nil, index: { _ in 2 }) == BreakSuggestions.short[2])
    }

    @Test func neverRepeatsThePreviousSuggestion() {
        for previous in BreakSuggestions.short {
            for i in 0..<BreakSuggestions.short.count {
                let next = BreakSuggestions.suggestion(for: .shortBreak, previous: previous, index: { _ in i })
                #expect(next != previous)
            }
        }
    }

    @Test func aPreviousFromTheOtherPoolDoesNotShrinkTheChoices() {
        let next = BreakSuggestions.suggestion(for: .shortBreak, previous: BreakSuggestions.long[0], index: { _ in 0 })
        #expect(next == BreakSuggestions.short[0])
    }

    @Test func outOfRangeOrNegativeIndexesAreSafe() {
        _ = BreakSuggestions.suggestion(for: .shortBreak, previous: nil, index: { _ in 1_000_000 })
        _ = BreakSuggestions.suggestion(for: .longBreak, previous: nil, index: { _ in -7 })
    }

    @Test func randomSelectionStaysInTheCorrectPool() {
        for _ in 0..<50 {
            #expect(BreakSuggestions.short.contains(BreakSuggestions.suggestion(for: .shortBreak, previous: nil)))
        }
    }
}

@MainActor
@Suite("Engine – break suggestions")
struct EngineBreakSuggestionTests {
    @Test func noSuggestionWhileFocusing() {
        #expect(Harness().engine.breakSuggestion == nil)
    }

    @Test func shortBreakGetsAShortSuggestion() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.engine.breakSuggestion == BreakSuggestions.short[0])
    }

    @Test func longBreakGetsALongSuggestion() {
        let h = Harness { $0.sessionsUntilLongBreak = 2 }
        h.completeWorkSession(); h.completeBreak()
        h.completeWorkSession()
        #expect(h.engine.phase == .longBreak)
        #expect(h.engine.breakSuggestion == BreakSuggestions.long[0])
    }

    @Test func suggestionClearsWhenFocusResumes() {
        let h = Harness()
        h.completeWorkSession(); h.completeBreak()
        #expect(h.engine.phase == .work)
        #expect(h.engine.breakSuggestion == nil)
    }

    @Test func consecutiveBreaksDoNotRepeatTheSuggestion() {
        let h = Harness()
        h.completeWorkSession()
        let first = h.engine.breakSuggestion
        h.completeBreak(); h.completeWorkSession()
        let second = h.engine.breakSuggestion
        #expect(first != nil && second != nil)
        #expect(first != second)
    }

    @Test func skippingWorkAlsoStartsABreakWithASuggestion() {
        let h = Harness()
        h.engine.start(); h.elapse(60); h.engine.skip()
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.breakSuggestion == BreakSuggestions.short[0])
    }

    @Test func skippingTheBreakClearsIt() {
        let h = Harness()
        h.completeWorkSession()
        h.engine.skip()
        #expect(h.engine.breakSuggestion == nil)
    }

    @Test func suggestionsCanBeTurnedOff() {
        let h = Harness { $0.showBreakSuggestions = false }
        h.completeWorkSession()
        #expect(h.engine.breakSuggestion == nil)
        #expect(h.notifications.first?.body == "1 down, 3 to go. Time for a short break.")
    }

    @Test func notificationIncludesTheSuggestion() {
        let h = Harness()
        h.completeWorkSession()
        #expect(h.notifications.first?.body.hasSuffix(BreakSuggestions.short[0]) == true)
    }

    @Test func breakOverNotificationHasNoSuggestion() {
        let h = Harness()
        h.completeWorkSession(); h.completeBreak()
        #expect(h.notifications.last?.body == "Ready for the next focus session?")
    }

    @Test func usesTheInjectedSuggesterWithThePreviousValue() {
        var calls: [(Phase, String?)] = []
        let h = Harness(suggest: { phase, previous in
            calls.append((phase, previous))
            return "tip \(calls.count)"
        })
        h.completeWorkSession(); h.completeBreak()
        h.completeWorkSession()
        #expect(h.engine.breakSuggestion == "tip 2")
        #expect(calls.count == 2)
        #expect(calls[0].1 == nil)
        #expect(calls[1].1 == "tip 1")
    }
}

// MARK: - Extend (+5 min)

@MainActor
@Suite("Engine – extend")
struct EngineExtendTests {
    @Test func cannotExtendBeforeStarting() {
        let h = Harness()
        #expect(h.engine.canExtend == false)
        h.engine.extend()
        #expect(h.engine.remaining == 25 * 60)
        #expect(h.engine.total == 25 * 60)
    }

    @Test func extendingARunningSessionAddsFiveMinutes() {
        let h = Harness()
        h.engine.start()
        h.elapse(10 * 60)
        h.engine.extend()
        #expect(h.engine.remaining == 20 * 60)
        #expect(h.engine.total == 30 * 60)
        #expect(h.engine.isRunning)
    }

    @Test func theCountdownKeepsRunningFromTheExtendedEnd() {
        let h = Harness()
        h.engine.start()
        h.elapse(10 * 60)
        h.engine.extend()
        h.elapse(5 * 60)
        #expect(h.engine.remaining == 15 * 60)
    }

    @Test func extendingWhilePausedAddsTimeAndStaysPaused() {
        let h = Harness()
        h.engine.start()
        h.elapse(10 * 60)
        h.engine.pause()
        h.engine.extend()
        #expect(h.engine.isRunning == false)
        #expect(h.engine.remaining == 20 * 60)
        h.clock.advance(60 * 60)
        h.engine.start()
        h.elapse(60)
        #expect(h.engine.remaining == 19 * 60)
    }

    @Test func extendingMultipleTimesStacks() {
        let h = Harness()
        h.engine.start()
        h.engine.extend(); h.engine.extend(); h.engine.extend()
        #expect(h.engine.total == 40 * 60)
        #expect(h.engine.remaining == 40 * 60)
        #expect(h.engine.extraTime == 15 * 60)
    }

    @Test func sessionDoesNotFinishAtTheOriginalEndAfterExtending() {
        let h = Harness()
        h.engine.start()
        h.elapse(24 * 60)
        h.engine.extend()
        h.elapse(2 * 60)
        #expect(h.engine.phase == .work)
        #expect(h.store.sessions.isEmpty)
        #expect(h.engine.remaining == 4 * 60)
    }

    @Test func finishingAnExtendedSessionRecordsTheFullExtendedLength() {
        let h = Harness()
        h.engine.start()
        h.elapse(20 * 60)
        h.engine.extend()
        h.elapse(10 * 60)
        #expect(h.store.sessions.count == 1)
        #expect(h.store.sessions[0].seconds == 30 * 60)
        #expect(h.store.sessions[0].completed)
        #expect(h.engine.phase == .shortBreak)
    }

    @Test func progressStaysBetweenZeroAndOneAfterExtending() {
        let h = Harness()
        h.engine.start()
        h.elapse(25 * 60 - 1)
        h.engine.extend()
        #expect(h.engine.progress >= 0 && h.engine.progress <= 1)
        #expect(h.engine.progress < 1)
    }

    @Test func resetDropsTheExtension() {
        let h = Harness()
        h.engine.start()
        h.engine.extend()
        h.engine.reset()
        #expect(h.engine.extraTime == 0)
        #expect(h.engine.total == 25 * 60)
        #expect(h.engine.remaining == 25 * 60)
        #expect(h.store.sessions.isEmpty)
    }

    @Test func theExtensionDoesNotCarryIntoTheNextPhase() {
        let h = Harness()
        h.engine.start()
        h.engine.extend()
        h.elapse(30 * 60)
        #expect(h.engine.phase == .shortBreak)
        #expect(h.engine.extraTime == 0)
        #expect(h.engine.remaining == 5 * 60)
    }

    @Test func skippingAnExtendedSessionRecordsOnlyTheTimeWorked() {
        let h = Harness()
        h.engine.start()
        h.elapse(20 * 60)
        h.engine.extend()       // now a 30 minute session
        h.elapse(7 * 60)        // 27 minutes in, past the original length
        h.engine.skip()
        #expect(h.store.sessions.first?.seconds == 27.0 * 60)
        #expect(h.store.sessions.first?.completed == false)
        #expect(h.engine.extraTime == 0)
    }

    @Test func canExtendABreakToo() {
        let h = Harness()
        h.completeWorkSession()
        h.engine.start()
        h.engine.extend()
        #expect(h.engine.remaining == 10 * 60)
        h.elapse(10 * 60)
        #expect(h.engine.phase == .work)
        #expect(h.store.sessions.count == 1)
    }

    @Test func extensionIsCappedAtFourHours() {
        let h = Harness { $0.workMinutes = 235 }
        h.engine.start()
        #expect(h.engine.canExtend)
        h.engine.extend()
        #expect(h.engine.total == 240 * 60)
        #expect(h.engine.canExtend == false)
        h.engine.extend()
        #expect(h.engine.total == 240 * 60)
    }

    @Test func dockBadgeReflectsTheExtendedTime() {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.engine.extend()
        #expect(h.badges.last == "29:00")
    }

    @Test func canExtendOnceStartedEvenWhenPaused() {
        let h = Harness()
        h.engine.start()
        h.engine.pause()
        #expect(h.engine.canExtend)
    }
}

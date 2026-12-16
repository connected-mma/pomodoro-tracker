import Combine
import Testing
import Foundation
@testable import Pomodoro

@Suite("Settings")
struct SettingsTests {
    @Test func defaultValues() {
        let (s, _, _) = makeSettings()
        #expect(s.workMinutes == 25)
        #expect(s.shortBreakMinutes == 5)
        #expect(s.longBreakMinutes == 15)
        #expect(s.sessionsUntilLongBreak == 4)
        #expect(s.autoStartNext == false)
        #expect(s.soundEnabled == true)
        #expect(s.notificationsEnabled == true)
        #expect(s.showInMenuBar == true)
        #expect(s.launchAtLogin == false)
    }

    @Test func changesArePersistedToDefaults() {
        let (s, defaults, _) = makeSettings()
        s.workMinutes = 50
        s.shortBreakMinutes = 10
        s.longBreakMinutes = 30
        s.sessionsUntilLongBreak = 3
        s.autoStartNext = true
        s.soundEnabled = false
        s.notificationsEnabled = false
        s.showInMenuBar = false

        #expect(defaults.integer(forKey: "workMinutes") == 50)
        #expect(defaults.integer(forKey: "shortBreakMinutes") == 10)
        #expect(defaults.integer(forKey: "longBreakMinutes") == 30)
        #expect(defaults.integer(forKey: "sessionsUntilLongBreak") == 3)
        #expect(defaults.bool(forKey: "autoStartNext") == true)
        #expect(defaults.bool(forKey: "soundEnabled") == false)
        #expect(defaults.bool(forKey: "notificationsEnabled") == false)
        #expect(defaults.bool(forKey: "showInMenuBar") == false)
    }

    @Test func storedValuesAreLoadedOnInit() {
        let (s, defaults, _) = makeSettings()
        s.workMinutes = 45
        s.soundEnabled = false
        s.showInMenuBar = false

        let reloaded = Settings(defaults: defaults)
        #expect(reloaded.workMinutes == 45)
        #expect(reloaded.soundEnabled == false)
        #expect(reloaded.showInMenuBar == false)
    }

    @Test func invalidStoredDurationsFallBackToDefaults() {
        let name = "pomodoro.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.set(0, forKey: "workMinutes")
        defaults.set(-5, forKey: "shortBreakMinutes")
        let s = Settings(defaults: defaults)
        #expect(s.workMinutes == 25)
        #expect(s.shortBreakMinutes == 5)
    }

    @Test func changingASettingPublishesAChange() {
        let (s, _, _) = makeSettings()
        var changes = 0
        let token = s.objectWillChange.sink { changes += 1 }
        s.workMinutes = 30
        #expect(changes == 1)
        token.cancel()
    }

    // MARK: Phase 1 settings

    @Test func newShortcutSettingsDefaultToOn() {
        let (s, _, _) = makeSettings()
        #expect(s.hotkeyEnabled == true)
        #expect(s.menuBarClickToggles == true)
    }

    @Test func newShortcutSettingsPersist() {
        let (s, defaults, _) = makeSettings()
        s.hotkeyEnabled = false
        s.menuBarClickToggles = false
        let reloaded = Settings(defaults: defaults)
        #expect(reloaded.hotkeyEnabled == false)
        #expect(reloaded.menuBarClickToggles == false)
    }
}

@Suite("Daily goal setting")
struct DailyGoalSettingTests {
    @Test func defaultsToFour() {
        let (s, _, _) = makeSettings()
        #expect(s.dailyGoal == 4)
    }

    @Test func persistsChanges() {
        let (s, defaults, _) = makeSettings()
        s.dailyGoal = 7
        #expect(Settings(defaults: defaults).dailyGoal == 7)
    }

    @Test func zeroMeansOffAndIsRemembered() {
        let (s, defaults, _) = makeSettings()
        s.dailyGoal = 0
        #expect(Settings(defaults: defaults).dailyGoal == 0)
    }

    @Test func outOfRangeStoredValuesAreClamped() {
        let name = "pomodoro.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.set(99, forKey: "dailyGoal")
        #expect(Settings(defaults: defaults).dailyGoal == 20)
        defaults.set(-3, forKey: "dailyGoal")
        #expect(Settings(defaults: defaults).dailyGoal == 0)
    }
}

@Suite("Presets")
struct PresetTests {
    @Test func builtInPresets() {
        #expect(Preset.classic == Preset(name: "Classic", work: 25, shortBreak: 5, longBreak: 15))
        #expect(Preset.deepWork.work == 50)
        #expect(Preset.sprint.work == 15)
        #expect(Preset.all.count == 3)
        #expect(Set(Preset.all.map(\.id)).count == 3)
    }

    @Test func summaryShowsWorkAndBreak() {
        #expect(Preset.classic.summary == "25/5")
        #expect(Preset.deepWork.summary == "50/10")
        #expect(Preset.sprint.summary == "15/3")
    }

    @Test func defaultsMatchTheClassicPreset() {
        let (s, _, _) = makeSettings()
        #expect(s.activePreset == .classic)
    }

    @Test func applyingAPresetSetsAllThreeDurations() {
        let (s, _, _) = makeSettings()
        s.apply(.deepWork)
        #expect(s.workMinutes == 50)
        #expect(s.shortBreakMinutes == 10)
        #expect(s.longBreakMinutes == 30)
        #expect(s.activePreset == .deepWork)
    }

    @Test func applyingAPresetDoesNotTouchOtherSettings() {
        let (s, _, _) = makeSettings()
        s.sessionsUntilLongBreak = 3
        s.autoStartNext = true
        s.apply(.sprint)
        #expect(s.sessionsUntilLongBreak == 3)
        #expect(s.autoStartNext == true)
    }

    @Test func customDurationsHaveNoActivePreset() {
        let (s, _, _) = makeSettings()
        s.workMinutes = 40
        #expect(s.activePreset == nil)
    }

    @Test func presetSelectionPersists() {
        let (s, defaults, _) = makeSettings()
        s.apply(.sprint)
        #expect(Settings(defaults: defaults).activePreset == .sprint)
    }

    @MainActor
    @Test func applyingAPresetBeforeStartingUpdatesTheTimer() async {
        let h = Harness()
        h.settings.apply(.deepWork)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(h.engine.remaining == 50 * 60)
    }

    @MainActor
    @Test func applyingAPresetMidSessionLeavesTheRunningTimerAlone() async {
        let h = Harness()
        h.engine.start()
        h.elapse(60)
        h.settings.apply(.deepWork)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(h.engine.remaining == 24 * 60)
    }
}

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
}

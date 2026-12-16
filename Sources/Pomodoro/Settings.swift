import Foundation
import ServiceManagement

final class Settings: ObservableObject {
    private let defaults: UserDefaults

    @Published var workMinutes: Int { didSet { defaults.set(workMinutes, forKey: "workMinutes") } }
    @Published var shortBreakMinutes: Int { didSet { defaults.set(shortBreakMinutes, forKey: "shortBreakMinutes") } }
    @Published var longBreakMinutes: Int { didSet { defaults.set(longBreakMinutes, forKey: "longBreakMinutes") } }
    @Published var sessionsUntilLongBreak: Int { didSet { defaults.set(sessionsUntilLongBreak, forKey: "sessionsUntilLongBreak") } }
    @Published var autoStartNext: Bool { didSet { defaults.set(autoStartNext, forKey: "autoStartNext") } }
    @Published var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: "soundEnabled") } }
    @Published var notificationsEnabled: Bool { didSet { defaults.set(notificationsEnabled, forKey: "notificationsEnabled") } }
    @Published var showInMenuBar: Bool { didSet { defaults.set(showInMenuBar, forKey: "showInMenuBar") } }
    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: "launchAtLogin")
            do {
                if launchAtLogin { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Launch at login failed: \(error)")
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func int(_ key: String, _ fallback: Int) -> Int {
            let value = defaults.integer(forKey: key)
            return value > 0 ? value : fallback
        }
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) as? Bool ?? fallback
        }
        workMinutes = int("workMinutes", 25)
        shortBreakMinutes = int("shortBreakMinutes", 5)
        longBreakMinutes = int("longBreakMinutes", 15)
        sessionsUntilLongBreak = int("sessionsUntilLongBreak", 4)
        autoStartNext = bool("autoStartNext", false)
        soundEnabled = bool("soundEnabled", true)
        notificationsEnabled = bool("notificationsEnabled", true)
        showInMenuBar = bool("showInMenuBar", true)
        launchAtLogin = bool("launchAtLogin", false)
    }
}

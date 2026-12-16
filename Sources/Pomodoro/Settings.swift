import Foundation
import ServiceManagement

struct Preset: Identifiable, Hashable {
    let name: String
    let work: Int
    let shortBreak: Int
    let longBreak: Int
    var id: String { name }

    var summary: String { "\(work)/\(shortBreak)" }

    static let classic = Preset(name: "Classic", work: 25, shortBreak: 5, longBreak: 15)
    static let deepWork = Preset(name: "Deep work", work: 50, shortBreak: 10, longBreak: 30)
    static let sprint = Preset(name: "Sprint", work: 15, shortBreak: 3, longBreak: 10)
    static let all: [Preset] = [.classic, .deepWork, .sprint]
}

final class Settings: ObservableObject {
    private let defaults: UserDefaults

    @Published var workMinutes: Int { didSet { defaults.set(workMinutes, forKey: "workMinutes") } }
    @Published var shortBreakMinutes: Int { didSet { defaults.set(shortBreakMinutes, forKey: "shortBreakMinutes") } }
    @Published var longBreakMinutes: Int { didSet { defaults.set(longBreakMinutes, forKey: "longBreakMinutes") } }
    @Published var sessionsUntilLongBreak: Int { didSet { defaults.set(sessionsUntilLongBreak, forKey: "sessionsUntilLongBreak") } }
    @Published var autoStartNext: Bool { didSet { defaults.set(autoStartNext, forKey: "autoStartNext") } }
    @Published var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: "soundEnabled") } }
    @Published var notificationsEnabled: Bool { didSet { defaults.set(notificationsEnabled, forKey: "notificationsEnabled") } }
    @Published var showQuotes: Bool { didSet { defaults.set(showQuotes, forKey: "showQuotes") } }
    @Published var chime: Chime { didSet { defaults.set(chime.rawValue, forKey: "chime") } }
    @Published var chimeVolume: Double { didSet { defaults.set(chimeVolume, forKey: "chimeVolume") } }
    @Published var showBreakSuggestions: Bool { didSet { defaults.set(showBreakSuggestions, forKey: "showBreakSuggestions") } }
    @Published var dailyGoal: Int { didSet { defaults.set(dailyGoal, forKey: "dailyGoal") } }
    @Published var hotkeyEnabled: Bool { didSet { defaults.set(hotkeyEnabled, forKey: "hotkeyEnabled") } }
    @Published var menuBarClickToggles: Bool { didSet { defaults.set(menuBarClickToggles, forKey: "menuBarClickToggles") } }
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
        showQuotes = bool("showQuotes", true)
        chime = defaults.string(forKey: "chime").flatMap(Chime.init(rawValue:)) ?? .default
        chimeVolume = min(1, max(0.1, defaults.object(forKey: "chimeVolume") as? Double ?? 0.8))
        showBreakSuggestions = bool("showBreakSuggestions", true)
        dailyGoal = min(20, max(0, defaults.object(forKey: "dailyGoal") as? Int ?? 4))
        hotkeyEnabled = bool("hotkeyEnabled", true)
        menuBarClickToggles = bool("menuBarClickToggles", true)
        showInMenuBar = bool("showInMenuBar", true)
        launchAtLogin = bool("launchAtLogin", false)
    }

    var activePreset: Preset? {
        Preset.all.first { $0.work == workMinutes && $0.shortBreak == shortBreakMinutes && $0.longBreak == longBreakMinutes }
    }

    func apply(_ preset: Preset) {
        workMinutes = preset.work
        shortBreakMinutes = preset.shortBreak
        longBreakMinutes = preset.longBreak
    }
}

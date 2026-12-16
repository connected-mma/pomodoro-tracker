import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: Settings

    var body: some View {
        Form {
            Stepper("Focus: \(settings.workMinutes) min", value: $settings.workMinutes, in: 1...180)
            Stepper("Short break: \(settings.shortBreakMinutes) min", value: $settings.shortBreakMinutes, in: 1...60)
            Stepper("Long break: \(settings.longBreakMinutes) min", value: $settings.longBreakMinutes, in: 1...120)
            Stepper("Long break after \(settings.sessionsUntilLongBreak) sessions",
                    value: $settings.sessionsUntilLongBreak, in: 2...10)
            Divider()
            Toggle("Auto-start next phase", isOn: $settings.autoStartNext)
            Toggle("Play sound", isOn: $settings.soundEnabled)
            Toggle("Show notifications", isOn: $settings.notificationsEnabled)
            Toggle("Show timer in menu bar", isOn: $settings.showInMenuBar)
            Toggle("Launch at login", isOn: $settings.launchAtLogin)
        }
        .formStyle(.columns)
        .frame(maxWidth: 340)
    }
}

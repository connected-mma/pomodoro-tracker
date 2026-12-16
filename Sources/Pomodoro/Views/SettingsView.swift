import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: Settings

    var body: some View {
        Form {
            Picker("Preset", selection: presetBinding) {
                ForEach(Preset.all) { Text("\($0.name) (\($0.summary))").tag(Optional($0)) }
                Text("Custom").tag(Optional<Preset>.none)
            }
            Stepper("Focus: \(settings.workMinutes) min", value: $settings.workMinutes, in: 1...180)
            Stepper("Short break: \(settings.shortBreakMinutes) min", value: $settings.shortBreakMinutes, in: 1...60)
            Stepper("Long break: \(settings.longBreakMinutes) min", value: $settings.longBreakMinutes, in: 1...120)
            Stepper("Long break after \(settings.sessionsUntilLongBreak) sessions",
                    value: $settings.sessionsUntilLongBreak, in: 2...10)
            Stepper(settings.dailyGoal == 0 ? "Daily goal: off" : "Daily goal: \(settings.dailyGoal) sessions",
                    value: $settings.dailyGoal, in: 0...20)
            Toggle("Auto-start next phase", isOn: $settings.autoStartNext)
            Toggle("Play sound", isOn: $settings.soundEnabled)
            if settings.soundEnabled {
                HStack {
                    Picker("Chime", selection: $settings.chime) {
                        ForEach(Chime.allCases) { Text($0.displayName).tag($0) }
                    }
                    Button {
                        SoundPlayer.play(settings.chime, volume: settings.chimeVolume)
                    } label: { Image(systemName: "play.fill") }
                    .help("Preview")
                }
                HStack {
                    Text("Volume")
                    Slider(value: $settings.chimeVolume, in: 0.1...1)
                }
            }
            Toggle("Show motivational quotes", isOn: $settings.showQuotes)
            Toggle("Suggest things to do on breaks", isOn: $settings.showBreakSuggestions)
            Toggle("Show notifications", isOn: $settings.notificationsEnabled)
            Toggle("Show timer in menu bar", isOn: $settings.showInMenuBar)
            Toggle("Click menu bar timer to start/pause", isOn: $settings.menuBarClickToggles)
            Toggle("Global shortcut \(KeyCombo.toggleTimer.description) to open Pomodoro", isOn: $settings.hotkeyEnabled)
            Toggle("Launch at login", isOn: $settings.launchAtLogin)
        }
        .formStyle(.grouped)
    }

    private var presetBinding: Binding<Preset?> {
        Binding(get: { settings.activePreset },
                set: { if let preset = $0 { settings.apply(preset) } })
    }
}

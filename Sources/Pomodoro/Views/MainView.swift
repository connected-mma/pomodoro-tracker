import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case timer = "Timer", stats = "Stats", history = "History", settings = "Settings"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .timer: return "timer"
        case .stats: return "chart.bar.fill"
        case .history: return "list.bullet"
        case .settings: return "gearshape.fill"
        }
    }
}

final class TabModel: ObservableObject {
    @Published var tab: Tab = .timer
}

struct MainView: View {
    @StateObject private var model = TabModel()

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch model.tab {
                case .timer: TimerView()
                case .stats: StatsView()
                case .history: HistoryView()
                case .settings: SettingsView()
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            Divider()
            HStack(spacing: 0) {
                ForEach(Tab.allCases) { tab in
                    Button { model.tab = tab } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.icon).font(.system(size: 18))
                            Text(tab.rawValue).font(.caption2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(model.tab == tab ? Color.red : Color.secondary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(.bar)
        }
        .frame(minWidth: 400, minHeight: 560)
    }
}

struct TimerView: View {
    @EnvironmentObject var engine: TimerEngine
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: Settings

    private var color: Color { engine.phase == .work ? .red : .green }

    var body: some View {
        VStack(spacing: 20) {
            Text(engine.phase.label)
                .font(.title2.weight(.semibold))
                .foregroundStyle(color)

            ZStack {
                Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: engine.progress)
                    .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: engine.progress)
                Text(engine.format(engine.remaining))
                    .font(.system(size: 64, weight: .light, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 250, height: 250)

            HStack(spacing: 8) {
                ForEach(0..<settings.sessionsUntilLongBreak, id: \.self) { i in
                    Circle()
                        .fill(i < engine.positionInCycle ? Color.red : Color.secondary.opacity(0.25))
                        .frame(width: 10, height: 10)
                }
            }

            if !engine.hasStarted {
                HStack(spacing: 8) {
                    ForEach(Preset.all) { preset in
                        Button("\(preset.summary)") { settings.apply(preset) }
                            .buttonStyle(.bordered)
                            .tint(settings.activePreset == preset ? color : nil)
                            .help("\(preset.name): \(preset.work) min focus, \(preset.shortBreak) min break")
                    }
                }
                .controlSize(.small)
            }

            HStack {
                TextField("What are you working on?", text: $engine.task)
                    .textFieldStyle(.roundedBorder)
                if !store.recentTasks.isEmpty {
                    Menu {
                        ForEach(store.recentTasks, id: \.self) { t in
                            Button(t) { engine.task = t }
                        }
                    } label: { Image(systemName: "clock.arrow.circlepath") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
            .frame(maxWidth: 320)

            HStack(spacing: 12) {
                Button("Reset") { engine.reset() }
                    .disabled(!engine.hasStarted)
                Button(engine.isRunning ? "Pause" : (engine.hasStarted ? "Resume" : "Start")) { engine.toggle() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(color)
                Button("Skip") { engine.skip() }
            }
            .controlSize(.large)
        }
    }
}

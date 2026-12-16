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
            .padding(WindowLayout.contentPadding)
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
        .frame(minWidth: WindowLayout.minWidth, minHeight: WindowLayout.minHeight)
    }
}

enum WindowLayout {
    static let minWidth: CGFloat = 420
    static let minHeight: CGFloat = 620
    static let defaultWidth: CGFloat = 440
    static let defaultHeight: CGFloat = 740
    static let contentPadding: CGFloat = 24
    static let tabBarHeight: CGFloat = 60

    /// Height available to a tab's content in a window of the given height.
    static func contentHeight(windowHeight: CGFloat) -> CGFloat {
        windowHeight - 2 * contentPadding - tabBarHeight
    }
}

enum TimerLayout {
    static let maxRing: CGFloat = 250
    static let minRing: CGFloat = 140
    /// Height taken by everything on the Timer tab except the ring (labels, buttons, banners, spacing).
    static let reservedHeight: CGFloat = 365

    /// The ring grows to 250pt when there is room and shrinks (down to 140pt) in a short window.
    static func ringSize(availableHeight: CGFloat) -> CGFloat {
        min(maxRing, max(minRing, availableHeight - reservedHeight))
    }

    static func timeFontSize(ringSize: CGFloat) -> CGFloat { (ringSize * 0.26).rounded() }
    static func lineWidth(ringSize: CGFloat) -> CGFloat { max(8, (ringSize * 0.056).rounded()) }
}

struct TimerView: View {
    @EnvironmentObject var engine: TimerEngine
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: Settings

    private var color: Color { engine.phase == .work ? .red : .green }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                content(ringSize: TimerLayout.ringSize(availableHeight: geo.size.height))
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func content(ringSize: CGFloat) -> some View {
        VStack(spacing: 16) {
            GoalHeader()

            Text(engine.phase.label)
                .font(.title2.weight(.semibold))
                .foregroundStyle(color)

            ZStack {
                Circle().stroke(Color.secondary.opacity(0.2), lineWidth: TimerLayout.lineWidth(ringSize: ringSize))
                Circle()
                    .trim(from: 0, to: engine.progress)
                    .stroke(color, style: StrokeStyle(lineWidth: TimerLayout.lineWidth(ringSize: ringSize), lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: engine.progress)
                Text(engine.format(engine.remaining))
                    .font(.system(size: TimerLayout.timeFontSize(ringSize: ringSize), weight: .light, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: ringSize, height: ringSize)

            if let suggestion = engine.breakSuggestion {
                Label(suggestion, systemImage: "leaf")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.green)
                    .frame(maxWidth: 320)
            }

            if let completion = engine.lastCompletion {
                Text(completion.text)
                    .font(.headline)
                    .foregroundStyle(completion.reachedGoalNow ? Color.orange : Color.primary)
                    .transition(.opacity)
            }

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

            Button("+5 min") { engine.extend() }
                .buttonStyle(.link)
                .disabled(!engine.canExtend)
                .opacity(engine.hasStarted ? 1 : 0)
                .help("Just five more minutes")
                .keyboardShortcut("e", modifiers: .command)

            if settings.showQuotes {
                QuoteView(quote: engine.quote) { engine.refreshQuote() }
            }
        }
    }
}

/// Streak and daily goal. Observes only the store, so it doesn't redraw on every timer tick.
struct GoalHeader: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: Settings

    var body: some View {
        let stats = Stats(sessions: store.sessions)
        let goal = DailyGoal(completed: stats.todayCount, target: settings.dailyGoal)
        HStack {
            Text(StreakSummary.text(streak: stats.streak, completedToday: goal.completed))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            if goal.isEnabled {
                HStack(spacing: 6) {
                    Text(goal.isReached ? "Goal reached" : "\(goal.remaining) to go")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ZStack {
                        Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 4)
                        Circle()
                            .trim(from: 0, to: goal.fraction)
                            .stroke(goal.isReached ? Color.orange : Color.red,
                                    style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 0.4), value: goal.fraction)
                        if goal.isReached {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.orange)
                        } else {
                            Text(goal.label).font(.system(size: 9, weight: .semibold)).monospacedDigit()
                        }
                    }
                    .frame(width: 34, height: 34)
                    .padding(3)
                }
                .help("Daily goal: \(goal.completed) of \(goal.target) focus sessions")
            } else {
                Text("\(goal.completed) today").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

enum QuoteStyle {
    static let maxWidth: CGFloat = 360
    static let maxLines = 3
}

struct QuoteView: View {
    let quote: Quote
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            Text("“\(quote.text)”")
                .font(.title3.italic())
                .multilineTextAlignment(.center)
                .lineLimit(QuoteStyle.maxLines)
            if let author = quote.author {
                Text("— \(author)").font(.callout)
            }
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: QuoteStyle.maxWidth)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .help("Click for another quote")
        .animation(.easeInOut(duration: 0.3), value: quote)
    }
}

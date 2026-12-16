import AppKit
import Combine
import Foundation

enum Phase {
    case work, shortBreak, longBreak

    var label: String {
        switch self {
        case .work: return "Focus"
        case .shortBreak: return "Short break"
        case .longBreak: return "Long break"
        }
    }

    var emoji: String { self == .work ? "🍅" : "☕️" }
}

@MainActor
final class TimerEngine: ObservableObject {
    @Published private(set) var phase: Phase = .work
    @Published private(set) var remaining: TimeInterval
    @Published private(set) var isRunning = false
    @Published private(set) var completedWork = 0
    @Published var task = ""

    private let settings: Settings
    private let store: Store
    private var endDate: Date?
    private var phaseStart: Date?
    private var ticker: Timer?
    private var cancellable: AnyCancellable?

    init(settings: Settings, store: Store) {
        self.settings = settings
        self.store = store
        self.remaining = TimeInterval(settings.workMinutes * 60)
        cancellable = settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.settingsChanged() }
        }
    }

    var total: TimeInterval { duration(for: phase) }
    var progress: Double { total > 0 ? 1 - remaining / total : 0 }
    var hasStarted: Bool { phaseStart != nil }

    var menuTitle: String {
        guard hasStarted else { return "🍅" }
        return "\(phase.emoji) \(format(remaining))"
    }

    var positionInCycle: Int { completedWork % settings.sessionsUntilLongBreak }

    func format(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.up)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    func duration(for phase: Phase) -> TimeInterval {
        switch phase {
        case .work: return TimeInterval(settings.workMinutes * 60)
        case .shortBreak: return TimeInterval(settings.shortBreakMinutes * 60)
        case .longBreak: return TimeInterval(settings.longBreakMinutes * 60)
        }
    }

    func toggle() { isRunning ? pause() : start() }

    func start() {
        guard !isRunning else { return }
        let now = Date()
        if phaseStart == nil { phaseStart = now }
        endDate = now.addingTimeInterval(remaining)
        isRunning = true
        startTicker()
    }

    func pause() {
        guard isRunning else { return }
        updateRemaining()
        isRunning = false
        endDate = nil
        stopTicker()
    }

    func reset() {
        updateRemaining()
        recordIfNeeded(completed: false)
        isRunning = false
        endDate = nil
        phaseStart = nil
        stopTicker()
        remaining = duration(for: phase)
        updateDock()
    }

    func skip() {
        updateRemaining()
        recordIfNeeded(completed: false)
        advance(autoStart: false)
    }

    private func settingsChanged() {
        if !hasStarted { remaining = duration(for: phase) }
    }

    private func startTicker() {
        stopTicker()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func updateRemaining() {
        if let endDate { remaining = max(0, endDate.timeIntervalSinceNow) }
        updateDock()
    }

    private func updateDock() {
        let label: String? = hasStarted ? format(remaining) : nil
        if NSApplication.shared.dockTile.badgeLabel != label {
            NSApplication.shared.dockTile.badgeLabel = label
        }
    }

    private func tick() {
        updateRemaining()
        if remaining <= 0 { finish() }
    }

    private func finish() {
        let finishedPhase = phase
        recordIfNeeded(completed: true)
        advance(autoStart: settings.autoStartNext)

        let title = finishedPhase == .work ? "Focus session complete" : "Break is over"
        let body = finishedPhase == .work ? "Time for a \(phase == .longBreak ? "long" : "short") break." : "Ready for the next focus session?"
        Notifier.shared.notify(title: title, body: body,
                               sound: settings.soundEnabled, banner: settings.notificationsEnabled)
    }

    private func advance(autoStart: Bool) {
        stopTicker()
        isRunning = false
        endDate = nil
        phaseStart = nil
        if phase == .work {
            completedWork += 1
            phase = completedWork % settings.sessionsUntilLongBreak == 0 ? .longBreak : .shortBreak
        } else {
            phase = .work
        }
        remaining = duration(for: phase)
        updateDock()
        if autoStart { start() }
    }

    private func recordIfNeeded(completed: Bool) {
        guard phase == .work, let phaseStart else { return }
        let elapsed = completed ? total : total - remaining
        guard elapsed >= 1 else { return }
        store.add(SessionRecord(task: task.trimmingCharacters(in: .whitespaces),
                                start: phaseStart, seconds: elapsed, completed: completed))
    }
}

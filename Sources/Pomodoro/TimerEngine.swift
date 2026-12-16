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

typealias NotifyHandler = (_ title: String, _ body: String, _ banner: Bool) -> Void
typealias PlaySoundHandler = (_ chime: Chime, _ volume: Double) -> Void
typealias BreakSuggester = (_ phase: Phase, _ previous: String?) -> String

@MainActor
final class TimerEngine: ObservableObject {
    @Published private(set) var phase: Phase = .work
    @Published private(set) var remaining: TimeInterval
    @Published private(set) var isRunning = false
    @Published private(set) var completedWork = 0
    @Published var task = ""
    @Published private(set) var lastCompletion: CompletionMessage?
    @Published private(set) var breakSuggestion: String?
    @Published private(set) var quote: Quote
    @Published private(set) var extraTime: TimeInterval = 0

    private let settings: Settings
    private let store: Store
    private let now: () -> Date
    private let calendar: Calendar
    private let notify: NotifyHandler
    private let playSound: PlaySoundHandler
    private let suggestBreak: BreakSuggester
    private let nextQuote: QuoteSource
    private var lastSuggestion: String?
    private let setDockBadge: (String?) -> Void
    private var currentBadge: String?
    private var endDate: Date?
    private var phaseStart: Date?
    private var ticker: Timer?
    private var cancellable: AnyCancellable?

    init(settings: Settings,
         store: Store,
         now: @escaping () -> Date = Date.init,
         calendar: Calendar = .current,
         notify: @escaping NotifyHandler = { Notifier.shared.notify(title: $0, body: $1, banner: $2) },
         playSound: @escaping PlaySoundHandler = { chime, volume in MainActor.assumeIsolated { SoundPlayer.play(chime, volume: volume) } },
         suggestBreak: @escaping BreakSuggester = { BreakSuggestions.suggestion(for: $0, previous: $1) },
         quoteSource: QuoteSource? = nil,
         setDockBadge: @escaping (String?) -> Void = { label in MainActor.assumeIsolated { NSApplication.shared.dockTile.badgeLabel = label } }) {
        self.settings = settings
        self.store = store
        self.now = now
        self.calendar = calendar
        self.notify = notify
        self.playSound = playSound
        self.suggestBreak = suggestBreak
        let decks = QuoteDecks()
        let source = quoteSource ?? { decks.next($0) }
        self.nextQuote = source
        self.quote = source(.focus)
        self.setDockBadge = setDockBadge
        self.task = store.recentTasks.first ?? ""
        self.remaining = TimeInterval(settings.workMinutes * 60)
        cancellable = settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.settingsChanged() }
        }
    }

    static let extensionStep: TimeInterval = 5 * 60
    static let maxSessionLength: TimeInterval = 4 * 60 * 60

    var total: TimeInterval { duration(for: phase) + extraTime }
    var canExtend: Bool { hasStarted && total + Self.extensionStep <= Self.maxSessionLength }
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

    /// Shows a different quote for the current phase.
    func refreshQuote() {
        quote = nextQuote(phase == .work ? .focus : .rest)
    }

    /// "Just five more minutes": lengthens the current session, whether it is running or paused.
    func extend() {
        guard canExtend else { return }
        updateRemaining()
        extraTime += Self.extensionStep
        remaining += Self.extensionStep
        if isRunning { endDate = endDate?.addingTimeInterval(Self.extensionStep) }
        updateDock()
    }

    func start() {
        guard !isRunning else { return }
        if phase == .work { lastCompletion = nil }
        let start = now()
        if phaseStart == nil { phaseStart = start }
        endDate = start.addingTimeInterval(remaining)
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
        lastCompletion = nil
        extraTime = 0
        isRunning = false
        endDate = nil
        phaseStart = nil
        stopTicker()
        remaining = duration(for: phase)
        updateDock()
    }

    func skip() {
        lastCompletion = nil
        updateRemaining()
        recordIfNeeded(completed: false)
        advance(autoStart: false, workCompleted: false)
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
        if let endDate { remaining = max(0, endDate.timeIntervalSince(now())) }
        updateDock()
    }

    private func updateDock() {
        let label: String? = hasStarted ? format(remaining) : nil
        if currentBadge != label {
            currentBadge = label
            setDockBadge(label)
        }
    }

    func tick() {
        updateRemaining()
        if remaining <= 0 { finish() }
    }

    var completedToday: Int {
        Stats(sessions: store.sessions, calendar: calendar, now: now()).todayCount
    }

    private func finish() {
        let finishedPhase = phase
        recordIfNeeded(completed: true)

        var message: CompletionMessage?
        if finishedPhase == .work {
            message = CompletionMessage.make(completedToday: completedToday, target: settings.dailyGoal)
            lastCompletion = message
        }

        advance(autoStart: settings.autoStartNext, workCompleted: true)

        let title: String
        var body: String
        if finishedPhase == .work, let message {
            title = message.reachedGoalNow ? "Daily goal reached 🎉" : "Focus session complete"
            body = "\(message.text) Time for a \(phase == .longBreak ? "long" : "short") break."
            if let suggestion = breakSuggestion { body += " \(suggestion)" }
        } else {
            title = "Break is over"
            body = "Ready for the next focus session?"
        }
        notify(title, body, settings.notificationsEnabled)
        if settings.soundEnabled {
            let celebrate = message?.reachedGoalNow ?? false
            playSound(celebrate ? Chime.celebration(avoiding: settings.chime) : settings.chime, settings.chimeVolume)
        }
    }

    private func advance(autoStart: Bool, workCompleted: Bool) {
        stopTicker()
        isRunning = false
        endDate = nil
        phaseStart = nil
        if phase == .work {
            if workCompleted {
                completedWork += 1
                phase = completedWork % settings.sessionsUntilLongBreak == 0 ? .longBreak : .shortBreak
            } else {
                phase = .shortBreak
            }
        } else {
            phase = .work
        }
        extraTime = 0
        refreshQuote()
        if phase != .work && settings.showBreakSuggestions {
            let suggestion = suggestBreak(phase, lastSuggestion)
            lastSuggestion = suggestion
            breakSuggestion = suggestion
        } else {
            breakSuggestion = nil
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

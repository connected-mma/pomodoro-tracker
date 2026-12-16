import AppKit
import Combine

enum StatusClickAction: Equatable {
    case toggleTimer
    case showMenu

    static func resolve(isRightClick: Bool, controlHeld: Bool, leftClickToggles: Bool) -> StatusClickAction {
        if isRightClick || controlHeld || !leftClickToggles { return .showMenu }
        return .toggleTimer
    }
}

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let engine: TimerEngine
    private let settings: Settings
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let statusLine = NSMenuItem()
    private let toggleItem = NSMenuItem()
    private let resetItem = NSMenuItem()
    private let extendItem = NSMenuItem()
    private let menu = NSMenu()
    private var cancellables = Set<AnyCancellable>()

    init(engine: TimerEngine, settings: Settings) {
        self.engine = engine
        self.settings = settings
        super.init()

        statusLine.isEnabled = false
        toggleItem.target = self
        toggleItem.action = #selector(toggle)
        resetItem.title = "Reset"
        resetItem.target = self
        resetItem.action = #selector(reset)

        extendItem.title = "Add 5 minutes"
        extendItem.target = self
        extendItem.action = #selector(extend)

        let skip = NSMenuItem(title: "Skip", action: #selector(skip), keyEquivalent: "")
        skip.target = self
        let open = NSMenuItem(title: "Open Pomodoro", action: #selector(openWindow), keyEquivalent: "")
        open.target = self
        let quit = NSMenuItem(title: "Quit Pomodoro", action: #selector(quit), keyEquivalent: "")
        quit.target = self

        menu.delegate = self
        [statusLine, .separator(), toggleItem, extendItem, skip, resetItem, .separator(), open, quit].forEach(menu.addItem)
        item.button?.target = self
        item.button?.action = #selector(statusClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        engine.objectWillChange.merge(with: settings.objectWillChange)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }
            .store(in: &cancellables)
        refresh()
    }

    private func refresh() {
        item.isVisible = settings.showInMenuBar
        item.button?.toolTip = settings.menuBarClickToggles
            ? "Click to start or pause · Right-click for menu"
            : "Click for menu"
        let title = engine.menuTitle
        if item.button?.title != title {
            item.button?.attributedTitle = NSAttributedString(
                string: title,
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)])
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        statusLine.title = engine.hasStarted ? "\(engine.phase.label) – \(engine.format(engine.remaining))" : "Ready to focus"
        toggleItem.title = engine.isRunning ? "Pause" : (engine.hasStarted ? "Resume" : "Start")
        resetItem.isEnabled = engine.hasStarted
        extendItem.isEnabled = engine.canExtend
    }

    @objc private func statusClicked() {
        let event = NSApplication.shared.currentEvent
        let action = StatusClickAction.resolve(
            isRightClick: event?.type == .rightMouseUp,
            controlHeld: event?.modifierFlags.contains(.control) ?? false,
            leftClickToggles: settings.menuBarClickToggles)
        switch action {
        case .toggleTimer:
            engine.toggle()
        case .showMenu:
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        }
    }

    @objc private func toggle() { engine.toggle() }
    @objc private func reset() { engine.reset() }
    @objc private func extend() { engine.extend() }
    @objc private func skip() { engine.skip() }
    @objc private func quit() { NSApplication.shared.terminate(nil) }

    @objc private func openWindow() {
        AppKitWindowPresenter().showMainWindow()
    }
}

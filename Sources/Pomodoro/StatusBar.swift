import AppKit
import Combine

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let engine: TimerEngine
    private let settings: Settings
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let statusLine = NSMenuItem()
    private let toggleItem = NSMenuItem()
    private let resetItem = NSMenuItem()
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

        let skip = NSMenuItem(title: "Skip", action: #selector(skip), keyEquivalent: "")
        skip.target = self
        let open = NSMenuItem(title: "Open Pomodoro", action: #selector(openWindow), keyEquivalent: "")
        open.target = self
        let quit = NSMenuItem(title: "Quit Pomodoro", action: #selector(quit), keyEquivalent: "")
        quit.target = self

        let menu = NSMenu()
        menu.delegate = self
        [statusLine, .separator(), toggleItem, skip, resetItem, .separator(), open, quit].forEach(menu.addItem)
        item.menu = menu

        engine.objectWillChange.merge(with: settings.objectWillChange)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }
            .store(in: &cancellables)
        refresh()
    }

    private func refresh() {
        item.isVisible = settings.showInMenuBar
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
    }

    @objc private func toggle() { engine.toggle() }
    @objc private func reset() { engine.reset() }
    @objc private func skip() { engine.skip() }
    @objc private func quit() { NSApplication.shared.terminate(nil) }

    @objc private func openWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        NSApplication.shared.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    }
}

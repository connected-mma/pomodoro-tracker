import SwiftUI

@MainActor
final class AppContext {
    static let shared = AppContext()
    let settings = Settings()
    let store = Store()
    let engine: TimerEngine

    private init() {
        engine = TimerEngine(settings: settings, store: store)
        Notifier.shared.setUp()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController?
    private var hotKeys: HotKeyController?
    private var windowPresenter: AppKitWindowPresenter?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            let context = AppContext.shared
            statusBar = StatusBarController(engine: context.engine, settings: context.settings)
            let presenter = AppKitWindowPresenter()
            windowPresenter = presenter
            hotKeys = HotKeyController(settings: context.settings, presenter: presenter)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct PomodoroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Pomodoro", id: "main") {
            MainView()
                .environmentObject(AppContext.shared.engine)
                .environmentObject(AppContext.shared.settings)
                .environmentObject(AppContext.shared.store)
        }
        .defaultSize(width: WindowLayout.defaultWidth, height: WindowLayout.defaultHeight)
    }
}

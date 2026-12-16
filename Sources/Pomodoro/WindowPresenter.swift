import AppKit

@MainActor
protocol MainWindowPresenting: AnyObject {
    func showMainWindow()
}

/// Brings the Pomodoro window to the front, even if the app is hidden, minimised or in the background.
@MainActor
final class AppKitWindowPresenter: MainWindowPresenting {
    func showMainWindow() {
        let app = NSApplication.shared
        app.unhide(nil)
        app.activate(ignoringOtherApps: true)
        guard let window = app.windows.first(where: { $0.canBecomeMain }) else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
}

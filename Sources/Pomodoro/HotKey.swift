import AppKit
import Carbon.HIToolbox
import Combine

struct KeyCombo: Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let description: String

    static let toggleTimer = KeyCombo(keyCode: UInt32(kVK_ANSI_P),
                                      modifiers: UInt32(controlKey | optionKey),
                                      description: "⌃⌥P")
}

protocol HotKeyRegistrar: AnyObject {
    /// Returns false if the system refused the registration (for example, another app owns the combo).
    func register(_ combo: KeyCombo, handler: @escaping () -> Void) -> Bool
    func unregister()
}

/// System-wide hotkey via Carbon. Needs no Accessibility permission.
final class CarbonHotKeyRegistrar: HotKeyRegistrar {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var handler: (() -> Void)?

    func register(_ combo: KeyCombo, handler: @escaping () -> Void) -> Bool {
        unregister()
        self.handler = handler

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let registrar = Unmanaged<CarbonHotKeyRegistrar>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { registrar.handler?() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
        guard installStatus == noErr else { return false }

        let id = EventHotKeyID(signature: OSType(0x504D4452), id: 1) // 'PMDR'
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, id,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr {
            unregister()
            return false
        }
        return true
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        hotKeyRef = nil
        handlerRef = nil
        handler = nil
    }

    deinit { unregister() }
}

/// Keeps the global hotkey registered exactly when the setting says it should be.
@MainActor
final class HotKeyController {
    private let settings: Settings
    private let registrar: HotKeyRegistrar
    private let combo: KeyCombo
    private let action: () -> Void
    private var cancellable: AnyCancellable?
    private(set) var isRegistered = false

    init(settings: Settings,
         registrar: HotKeyRegistrar = CarbonHotKeyRegistrar(),
         combo: KeyCombo = .toggleTimer,
         action: @escaping () -> Void) {
        self.settings = settings
        self.registrar = registrar
        self.combo = combo
        self.action = action
        cancellable = settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.sync() }
        }
        sync()
    }

    func sync() {
        if settings.hotkeyEnabled && !isRegistered {
            isRegistered = registrar.register(combo) { [action] in action() }
        } else if !settings.hotkeyEnabled && isRegistered {
            registrar.unregister()
            isRegistered = false
        }
    }
}

extension HotKeyController {
    /// The app's shortcut only brings the window forward; it never starts or pauses the timer.
    convenience init(settings: Settings,
                     presenter: MainWindowPresenting,
                     registrar: HotKeyRegistrar = CarbonHotKeyRegistrar()) {
        self.init(settings: settings, registrar: registrar) { [weak presenter] in
            presenter?.showMainWindow()
        }
    }
}

import Testing
import Foundation
import Carbon.HIToolbox
@testable import Pomodoro

final class MockRegistrar: HotKeyRegistrar {
    var registerCalls: [KeyCombo] = []
    var unregisterCalls = 0
    var shouldSucceed = true
    private var handler: (() -> Void)?

    func register(_ combo: KeyCombo, handler: @escaping () -> Void) -> Bool {
        registerCalls.append(combo)
        guard shouldSucceed else { return false }
        self.handler = handler
        return true
    }

    func unregister() {
        unregisterCalls += 1
        handler = nil
    }

    /// Simulates the user pressing the hotkey.
    func fire() { handler?() }
}

@MainActor
final class MockPresenter: MainWindowPresenting {
    private(set) var showCount = 0
    func showMainWindow() { showCount += 1 }
}

@MainActor
@Suite("Global hotkey")
struct HotKeyControllerTests {
    private func settle() async { try? await Task.sleep(for: .milliseconds(50)) }

    @Test func comboIsControlOptionP() {
        let combo = KeyCombo.toggleTimer
        #expect(combo.keyCode == UInt32(kVK_ANSI_P))
        #expect(combo.modifiers == UInt32(controlKey | optionKey))
        #expect(combo.description == "⌃⌥P")
    }

    @Test func registersOnLaunchWhenEnabled() {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        let controller = HotKeyController(settings: settings, registrar: registrar) {}
        #expect(controller.isRegistered)
        #expect(registrar.registerCalls == [.toggleTimer])
    }

    @Test func doesNotRegisterWhenDisabled() {
        let (settings, _, _) = makeSettings()
        settings.hotkeyEnabled = false
        let registrar = MockRegistrar()
        let controller = HotKeyController(settings: settings, registrar: registrar) {}
        #expect(controller.isRegistered == false)
        #expect(registrar.registerCalls.isEmpty)
    }

    @Test func pressingTheHotkeyRunsTheAction() {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        var presses = 0
        let controller = HotKeyController(settings: settings, registrar: registrar) { presses += 1 }
        registrar.fire()
        registrar.fire()
        #expect(presses == 2)
        _ = controller
    }

    @Test func pressingTheHotkeyShowsTheWindowWithoutTouchingTheTimer() {
        let h = Harness()
        let registrar = MockRegistrar()
        let presenter = MockPresenter()
        let controller = HotKeyController(settings: h.settings, presenter: presenter, registrar: registrar)

        registrar.fire()
        #expect(presenter.showCount == 1)
        #expect(h.engine.isRunning == false)
        #expect(h.engine.hasStarted == false)
        #expect(h.engine.remaining == 25 * 60)
        _ = controller
    }

    @Test func pressingTheHotkeyWhileRunningDoesNotPauseTheTimer() {
        let h = Harness()
        let registrar = MockRegistrar()
        let presenter = MockPresenter()
        let controller = HotKeyController(settings: h.settings, presenter: presenter, registrar: registrar)

        h.engine.start()
        registrar.fire()
        #expect(presenter.showCount == 1)
        #expect(h.engine.isRunning)
        _ = controller
    }

    @Test func everyPressShowsTheWindowAgain() {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        let presenter = MockPresenter()
        let controller = HotKeyController(settings: settings, presenter: presenter, registrar: registrar)
        registrar.fire(); registrar.fire(); registrar.fire()
        #expect(presenter.showCount == 3)
        _ = controller
    }

    @Test func nothingHappensAfterTheHotkeyIsDisabled() async {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        let presenter = MockPresenter()
        let controller = HotKeyController(settings: settings, presenter: presenter, registrar: registrar)
        settings.hotkeyEnabled = false
        await settle()
        registrar.fire()
        #expect(presenter.showCount == 0)
        _ = controller
    }

    @Test func disablingTheSettingUnregisters() async {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        let controller = HotKeyController(settings: settings, registrar: registrar) {}
        settings.hotkeyEnabled = false
        await settle()
        #expect(controller.isRegistered == false)
        #expect(registrar.unregisterCalls == 1)
    }

    @Test func reEnablingTheSettingRegistersAgain() async {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        let controller = HotKeyController(settings: settings, registrar: registrar) {}
        settings.hotkeyEnabled = false
        await settle()
        settings.hotkeyEnabled = true
        await settle()
        #expect(controller.isRegistered)
        #expect(registrar.registerCalls.count == 2)
    }

    @Test func unrelatedSettingChangesDoNotReRegister() async {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        let controller = HotKeyController(settings: settings, registrar: registrar) {}
        settings.workMinutes = 30
        settings.soundEnabled = false
        await settle()
        #expect(registrar.registerCalls.count == 1)
        #expect(registrar.unregisterCalls == 0)
        _ = controller
    }

    @Test func failedRegistrationIsReportedAndRetriedLater() async {
        let (settings, _, _) = makeSettings()
        let registrar = MockRegistrar()
        registrar.shouldSucceed = false
        let controller = HotKeyController(settings: settings, registrar: registrar) {}
        #expect(controller.isRegistered == false)

        registrar.shouldSucceed = true
        controller.sync()
        #expect(controller.isRegistered)
    }
}

@Suite("Carbon hotkey registrar", .serialized)
struct CarbonRegistrarTests {
    // An obscure combo so this never collides with a running copy of the app.
    private let testCombo = KeyCombo(keyCode: UInt32(kVK_F19),
                                     modifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey),
                                     description: "test")

    @Test func registersAndUnregistersWithTheSystem() {
        let registrar = CarbonHotKeyRegistrar()
        #expect(registrar.register(testCombo) {})
        registrar.unregister()
    }

    @Test func registeringTwiceReplacesTheFirstRegistration() {
        let registrar = CarbonHotKeyRegistrar()
        #expect(registrar.register(testCombo) {})
        #expect(registrar.register(testCombo) {})
        registrar.unregister()
    }

    @Test func aComboCanBeReregisteredAfterUnregistering() {
        let first = CarbonHotKeyRegistrar()
        #expect(first.register(testCombo) {})
        first.unregister()
        let second = CarbonHotKeyRegistrar()
        #expect(second.register(testCombo) {})
        second.unregister()
    }

    @Test func aComboAlreadyOwnedByAnotherRegistrarIsRejected() {
        let owner = CarbonHotKeyRegistrar()
        #expect(owner.register(testCombo) {})
        let other = CarbonHotKeyRegistrar()
        #expect(other.register(testCombo) {} == false)
        owner.unregister()
    }
}

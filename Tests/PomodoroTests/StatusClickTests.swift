import Testing
@testable import Pomodoro

@Suite("Menu bar click behaviour")
struct StatusClickTests {
    @Test func leftClickTogglesTheTimerWhenEnabled() {
        #expect(StatusClickAction.resolve(isRightClick: false, controlHeld: false, leftClickToggles: true) == .toggleTimer)
    }

    @Test func rightClickAlwaysShowsTheMenu() {
        #expect(StatusClickAction.resolve(isRightClick: true, controlHeld: false, leftClickToggles: true) == .showMenu)
        #expect(StatusClickAction.resolve(isRightClick: true, controlHeld: false, leftClickToggles: false) == .showMenu)
    }

    @Test func controlClickShowsTheMenu() {
        #expect(StatusClickAction.resolve(isRightClick: false, controlHeld: true, leftClickToggles: true) == .showMenu)
    }

    @Test func leftClickShowsTheMenuWhenToggleIsDisabled() {
        #expect(StatusClickAction.resolve(isRightClick: false, controlHeld: false, leftClickToggles: false) == .showMenu)
    }
}

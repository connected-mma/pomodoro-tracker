import Testing
import SwiftUI
@testable import Pomodoro

@Suite("Window and timer layout")
struct LayoutTests {
    @Test func ringIsFullSizeWhenThereIsRoom() {
        #expect(TimerLayout.ringSize(availableHeight: 1000) == TimerLayout.maxRing)
        #expect(TimerLayout.ringSize(availableHeight: TimerLayout.reservedHeight + TimerLayout.maxRing) == TimerLayout.maxRing)
    }

    @Test func ringShrinksInAShortWindow() {
        let size = TimerLayout.ringSize(availableHeight: TimerLayout.reservedHeight + 200)
        #expect(size == 200)
    }

    @Test func ringNeverGetsSmallerThanTheMinimum() {
        #expect(TimerLayout.ringSize(availableHeight: 0) == TimerLayout.minRing)
        #expect(TimerLayout.ringSize(availableHeight: -50) == TimerLayout.minRing)
        #expect(TimerLayout.ringSize(availableHeight: TimerLayout.reservedHeight) == TimerLayout.minRing)
    }

    @Test func ringGrowsMonotonicallyWithHeight() {
        var previous: CGFloat = 0
        for height in stride(from: CGFloat(0), through: 900, by: 10) {
            let size = TimerLayout.ringSize(availableHeight: height)
            #expect(size >= previous)
            #expect(size >= TimerLayout.minRing && size <= TimerLayout.maxRing)
            previous = size
        }
    }

    @Test func defaultWindowShowsTheFullSizeRing() {
        let available = WindowLayout.contentHeight(windowHeight: WindowLayout.defaultHeight)
        #expect(TimerLayout.ringSize(availableHeight: available) == TimerLayout.maxRing)
    }

    @Test func smallestWindowStillFitsTheTimerWithoutScrolling() {
        let available = WindowLayout.contentHeight(windowHeight: WindowLayout.minHeight)
        #expect(available >= TimerLayout.reservedHeight + TimerLayout.minRing)
    }

    @Test func defaultWindowIsNotSmallerThanTheMinimum() {
        #expect(WindowLayout.defaultWidth >= WindowLayout.minWidth)
        #expect(WindowLayout.defaultHeight >= WindowLayout.minHeight)
    }

    @Test func fontAndStrokeScaleWithTheRing() {
        #expect(TimerLayout.timeFontSize(ringSize: 250) > TimerLayout.timeFontSize(ringSize: 150))
        #expect(TimerLayout.lineWidth(ringSize: 250) > TimerLayout.lineWidth(ringSize: 150))
        #expect(TimerLayout.lineWidth(ringSize: 10) >= 8)
    }

    @Test func timeTextFitsInsideTheRing() {
        // "25:00" in a light rounded font is about 2.6 em wide; the inner diameter must exceed that.
        for ring in stride(from: TimerLayout.minRing, through: TimerLayout.maxRing, by: 10) {
            let font = TimerLayout.timeFontSize(ringSize: ring)
            let inner = ring - 2 * TimerLayout.lineWidth(ringSize: ring)
            #expect(font * 2.6 < inner)
        }
    }
}

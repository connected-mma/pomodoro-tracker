import Testing
import Foundation
@testable import Pomodoro

@Suite("Store")
struct StoreTests {
    @Test func startsEmptyWhenNoFileExists() {
        #expect(makeStore().sessions.isEmpty)
    }

    @Test func addInsertsNewestFirst() {
        let store = makeStore()
        store.add(makeSession("a"))
        store.add(makeSession("b"))
        #expect(store.sessions.map(\.task) == ["b", "a"])
    }

    @Test func sessionsPersistAcrossInstances() {
        let url = makeTempStoreURL()
        let first = makeStore(url: url)
        let record = makeSession("Persist me", minutes: 12, completed: false)
        first.add(record)

        let second = Store(url: url)
        #expect(second.sessions.count == 1)
        #expect(second.sessions.first?.id == record.id)
        #expect(second.sessions.first?.task == "Persist me")
        #expect(second.sessions.first?.seconds == 12.0 * 60)
        #expect(second.sessions.first?.completed == false)
    }

    @Test func dateSurvivesRoundTripToWholeSecond() {
        let url = makeTempStoreURL()
        let first = makeStore(url: url)
        first.add(makeSession(start: TestDates.now))
        let loaded = Store(url: url).sessions.first?.start
        #expect(loaded == TestDates.now)
    }

    @Test func loadSortsNewestFirst() throws {
        let url = makeTempStoreURL()
        let writer = makeStore(url: url)
        writer.add(makeSession("old", start: TestDates.daysAgo(3)))
        writer.add(makeSession("new", start: TestDates.now))
        writer.add(makeSession("mid", start: TestDates.daysAgo(1)))
        #expect(Store(url: url).sessions.map(\.task) == ["new", "mid", "old"])
    }

    @Test func deleteRemovesOnlyThatRecordAndPersists() {
        let url = makeTempStoreURL()
        let store = makeStore(url: url)
        let a = makeSession("a"), b = makeSession("b")
        store.add(a); store.add(b)
        store.delete(a)
        #expect(store.sessions.map(\.task) == ["b"])
        #expect(Store(url: url).sessions.map(\.task) == ["b"])
    }

    @Test func clearRemovesEverythingAndPersists() {
        let url = makeTempStoreURL()
        let store = makeStore(url: url)
        store.add(makeSession()); store.add(makeSession())
        store.clear()
        #expect(store.sessions.isEmpty)
        #expect(Store(url: url).sessions.isEmpty)
    }

    @Test func corruptFileLoadsAsEmpty() throws {
        let url = makeTempStoreURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        #expect(Store(url: url).sessions.isEmpty)
    }

    // MARK: recentTasks

    @Test func recentTasksAreUniqueNonEmptyAndMostRecentFirst() {
        let store = makeStore()
        ["a", "", "b", "a", "c", "b"].forEach { store.add(makeSession($0)) }
        // Newest first: b, c, a, b, "", a  → unique non-empty: b, c, a
        #expect(store.recentTasks == ["b", "c", "a"])
    }

    @Test func recentTasksAreCappedAtEight() {
        let store = makeStore()
        (1...12).forEach { store.add(makeSession("task \($0)")) }
        #expect(store.recentTasks.count == 8)
        #expect(store.recentTasks.first == "task 12")
    }
}

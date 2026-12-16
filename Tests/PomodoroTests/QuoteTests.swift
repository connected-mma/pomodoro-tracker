import AppKit
import Testing
import Foundation
@testable import Pomodoro

@Suite("Quotes – content")
struct QuoteContentTests {
    @Test func thereIsPlentyToChooseFrom() {
        #expect(Quotes.focus.count >= 30)
        #expect(Quotes.rest.count >= 10)
    }

    @Test func noQuoteIsBlankOrTooLongForTheTimerScreen() {
        for quote in Quotes.focus + Quotes.rest {
            #expect(!quote.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(quote.text.count <= 90, "Too long for three lines: \(quote.text)")
        }
    }

    @Test func authorsAreEitherAbsentOrReal() {
        for quote in Quotes.focus + Quotes.rest {
            if let author = quote.author {
                #expect(!author.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        #expect(Quotes.focus.contains { $0.author != nil })
    }

    @Test func quotesAreUniqueWithinAndAcrossPools() {
        let all = (Quotes.focus + Quotes.rest).map(\.text)
        #expect(Set(all).count == all.count)
    }

    @Test func poolsMatchTheirKind() {
        #expect(Quotes.pool(for: .focus) == Quotes.focus)
        #expect(Quotes.pool(for: .rest) == Quotes.rest)
    }

    @Test func everyQuoteFitsTheLineLimitAtTheDisplayedSize() {
        let base = NSFont.preferredFont(forTextStyle: .title3)
        let font = NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        for quote in Quotes.focus + Quotes.rest {
            let text = NSAttributedString(string: "“\(quote.text)”", attributes: [.font: font])
            let box = text.boundingRect(with: NSSize(width: QuoteStyle.maxWidth, height: .greatestFiniteMagnitude),
                                        options: [.usesLineFragmentOrigin])
            let lines = Int((box.height / lineHeight).rounded())
            #expect(lines <= QuoteStyle.maxLines, "\(lines) lines: \(quote.text)")
        }
    }

    @Test func mostQuotesFitInTwoLines() {
        let base = NSFont.preferredFont(forTextStyle: .title3)
        let font = NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let twoLine = (Quotes.focus + Quotes.rest).filter { quote in
            let text = NSAttributedString(string: "“\(quote.text)”", attributes: [.font: font])
            let box = text.boundingRect(with: NSSize(width: QuoteStyle.maxWidth, height: .greatestFiniteMagnitude),
                                        options: [.usesLineFragmentOrigin])
            return Int((box.height / lineHeight).rounded()) <= 2
        }
        #expect(Double(twoLine.count) / Double(Quotes.focus.count + Quotes.rest.count) > 0.9)
    }

    @Test func textsEndWithPunctuation() {
        for quote in Quotes.focus + Quotes.rest {
            #expect(".!?".contains(quote.text.last!), "Missing end punctuation: \(quote.text)")
        }
    }
}

@Suite("QuoteDeck")
struct QuoteDeckTests {
    private func draw(_ count: Int, from deck: inout QuoteDeck) -> [Quote] {
        (0..<count).map { _ in deck.next() }
    }

    @Test func dealsEveryQuoteOnceBeforeRepeating() {
        var deck = QuoteDeck(quotes: Quotes.focus, using: SeededGenerator(seed: 1))
        let round = draw(Quotes.focus.count, from: &deck)
        #expect(Set(round.map(\.text)).count == Quotes.focus.count)
    }

    @Test func everyRoundIsACompleteShuffle() {
        var deck = QuoteDeck(quotes: Quotes.rest, using: SeededGenerator(seed: 7))
        for _ in 0..<5 {
            let round = draw(Quotes.rest.count, from: &deck)
            #expect(Set(round.map(\.text)) == Set(Quotes.rest.map(\.text)))
        }
    }

    @Test func neverRepeatsBackToBackEvenAcrossRounds() {
        for seed in 0..<40 {
            var deck = QuoteDeck(quotes: Quotes.rest, using: SeededGenerator(seed: UInt64(seed)))
            let drawn = draw(Quotes.rest.count * 6, from: &deck)
            for (a, b) in zip(drawn, drawn.dropFirst()) {
                #expect(a != b, "Back-to-back repeat with seed \(seed)")
            }
        }
    }

    @Test func orderDiffersFromTheListOrderAndBetweenSeeds() {
        var a = QuoteDeck(quotes: Quotes.focus, using: SeededGenerator(seed: 1))
        var b = QuoteDeck(quotes: Quotes.focus, using: SeededGenerator(seed: 2))
        let first = draw(Quotes.focus.count, from: &a)
        let second = draw(Quotes.focus.count, from: &b)
        #expect(first != Quotes.focus)
        #expect(first != second)
    }

    @Test func sameSeedGivesTheSameOrder() {
        var a = QuoteDeck(quotes: Quotes.focus, using: SeededGenerator(seed: 99))
        var b = QuoteDeck(quotes: Quotes.focus, using: SeededGenerator(seed: 99))
        #expect(draw(40, from: &a) == draw(40, from: &b))
    }

    @Test func aSingleQuoteDeckSimplyRepeats() {
        var deck = QuoteDeck(quotes: [Quote("Only one.")], using: SeededGenerator(seed: 3))
        #expect(draw(4, from: &deck).allSatisfy { $0.text == "Only one." })
    }

    @Test func twoQuoteDeckAlternates() {
        var deck = QuoteDeck(quotes: [Quote("A."), Quote("B.")], using: SeededGenerator(seed: 5))
        let drawn = draw(10, from: &deck)
        for (x, y) in zip(drawn, drawn.dropFirst()) { #expect(x != y) }
    }

    @Test func theSystemRandomDeckAlsoNeverRepeatsBackToBack() {
        var deck = QuoteDeck(quotes: Quotes.focus)
        let drawn = draw(Quotes.focus.count * 4, from: &deck)
        for (a, b) in zip(drawn, drawn.dropFirst()) { #expect(a != b) }
    }

    @Test func appDecksKeepFocusAndRestSeparate() {
        let decks = QuoteDecks(generator: SeededGenerator(seed: 11))
        for _ in 0..<60 {
            #expect(Quotes.focus.contains(decks.next(.focus)))
            #expect(Quotes.rest.contains(decks.next(.rest)))
        }
    }
}

@Suite("Quote setting")
struct QuoteSettingTests {
    @Test func defaultsToOnAndPersists() {
        let (s, defaults, _) = makeSettings()
        #expect(s.showQuotes == true)
        s.showQuotes = false
        #expect(Settings(defaults: defaults).showQuotes == false)
    }
}

@MainActor
@Suite("Engine – quotes")
struct EngineQuoteTests {
    /// Hands out numbered quotes so tests can see exactly when the engine asks for one.
    private final class Counter {
        var calls: [QuoteKind] = []
        lazy var source: QuoteSource = { [unowned self] kind in
            calls.append(kind)
            return Quote("\(kind == .focus ? "focus" : "rest") \(calls.count)")
        }
    }

    @Test func startsWithAFocusQuote() {
        let h = Harness()
        #expect(Quotes.focus.contains(h.engine.quote))
    }

    @Test func usesTheInjectedSource() {
        let counter = Counter()
        let h = Harness(quotes: counter.source)
        #expect(h.engine.quote == Quote("focus 1"))
    }

    @Test func aNewQuoteAppearsWhenTheFocusSessionEnds() {
        let counter = Counter()
        let h = Harness(quotes: counter.source)
        h.completeWorkSession()
        #expect(h.engine.quote == Quote("rest 2"))
    }

    @Test func breaksUseRestQuotesAndFocusUsesFocusQuotes() {
        let counter = Counter()
        let h = Harness(quotes: counter.source)
        h.completeWorkSession()
        h.completeBreak()
        #expect(counter.calls == [.focus, .rest, .focus])
        #expect(h.engine.quote == Quote("focus 3"))
    }

    @Test func skippingChangesThePhaseAndTheQuote() {
        let counter = Counter()
        let h = Harness(quotes: counter.source)
        h.engine.skip()
        #expect(counter.calls == [.focus, .rest])
        h.engine.skip()
        #expect(counter.calls == [.focus, .rest, .focus])
    }

    @Test func theQuoteStaysPutWhileTheTimerRuns() {
        let counter = Counter()
        let h = Harness(quotes: counter.source)
        let before = h.engine.quote
        h.engine.start()
        h.elapse(60)
        h.engine.pause()
        h.engine.start()
        h.engine.extend()
        h.elapse(60)
        #expect(h.engine.quote == before)
        #expect(counter.calls.count == 1)
    }

    @Test func resetDoesNotChangeTheQuote() {
        let counter = Counter()
        let h = Harness(quotes: counter.source)
        h.engine.start(); h.elapse(60); h.engine.reset()
        #expect(counter.calls.count == 1)
    }

    @Test func refreshGivesAnotherQuoteForTheCurrentPhase() {
        let counter = Counter()
        let h = Harness(quotes: counter.source)
        h.engine.refreshQuote()
        #expect(h.engine.quote == Quote("focus 2"))
        h.completeWorkSession()
        h.engine.refreshQuote()
        #expect(counter.calls.last == .rest)
    }

    @Test func realQuotesNeverRepeatBackToBackAcrossManySessions() {
        let h = Harness()
        var seen: [Quote] = [h.engine.quote]
        for i in 0..<12 {
            h.completeWorkSession()
            seen.append(h.engine.quote)           // break quote
            h.completeBreak()
            seen.append(h.engine.quote)           // next focus quote
            if i % 4 == 3 { h.engine.refreshQuote(); seen.append(h.engine.quote) }
        }
        for (a, b) in zip(seen, seen.dropFirst()) { #expect(a != b) }
        let focusQuotes = seen.filter { Quotes.focus.contains($0) }
        #expect(Set(focusQuotes.map(\.text)).count >= 8)
    }

    @Test func quotesCanBeSwitchedOffWithoutAffectingTheEngine() {
        let h = Harness { $0.showQuotes = false }
        h.completeWorkSession()
        #expect(h.engine.phase == .shortBreak)
        #expect(h.store.sessions.count == 1)
    }
}

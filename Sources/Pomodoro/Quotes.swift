import Foundation

struct Quote: Equatable {
    let text: String
    let author: String?

    init(_ text: String, by author: String? = nil) {
        self.text = text
        self.author = author
    }
}

enum QuoteKind {
    case focus
    case rest
}

enum Quotes {
    static let focus: [Quote] = [
        Quote("Start before you feel ready."),
        Quote("One focused session at a time."),
        Quote("Small steps, taken daily, move mountains."),
        Quote("Progress, not perfection."),
        Quote("Do the next right thing, then the one after."),
        Quote("You don't need more time, you need more focus."),
        Quote("Today's effort is tomorrow's ease."),
        Quote("Quiet the noise. Do the work."),
        Quote("Done is better than perfect."),
        Quote("Focus is a muscle. This is the workout."),
        Quote("Twenty-five minutes. Nothing else matters right now."),
        Quote("Momentum begins with a single task."),
        Quote("Your future self will thank you for this session."),
        Quote("Deep work, deep results."),
        Quote("Don't break the chain."),
        Quote("Make this session count."),
        Quote("Consistency beats intensity."),
        Quote("Begin where you are. Use what you have."),
        Quote("Every expert was once a beginner who kept showing up."),
        Quote("The best time to start was earlier. The next best time is now."),
        Quote("Be where your hands are."),
        Quote("Finish what is in front of you."),
        Quote("Discipline is choosing what you want most over what you want now."),
        Quote("One task. One timer. Go."),
        Quote("You are one session closer than you were an hour ago."),
        Quote("Boring and consistent wins."),
        Quote("Distractions can wait. Your goals can't."),
        Quote("Tiny progress is still progress."),
        Quote("Work with intention."),
        Quote("Well begun is half done."),
        Quote("The journey of a thousand miles begins with a single step.", by: "Lao Tzu"),
        Quote("It is not that we have a short time to live, but that we waste a lot of it.", by: "Seneca"),
        Quote("Lost time is never found again.", by: "Benjamin Franklin"),
        Quote("We are what we repeatedly do. Excellence, then, is not an act, but a habit.", by: "Will Durant"),
    ]

    static let rest: [Quote] = [
        Quote("Rest is part of the work."),
        Quote("Breathe. You've earned this."),
        Quote("Recharge now, focus better later."),
        Quote("A rested mind is a sharper mind."),
        Quote("Slow down to speed up."),
        Quote("Pause on purpose."),
        Quote("You can't pour from an empty cup."),
        Quote("Rest is productive."),
        Quote("Let your mind wander for a few minutes."),
        Quote("Good work needs good breaks."),
        Quote("Take a breath. The next session will be fresh."),
        Quote("Step away. Ideas arrive when you stop chasing them."),
    ]

    static func pool(for kind: QuoteKind) -> [Quote] {
        kind == .focus ? focus : rest
    }
}

/// Deals every quote once, in a random order, before reshuffling, and never repeats a quote back to back
/// (even across a reshuffle).
struct QuoteDeck {
    private let quotes: [Quote]
    private var queue: [Quote] = []
    private var last: Quote?
    private var generator: any RandomNumberGenerator

    init(quotes: [Quote], using generator: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        precondition(!quotes.isEmpty, "A QuoteDeck needs at least one quote")
        self.quotes = quotes
        self.generator = generator
    }

    mutating func next() -> Quote {
        if queue.isEmpty { reshuffle() }
        let quote = queue.removeFirst()
        last = quote
        return quote
    }

    private mutating func reshuffle() {
        queue = quotes.shuffled(using: &generator)
        // Avoid showing the quote that was just displayed as the first of the new round.
        if quotes.count > 1, queue.first == last {
            queue.swapAt(0, queue.count - 1)
        }
    }
}

typealias QuoteSource = (_ kind: QuoteKind) -> Quote

/// The app's quote source: separate decks for focus and rest, so quotes match the moment.
final class QuoteDecks {
    private var focus: QuoteDeck
    private var rest: QuoteDeck

    init(generator: @autoclosure () -> any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        focus = QuoteDeck(quotes: Quotes.focus, using: generator())
        rest = QuoteDeck(quotes: Quotes.rest, using: generator())
    }

    func next(_ kind: QuoteKind) -> Quote {
        kind == .focus ? focus.next() : rest.next()
    }
}

import Foundation

enum BreakSuggestions {
    static let short: [String] = [
        "Stand up and stretch your back and shoulders.",
        "Drink a glass of water.",
        "Look at something 20 feet away for 20 seconds.",
        "Take five slow, deep breaths.",
        "Roll your neck and shoulders gently.",
        "Walk around the room for a minute.",
        "Close your eyes and rest them for 30 seconds.",
        "Stretch your wrists and fingers.",
    ]

    static let long: [String] = [
        "Take a short walk outside.",
        "Have a healthy snack and some water.",
        "Step away from the screen and chat with someone.",
        "Do a few minutes of stretching.",
        "Tidy your desk and plan the next session.",
        "Get some fresh air by a window.",
    ]

    static func pool(for phase: Phase) -> [String] {
        phase == .longBreak ? long : short
    }

    /// Picks a suggestion for the break, never repeating `previous` back to back.
    /// `index` chooses among the candidates (it is reduced modulo their count) so tests can be deterministic.
    static func suggestion(for phase: Phase,
                           previous: String?,
                           index: (Int) -> Int = { Int.random(in: 0..<$0) }) -> String {
        let all = pool(for: phase)
        let candidates = all.filter { $0 != previous }
        let choices = candidates.isEmpty ? all : candidates
        return choices[abs(index(choices.count)) % choices.count]
    }
}

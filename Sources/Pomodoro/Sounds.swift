import AppKit

/// The macOS system sounds offered as end-of-session chimes. Raw values are the system sound names.
enum Chime: String, CaseIterable, Identifiable {
    case glass = "Glass", hero = "Hero", ping = "Ping", pop = "Pop", purr = "Purr",
         submarine = "Submarine", tink = "Tink", bottle = "Bottle", blow = "Blow",
         frog = "Frog", funk = "Funk", morse = "Morse", sosumi = "Sosumi", basso = "Basso"

    var id: String { rawValue }
    var displayName: String { rawValue }
    static let `default`: Chime = .glass

    /// The sound for reaching the daily goal. Always differs from the regular chime.
    static func celebration(avoiding regular: Chime) -> Chime {
        regular == .hero ? .glass : .hero
    }
}

enum SoundPlayer {
    @MainActor
    static func play(_ chime: Chime, volume: Double) {
        guard let sound = NSSound(named: chime.rawValue) else {
            NSSound.beep()
            return
        }
        sound.stop()
        sound.volume = Float(min(1, max(0, volume)))
        sound.play()
    }
}

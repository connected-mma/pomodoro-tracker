# Pomodoro Tracker

A native macOS Pomodoro timer and tracker (SwiftUI). It runs as a regular app with a Dock icon, a live countdown in the menu bar, task labels, history and stats.

## Features

- Focus/break timer with a long break after a configurable number of sessions
- Task labels (the last one is pre-filled), history, stats and streaks
- Daily goal (default 4 sessions, 0 = off) with a progress ring, a visible streak, and a message after each session ("2 down, 2 to go"); reaching the goal gets a special notification and chime
- Presets: Classic 25/5, Deep work 50/10, Sprint 15/3, or custom durations
- "+5 min" button (also ⌘E and a menu bar item) to extend a running or paused session; the extra time is saved with the session
- Choice of 14 system chimes with volume and preview; a different chime when you reach your daily goal
- A suggestion for what to do on each break (shown in the window and in the notification), never the same one twice in a row
- Stats: weekly summary vs last week (best day, most focused task), a 16-week heatmap, longest streak, best time of day, average sessions per active day
- Add sessions you forgot to track and edit existing ones from the History tab (with validation: 1–240 minutes, can't end in the future)
- A motivational quote on the Timer screen (focus quotes while working, calmer ones on breaks): the deck is shuffled so every quote appears before any repeats and the same one never shows twice in a row. Click it for another; turn off in Settings
- Menu bar countdown: click to start/pause, right-click for the menu
- Global shortcut ⌃⌥P to bring Pomodoro to the front from any app (it does not start the timer)
- Dock badge countdown, notifications and sound

## Install

Pomodoro is installed with [Homebrew](https://brew.sh). It needs **macOS 14 (Sonoma) or later** and runs on both **Apple Silicon and Intel** Macs.

```
brew install --cask connected-mma/pomodoro/pomodoro
```

That adds the tap, downloads the latest release, and puts **Pomodoro** in your Applications folder. The cask also clears the "downloaded from the internet" flag, so the app opens without a security prompt.

Open it from Spotlight (⌘Space, then type "Pomodoro") or Launchpad. The first time:

- Allow **notifications** when asked, so you get the end-of-session alerts.
- Turn on *Launch at login* in Settings if you want Pomodoro to start with your Mac.

### Update, uninstall

```
brew update && brew upgrade --cask pomodoro   # update to the newest release
brew uninstall --cask pomodoro                # remove the app
brew uninstall --cask --zap pomodoro          # remove the app plus its settings and history
```

### Troubleshooting

- **"There is already an App at /Applications/Pomodoro.app":** an older copy was installed some other way. Run `brew install --cask --force connected-mma/pomodoro/pomodoro` to replace it.
- **macOS says the app can't be verified:** this shouldn't happen with the Homebrew install, but if it does, run `xattr -dr com.apple.quarantine /Applications/Pomodoro.app` and open it again.
- **Homebrew says the tap isn't trusted** (newer Homebrew versions ask you to trust third-party taps): run `brew trust connected-mma/pomodoro`, then try again.
- **No 🍅 in the menu bar:** a crowded menu bar (especially next to the notch) can hide it. Quit another menu bar app, or hold ⌘ and drag icons to make room.
- **No notifications:** System Settings → Notifications → Pomodoro.
- **⌃⌥P doesn't respond:** another app may use the same shortcut. Turn ours off in Settings.
- **Where is my data?** Sessions are in `~/Library/Application Support/Pomodoro/sessions.json`; settings are in `com.local.pomodoro` preferences.

## Development

### Build and run locally

```
./build.sh            # builds Pomodoro.app for this Mac
open Pomodoro.app
```

This needs the Swift toolchain (Xcode or the Command Line Tools: `xcode-select --install`). It is for development; end users install with Homebrew. `./build.sh --universal` builds for Apple Silicon and Intel together.

### Publishing a release

Releases are distributed only through the Homebrew tap, [`homebrew-pomodoro`](https://github.com/connected-mma/homebrew-pomodoro).

1. Bump `CFBundleShortVersionString` in `Resources/Info.plist` and merge to `main`.
2. From an up-to-date, clean `main`, run:

   ```
   ./release.sh            # use --dry-run first to see what it will do
   ```

   It runs the tests, builds the universal `.dmg` with `./package.sh`, creates the GitHub release (`gh release create`) with checksums, and updates the cask in the tap with the new version and checksum. `./cask.sh <version> <sha256>` prints the cask on its own.

If only the cask needs fixing (for example after changing `cask.sh`), publish the corrected cask for the version that is already released, without building or releasing the app again:

```
./release.sh --cask-only
```

You need the GitHub CLI logged in (`gh auth login`) with push access to both repositories. After a release, `brew update && brew upgrade --cask pomodoro` picks it up.

## Tests

```
./test.sh
```

Prints a short summary; the full log is in `.build/test.log`. The tests use Swift Testing and never wait in real time (the timer engine takes an injectable clock, notifier and Dock badge).

| Area | File |
| --- | --- |
| Timer engine (phases, pause/resume, reset/skip, cycle, notifications, Dock badge) | `Tests/PomodoroTests/TimerEngineTests.swift` |
| Stats, streaks, chart data, duration formatting | `Tests/PomodoroTests/StatsTests.swift` |
| Session persistence and recent tasks | `Tests/PomodoroTests/StoreTests.swift` |
| Settings defaults and persistence, presets | `Tests/PomodoroTests/SettingsTests.swift` |
| Global hotkey (controller logic and the real Carbon registrar) | `Tests/PomodoroTests/HotKeyTests.swift` |
| Menu bar click behaviour | `Tests/PomodoroTests/StatusClickTests.swift` |
| Quotes: content, shuffle deck, engine integration | `Tests/PomodoroTests/QuoteTests.swift` |
| Homebrew cask generation and the release script (dry run only) | `Tests/PomodoroTests/HomebrewTests.swift` |
| Packaging: Info.plist, scripts and README install instructions | `Tests/PomodoroTests/PackagingTests.swift` |
| Window and timer layout sizing | `Tests/PomodoroTests/LayoutTests.swift` |
| Heatmap, weekly summary, insights, session editing, store ordering | `Tests/PomodoroTests/Phase4Tests.swift` |
| Chimes, break suggestions, extending a session | `Tests/PomodoroTests/Phase3Tests.swift` |
| Daily goal, completion messages, streak text, goal history, engine goal behaviour | `Tests/PomodoroTests/MotivationTests.swift` |

### Run tests automatically

- **Before every commit:** a pre-commit hook runs `./test.sh`. Enable it once per clone with `git config core.hooksPath .githooks`.
- **On GitHub:** `.github/workflows/test.yml` runs the tests and builds the app on every push to `main` and every pull request.

## Workflow

Each phase of work happens on its own branch, ships with its own tests, and is merged through a pull request once the tests pass.

1. Branch from `main`: `git checkout -b phase-N-name`
2. Write or update tests alongside the change
3. `./test.sh` must pass (the commit hook enforces this)
4. Open a PR; CI must be green before merging

## Notes

- SwiftUI's `@State` and `MenuBarExtra` don't work reliably with the Command Line Tools toolchain / this macOS version, so the UI uses `@StateObject` and an AppKit `NSStatusItem` instead.
- Skipping a focus session records the time you worked but does not count toward the long-break cycle. Resetting discards the session: nothing is added to history or stats.
- The global hotkey is a Carbon hotkey, so it needs no Accessibility permission. Everything that touches AppKit windows or the real keyboard is kept behind small protocols/functions so it can be unit-tested.

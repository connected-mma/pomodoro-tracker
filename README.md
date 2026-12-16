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

## Build and install

```
./build.sh                          # builds Pomodoro.app
cp -R Pomodoro.app /Applications/   # optional: install
```

Requires macOS 14+ and the Swift toolchain (Xcode or Command Line Tools). Full Xcode is not required.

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

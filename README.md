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

Pomodoro needs **macOS 14 (Sonoma) or later** and runs on both **Apple Silicon and Intel** Macs.

### Option 1: install the packaged app (easiest)

1. **Get the installer.** On the Mac that has this project, run `./package.sh`. It creates `dist/Pomodoro-<version>.dmg` (and a `.zip` with the same app). Copy the `.dmg` to the other Mac by AirDrop, a USB drive, a cloud drive, or `scp`.
   - Or download it without building: every push to `main` uploads the packages as a build artifact (GitHub → Actions → latest run → *Artifacts*), and releases can attach them (see [Publishing](#publishing-a-release)).
2. **Install.** Open the `.dmg` and drag **Pomodoro** onto the **Applications** folder.
3. **First launch.** The app is signed for local use but not notarized by Apple (that needs a paid developer account), so macOS blocks the first launch of a copy that was downloaded or AirDropped:
   - **macOS 15 Sequoia or later:** open Pomodoro, click *Done* on the warning, then go to **System Settings → Privacy & Security**, scroll down to *"Pomodoro" was blocked*, click **Open Anyway** and confirm.
   - **macOS 14 Sonoma:** right-click (or Control-click) Pomodoro in Applications, choose **Open**, then **Open** again.
   - **Or, in Terminal (any version):**
     ```
     xattr -dr com.apple.quarantine /Applications/Pomodoro.app
     ```
     then open it normally.

   You only do this once. Copies transferred without a download flag (USB drive, `scp`, or built on that Mac) open without a warning.
4. **Allow notifications** when asked, so you get the end-of-session alerts. Turn on *Launch at login* in Settings if you want Pomodoro to start with your Mac.

To check the file arrived intact, compare `shasum -a 256 Pomodoro-<version>.dmg` with the contents of the matching `.sha256` file.

### Option 2: install from the command line (no Xcode, no build)

`install-app.sh` installs the packaged app without opening a single window. Because nothing is "downloaded from the internet" by a browser, macOS shows **no security warning** this way. It checks the app's signature, quits any running copy, replaces the old version, and opens the new one. It installs to `/Applications` (or `~/Applications` if that isn't writable).

**From a file you copied over** (a `.dmg` or `.zip` made by `./package.sh`):

```
./install-app.sh ~/Downloads/Pomodoro-1.0.dmg
```

**Straight from the Mac that built it, over SSH** (turn on *Remote Login* in System Settings → General → Sharing on the other Mac first):

```
scp dist/Pomodoro-1.0.dmg other-mac.local:~/
ssh other-mac.local 'bash -s -- ~/Pomodoro-1.0.dmg' < install-app.sh
```

**From the latest GitHub release** (the other Mac needs the [GitHub CLI](https://cli.github.com): `brew install gh`, then `gh auth login`; the repository is private, so you need to be logged in with access to it):

```
bash <(gh api repos/connected-mma/pomodoro-tracker/contents/install-app.sh --jq .content | base64 --decode)
```

This downloads the newest `Pomodoro-*.dmg`, verifies its checksum, and installs it. It needs a published release (see [Publishing](#publishing-a-release)).

### Option 3: build from source on the other Mac

```
xcode-select --install     # once, if you don't have the developer tools
git clone https://github.com/connected-mma/pomodoro-tracker.git
cd pomodoro-tracker
./install.sh               # builds, copies to /Applications and opens it
```

The repository is private, so the other Mac needs access to it (install the GitHub CLI and run `gh auth login` first, or copy the project folder over instead of cloning). Full Xcode is not required, and an app built on the Mac itself opens without any security warning.

### Build without installing

```
./build.sh              # builds Pomodoro.app for this Mac
./build.sh --universal  # builds for Apple Silicon and Intel
```

### Publishing a release

```
./package.sh
gh release create v1.0 dist/Pomodoro-1.0.dmg dist/Pomodoro-1.0.zip dist/*.sha256 --title "Pomodoro 1.0" --notes "..."
```

The version comes from `CFBundleShortVersionString` in `Resources/Info.plist`.

### Updating, uninstalling and troubleshooting

- **Update:** install the new version over the old one. Your settings and history are kept.
- **Uninstall:** quit Pomodoro and drag it to the Trash. To remove its data too, delete `~/Library/Application Support/Pomodoro` and run `defaults delete com.local.pomodoro`.
- **"Pomodoro is damaged and can't be opened":** this is the same download flag; run the `xattr` command above.
- **No 🍅 in the menu bar:** a crowded menu bar (especially next to the notch) can hide it. Quit another menu bar app or hold ⌘ and drag icons to make room.
- **No notifications:** System Settings → Notifications → Pomodoro.
- **⌃⌥P doesn't respond:** another app may use the same shortcut. Turn ours off in Settings.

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

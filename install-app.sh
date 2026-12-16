#!/bin/bash
# Installs Pomodoro from the command line - no Xcode, no build.
#
#   ./install-app.sh                         download the latest GitHub release (needs the gh CLI, logged in)
#   ./install-app.sh path/to/Pomodoro.dmg    install from a packaged .dmg or .zip
#
# The script is self-contained, so it also works over ssh:
#   ssh other-mac 'bash -s -- ~/Pomodoro-1.0.dmg' < install-app.sh
#
# Environment: INSTALL_DIR (default /Applications, or ~/Applications if that isn't writable),
#              POMODORO_NO_OPEN=1 (don't launch afterwards).
set -euo pipefail

REPO="connected-mma/pomodoro-tracker"
SRC="${1:-}"
DEST="${INSTALL_DIR:-/Applications}"

fail() { echo "error: $*" >&2; exit 1; }

MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
[ "$MAJOR" -ge 14 ] || fail "Pomodoro needs macOS 14 (Sonoma) or later; this Mac has $(sw_vers -productVersion)."

if [ ! -d "$DEST" ] || [ ! -w "$DEST" ]; then
    if [ -n "${INSTALL_DIR:-}" ]; then
        mkdir -p "$DEST" 2>/dev/null || true
        [ -w "$DEST" ] || fail "$DEST is not writable."
    else
        DEST="$HOME/Applications"
        mkdir -p "$DEST"
        echo "/Applications is not writable; installing to $DEST instead."
    fi
fi

WORK="$(mktemp -d)"
MOUNT=""
cleanup() {
    [ -n "$MOUNT" ] && hdiutil detach -quiet "$MOUNT" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

if [ -z "$SRC" ]; then
    command -v gh >/dev/null 2>&1 || fail "No file given and the GitHub CLI is missing. Install it (brew install gh), run 'gh auth login', or pass the path to a Pomodoro .dmg or .zip."
    echo "Downloading the latest release..."
    gh release download --repo "$REPO" --pattern 'Pomodoro-*.dmg' --pattern 'Pomodoro-*.sha256' --dir "$WORK" \
        || fail "Could not download a release. Check 'gh auth status' and that a release has been published."
    SRC="$(ls "$WORK"/Pomodoro-*.dmg | head -1)"
    if [ -f "$SRC.sha256" ]; then
        (cd "$WORK" && shasum -a 256 -c "$(basename "$SRC").sha256" >/dev/null) || fail "Checksum mismatch for $SRC."
        echo "Checksum OK."
    fi
fi

[ -f "$SRC" ] || fail "File not found: $SRC"

case "$SRC" in
    *.dmg)
        MOUNT="$WORK/mnt"
        mkdir -p "$MOUNT"
        hdiutil attach -quiet -nobrowse -readonly -mountpoint "$MOUNT" "$SRC" || fail "Could not open $SRC."
        APP="$MOUNT/Pomodoro.app"
        ;;
    *.zip)
        ditto -x -k "$SRC" "$WORK/unzipped" || fail "Could not unzip $SRC."
        APP="$WORK/unzipped/Pomodoro.app"
        ;;
    *)
        fail "Unsupported file type (expected .dmg or .zip): $SRC"
        ;;
esac

[ -d "$APP" ] || fail "Pomodoro.app was not found inside $SRC."
codesign --verify --deep --strict "$APP" 2>/dev/null || fail "The app's signature is invalid; the download may be damaged."

TARGET="$DEST/Pomodoro.app"
if pgrep -f "$TARGET/Contents/MacOS/Pomodoro" >/dev/null 2>&1; then
    echo "Quitting the running Pomodoro..."
    pkill -f "$TARGET/Contents/MacOS/Pomodoro" || true
    sleep 1
fi

rm -rf "$TARGET"
ditto "$APP" "$TARGET"
xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true

echo "Installed $TARGET ($(lipo -archs "$TARGET/Contents/MacOS/Pomodoro"))"
if [ -z "${POMODORO_NO_OPEN:-}" ]; then
    open "$TARGET" || echo "Open it from Finder or Spotlight to start."
fi

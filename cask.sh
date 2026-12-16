#!/bin/bash
# Prints the Homebrew cask for a release.
#   ./cask.sh <version> <sha256-of-the-dmg>
set -euo pipefail

VERSION="${1:-}"
SHA="${2:-}"

fail() { echo "error: $*" >&2; exit 1; }

[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] || fail "version must look like 1.0 or 1.2.3 (got '$VERSION')"
[[ "$SHA" =~ ^[0-9a-f]{64}$ ]] || fail "sha256 must be 64 lowercase hex characters (got '$SHA')"

cd "$(dirname "$0")"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" Resources/Info.plist)"
MIN_MACOS="$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" Resources/Info.plist | cut -d. -f1)"
case "$MIN_MACOS" in
    13) CODENAME="ventura" ;;
    14) CODENAME="sonoma" ;;
    15) CODENAME="sequoia" ;;
    26) CODENAME="tahoe" ;;
    *) fail "no Homebrew macOS codename known for macOS $MIN_MACOS; update cask.sh" ;;
esac

cat <<CASK
cask "pomodoro" do
  version "$VERSION"
  sha256 "$SHA"

  url "https://github.com/connected-mma/pomodoro-tracker/releases/download/v#{version}/Pomodoro-#{version}.dmg"
  name "Pomodoro"
  desc "Pomodoro timer and tracker with menu bar countdown, goals and stats"
  homepage "https://github.com/connected-mma/pomodoro-tracker"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :$CODENAME"

  app "Pomodoro.app"

  # The app is signed ad hoc rather than notarized, so clear the download flag
  # and let it open without a Gatekeeper prompt.
  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/Pomodoro.app"]
  end

  zap trash: [
    "~/Library/Application Support/Pomodoro",
    "~/Library/Preferences/$BUNDLE_ID.plist",
  ]
end
CASK

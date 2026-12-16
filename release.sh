#!/bin/bash
# Publishes a release: tests, packages, creates the GitHub release and updates the Homebrew tap.
#   ./release.sh            run it from a clean, up-to-date main branch
#   ./release.sh --dry-run  show what would happen without changing anything
# The version comes from CFBundleShortVersionString in Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")"

REPO="connected-mma/pomodoro-tracker"
TAP="connected-mma/homebrew-pomodoro"
DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

fail() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "==> $*"; }

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)"
TAG="v$VERSION"
DMG="dist/Pomodoro-$VERSION.dmg"

if [ "$DRY_RUN" -eq 1 ]; then
    echo "Dry run: nothing will be changed."
    echo "Would release $TAG of $REPO and update the cask in $TAP."
    echo "Would run:  ./test.sh && ./package.sh"
    echo "Would run:  gh release create $TAG $DMG dist/Pomodoro-$VERSION.zip dist/*.sha256"
    echo "Would run:  ./cask.sh $VERSION <sha256 of $DMG>  ->  Casks/pomodoro.rb in $TAP"
    echo "Users would then install with:  brew install --cask ${TAP/homebrew-/}/pomodoro"
    exit 0
fi

step "Checking the repository state"
command -v gh >/dev/null || fail "the GitHub CLI (gh) is required"
gh auth status >/dev/null 2>&1 || fail "run 'gh auth login' first"
[ "$(git branch --show-current)" = "main" ] || fail "releases are made from the main branch"
[ -z "$(git status --porcelain)" ] || fail "the working tree has uncommitted changes"
git fetch -q origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "local main is not up to date with origin/main"
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
    fail "release $TAG already exists; bump the version in Resources/Info.plist first"
fi

step "Running the tests"
./test.sh

step "Packaging $TAG"
./package.sh
[ -f "$DMG" ] || fail "$DMG was not created"
SHA="$(shasum -a 256 "$DMG" | cut -d' ' -f1)"

step "Creating the GitHub release"
gh release create "$TAG" "$DMG" "dist/Pomodoro-$VERSION.zip" dist/*.sha256 \
    --repo "$REPO" --title "Pomodoro $VERSION" --generate-notes

step "Updating the Homebrew tap"
TAP_DIR="$(mktemp -d)"
trap 'rm -rf "$TAP_DIR"' EXIT
gh repo clone "$TAP" "$TAP_DIR" -- -q
mkdir -p "$TAP_DIR/Casks"
./cask.sh "$VERSION" "$SHA" > "$TAP_DIR/Casks/pomodoro.rb"
(
    cd "$TAP_DIR"
    git add Casks/pomodoro.rb
    if git diff --cached --quiet; then
        echo "The cask is already up to date."
    else
        git commit -q -m "pomodoro $VERSION"
        git push -q origin HEAD
    fi
)

echo
echo "Released $TAG. Install or upgrade with:"
echo "    brew install --cask ${TAP/homebrew-/}/pomodoro"
echo "    brew upgrade --cask pomodoro"

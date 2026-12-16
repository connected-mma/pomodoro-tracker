#!/bin/bash
# Publishes a release: tests, packages, creates the GitHub release and updates the Homebrew tap.
#   ./release.sh            run it from a clean, up-to-date main branch
#   ./release.sh --dry-run  show what would happen without changing anything
#   ./release.sh --cask-only  re-publish just the cask for the already released version
#                             (for fixes to cask.sh; does not build or release the app)
# The version comes from CFBundleShortVersionString in Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")"

REPO="connected-mma/pomodoro-tracker"
TAP="connected-mma/homebrew-pomodoro"
DRY_RUN=0
CASK_ONLY=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --cask-only) CASK_ONLY=1 ;;
        *) echo "error: unknown option $arg" >&2; exit 1 ;;
    esac
done

fail() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "==> $*"; }

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)"
TAG="v$VERSION"
DMG="dist/Pomodoro-$VERSION.dmg"

update_tap() {
    local sha="$1"
    TAP_DIR="$(mktemp -d)"
    trap 'rm -rf "$TAP_DIR"' EXIT
    gh repo clone "$TAP" "$TAP_DIR" -- -q
    mkdir -p "$TAP_DIR/Casks"
    ./cask.sh "$VERSION" "$sha" > "$TAP_DIR/Casks/pomodoro.rb"
    (
        cd "$TAP_DIR"
        git config --local --add credential.helper ''
        git config --local --add credential.helper '!gh auth git-credential'
        git add Casks/pomodoro.rb
        if git diff --cached --quiet; then
            echo "The cask is already up to date."
        else
            git commit -q -m "pomodoro $VERSION"
            git push -q origin HEAD
        fi
    )
}

check_repo_state() {
    command -v gh >/dev/null || fail "the GitHub CLI (gh) is required"
    gh auth status >/dev/null 2>&1 || fail "run 'gh auth login' first"
    [ "$(git branch --show-current)" = "main" ] || fail "releases are made from the main branch"
    [ -z "$(git status --porcelain)" ] || fail "the working tree has uncommitted changes"
    git fetch -q origin main
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "local main is not up to date with origin/main"
}

if [ "$DRY_RUN" -eq 1 ] && [ "$CASK_ONLY" -eq 1 ]; then
    echo "Dry run: nothing will be changed."
    echo "Cask only: would regenerate the cask for the existing release $TAG and push it to $TAP."
    echo "Would run:  ./cask.sh $VERSION <sha256 from the $TAG release's .dmg.sha256 asset>"
    exit 0
fi

if [ "$CASK_ONLY" -eq 1 ]; then
    step "Checking the repository state"
    check_repo_state
    gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1 || fail "release $TAG does not exist; run ./release.sh without --cask-only"
    step "Reading the published checksum"
    SHA="$(gh release download "$TAG" --repo "$REPO" --pattern "Pomodoro-$VERSION.dmg.sha256" -O - | cut -d' ' -f1)"
    [[ "$SHA" =~ ^[0-9a-f]{64}$ ]] || fail "could not read the checksum from the $TAG release"
    step "Updating the Homebrew tap"
    update_tap "$SHA"
    echo
    echo "Cask for $TAG updated. Try:  brew update && brew reinstall --cask pomodoro"
    exit 0
fi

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
check_repo_state
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
    fail "release $TAG already exists; bump the version in Resources/Info.plist first (or use --cask-only to fix just the cask)"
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
update_tap "$SHA"

echo
echo "Released $TAG. Install or upgrade with:"
echo "    brew install --cask ${TAP/homebrew-/}/pomodoro"
echo "    brew upgrade --cask pomodoro"

#!/bin/bash
# Builds a universal (Apple Silicon + Intel) Pomodoro.app and packages it for another Mac:
#   dist/Pomodoro-<version>.dmg   drag-to-Applications disk image
#   dist/Pomodoro-<version>.zip   the same app, zipped
#   dist/*.sha256                 checksums
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)"
NAME="Pomodoro-$VERSION"

./build.sh --universal
codesign --verify --deep --strict Pomodoro.app

rm -rf dist
mkdir -p dist

ditto -c -k --keepParent Pomodoro.app "dist/$NAME.zip"

STAGING="$(mktemp -d)"
cp -R Pomodoro.app "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -quiet -volname "Pomodoro" -srcfolder "$STAGING" -ov -format UDZO "dist/$NAME.dmg"
rm -rf "$STAGING"

(cd dist && shasum -a 256 "$NAME.dmg" > "$NAME.dmg.sha256" && shasum -a 256 "$NAME.zip" > "$NAME.zip.sha256")

echo
echo "Packaged for distribution:"
ls -lh dist | tail -n +2

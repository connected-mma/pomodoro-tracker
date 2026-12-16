#!/bin/bash
# Builds Pomodoro.app. Pass --universal to include both Apple Silicon and Intel code.
set -euo pipefail
cd "$(dirname "$0")"

ARCH_FLAGS=()
if [ "${1:-}" = "--universal" ]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/Pomodoro"

APP="Pomodoro.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Pomodoro"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --deep --sign - "$APP"

echo "Built $(pwd)/$APP ($(lipo -archs "$APP/Contents/MacOS/Pomodoro"))"
echo "Run with: open $APP"

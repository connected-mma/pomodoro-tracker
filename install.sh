#!/bin/bash
# Builds Pomodoro from source on this Mac and installs it in /Applications.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v swift >/dev/null 2>&1; then
    echo "The Swift toolchain is missing. Install the Xcode Command Line Tools first:"
    echo "    xcode-select --install"
    exit 1
fi

./build.sh

if pgrep -x Pomodoro >/dev/null; then
    echo "Quitting the running Pomodoro..."
    pkill -x Pomodoro || true
    sleep 1
fi

rm -rf /Applications/Pomodoro.app
cp -R Pomodoro.app /Applications/
echo "Installed to /Applications/Pomodoro.app"
open /Applications/Pomodoro.app

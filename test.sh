#!/bin/bash
# Run the full test suite. Prints a short summary; full output goes to .build/test.log
set -uo pipefail
cd "$(dirname "$0")"

# The Command Line Tools toolchain keeps the Swift Testing macro plugin in a folder
# the build doesn't always search, so pass it explicitly when it exists.
TOOLCHAIN="$(dirname "$(dirname "$(xcrun -f swift)")")"
PLUGINS="$TOOLCHAIN/lib/swift/host/plugins/testing"
EXTRA=()
if [ -d "$PLUGINS" ]; then
    EXTRA=(-Xswiftc -plugin-path -Xswiftc "$PLUGINS")
fi

mkdir -p .build
swift test ${EXTRA[@]+"${EXTRA[@]}"} "$@" > .build/test.log 2>&1
STATUS=$?

grep -E "^✘|error:|Test run with" .build/test.log | grep -v "^\s*\[" | cut -c1-240 | head -40
if [ $STATUS -eq 0 ]; then
    echo "TESTS PASSED"
else
    echo "TESTS FAILED (exit $STATUS) - see .build/test.log"
fi
exit $STATUS

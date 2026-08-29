#!/bin/zsh
set -euo pipefail

DEVELOPER_PATH="$(xcode-select -p)"
if [[ "$DEVELOPER_PATH" == "/Library/Developer/CommandLineTools" ]]; then
    echo "CalendarBar requires full Xcode. Run through make so DEVELOPER_DIR can select Xcode, or set DEVELOPER_DIR explicitly." >&2
    exit 1
fi

xcrun --find swiftc >/dev/null
xcrun --find codesign >/dev/null
xcodebuild -version
swift --version

XCODE_MAJOR="$(xcodebuild -version | awk 'NR == 1 { split($2, version, "."); print version[1] }')"
if (( XCODE_MAJOR < 26 )); then
    echo "CalendarBar requires Xcode 26 or newer; selected Xcode major version is $XCODE_MAJOR" >&2
    exit 1
fi

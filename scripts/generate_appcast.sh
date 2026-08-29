#!/bin/zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h}"
UPDATES_DIR="${1:-$ROOT_DIR/dist/updates}"
RELEASE_TAG="${RELEASE_TAG:?RELEASE_TAG is required}"
: "${SPARKLE_PRIVATE_KEY:?SPARKLE_PRIVATE_KEY is required}"

APPCAST_TOOL="$ROOT_DIR/.build/artifacts/sparkle/Sparkle/bin/generate_appcast"
if [[ ! -x "$APPCAST_TOOL" ]]; then
    echo "Resolve the Swift package before generating the appcast" >&2
    exit 1
fi

print -rn -- "$SPARKLE_PRIVATE_KEY" | "$APPCAST_TOOL" \
    --ed-key-file - \
    --download-url-prefix "https://github.com/Shibx12/Calendar/releases/download/$RELEASE_TAG/" \
    --maximum-versions 3 \
    "$UPDATES_DIR"

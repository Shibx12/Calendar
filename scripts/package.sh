#!/bin/zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h}"
APP_NAME="CalendarBar"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
SPARKLE_PUBLIC_KEY="${SPARKLE_PUBLIC_KEY:-__SPARKLE_PUBLIC_KEY__}"
CODE_SIGN_IDENTITY="${CODE_SIGN_IDENTITY:--}"
RELEASE_BUILD="${RELEASE_BUILD:-0}"

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode-beta.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer
fi

cd "$ROOT_DIR"
BUILD_FLAGS=(-c release --disable-sandbox -debug-info-format none)
swift build "${BUILD_FLAGS[@]}"
BIN_DIR="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Resources/CalendarBar.icns" "$APP_DIR/Contents/Resources/CalendarBar.icns"
cp -R "$ROOT_DIR/Sources/CalendarBar/Resources/en.lproj" "$APP_DIR/Contents/Resources/en.lproj"
cp -R "$ROOT_DIR/Sources/CalendarBar/Resources/zh-Hans.lproj" "$APP_DIR/Contents/Resources/zh-Hans.lproj"

if [[ -d "$BIN_DIR/Sparkle.framework" ]]; then
    mkdir -p "$APP_DIR/Contents/Frameworks"
    /usr/bin/ditto "$BIN_DIR/Sparkle.framework" "$APP_DIR/Contents/Frameworks/Sparkle.framework"
else
    echo "Sparkle.framework was not produced by SwiftPM" >&2
    exit 1
fi

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $SPARKLE_PUBLIC_KEY" "$APP_DIR/Contents/Info.plist"

if [[ "$RELEASE_BUILD" == "1" ]]; then
    if [[ "$CODE_SIGN_IDENTITY" == "-" || "$SPARKLE_PUBLIC_KEY" == "__SPARKLE_PUBLIC_KEY__" ]]; then
        echo "Release builds require CODE_SIGN_IDENTITY and SPARKLE_PUBLIC_KEY" >&2
        exit 1
    fi
    DECODED_KEY_LENGTH="$(print -rn -- "$SPARKLE_PUBLIC_KEY" | openssl base64 -d -A | wc -c | tr -d ' ')"
    if [[ "$DECODED_KEY_LENGTH" != "32" ]]; then
        echo "SPARKLE_PUBLIC_KEY must be a base64-encoded 32-byte EdDSA public key" >&2
        exit 1
    fi
fi

# Keep the release bundle lean by removing local symbols before signing.
/usr/bin/strip -x "$APP_DIR/Contents/MacOS/$APP_NAME"

SIGN_ARGS=(--force --deep --sign "$CODE_SIGN_IDENTITY")
if [[ "$CODE_SIGN_IDENTITY" != "-" ]]; then
    SIGN_ARGS+=(--options runtime --timestamp)
fi
codesign "${SIGN_ARGS[@]}" "$APP_DIR"
codesign --verify --deep --strict --verbose=2 "$APP_DIR"
echo "$APP_DIR"

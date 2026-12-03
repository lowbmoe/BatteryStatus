#!/bin/bash
# Builds build/BatteryStatus.app (release). Defaults to ad-hoc signing; set SIGN_IDENTITY
# (or put SIGN_IDENTITY / BUNDLE_ID in gitignored .env.local) to sign with a local dev cert.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${NO_LOCAL_ENV:-}" ] && [ -f .env.local ]; then
    while IFS='=' read -r k v || [ -n "$k" ]; do
        k="${k#"${k%%[![:space:]]*}"}"
        k="${k%"${k##*[![:space:]]}"}"
        [[ -z "$k" || "$k" == \#* ]] && continue
        v="${v#"${v%%[![:space:]]*}"}"
        v="${v%"${v##*[![:space:]]}"}"
        v="${v#\"}" ; v="${v%\"}"
        v="${v#\'}" ; v="${v%\'}"
        case "$k" in
            SIGN_IDENTITY) : "${SIGN_IDENTITY:=$v}" ;;
            BUNDLE_ID)     : "${BUNDLE_ID:=$v}" ;;
            TIMESTAMP)     : "${TIMESTAMP:=$v}" ;;
        esac
    done < .env.local
fi

CONFIG="${CONFIG:-release}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
APP="build/BatteryStatus.app"

if [ ! -f Resources/AppIcon.icns ]; then
    swift scripts/generate-icon.swift Resources/AppIcon.icns
fi

swift build -c "$CONFIG" --product BatteryStatus
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/BatteryStatus" "$APP/Contents/MacOS/BatteryStatus"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -n "${VERSION:-}" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION#v}" "$APP/Contents/Info.plist"
fi
if [ -n "${BUNDLE_ID:-}" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP/Contents/Info.plist"
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

SIGN_ARGS=(--force --sign "$SIGN_IDENTITY")
if [ "$SIGN_IDENTITY" != "-" ]; then
    SIGN_ARGS+=(--options runtime)
    if [ "${TIMESTAMP:-0}" = "1" ]; then
        SIGN_ARGS+=(--timestamp)
    else
        SIGN_ARGS+=(--timestamp=none)
    fi
fi
codesign "${SIGN_ARGS[@]}" "$APP"
codesign --verify --deep --strict "$APP"
touch "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true

if [ "$SIGN_IDENTITY" = "-" ]; then
    echo "Built $APP (ad-hoc signed)"
else
    echo "Built $APP (signed with local certificate)"
fi

#!/bin/sh
# Build Cappuccino.app, sign it with a stable Apple identity, install it to
# /Applications/Cappuccino.app (the only copy) and start it. A stable identity and a fixed path
# keep the Microphone and Accessibility grants across rebuilds. The app downloads
# its models itself (Settings > Models), pinned and checked against catalog.json.
#   CAPPUCCINO_SIGN_ID=<identity or SHA-1>  pick the identity (default: the
#                                           first "Apple Development" one)
set -eu
cd "$(dirname "$0")/.."

SIGN_ID="${CAPPUCCINO_SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')}"
[ -n "$SIGN_ID" ] || { echo "error: no Apple Development identity; set CAPPUCCINO_SIGN_ID" >&2; exit 1; }

swift build -c release --product Cappuccino
swift build -c release --product CappuccinoCLI
BIN="$(swift build -c release --show-bin-path)"

APP=".build/Cappuccino.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources/Helper"
cp "$BIN/Cappuccino" "$APP/Contents/MacOS/Cappuccino"
cp "$BIN/CappuccinoCLI" "$APP/Contents/Helpers/cappuccino"
cp Helper/voice.py Helper/pyproject.toml Helper/uv.lock "$APP/Contents/Resources/Helper/"
cp Resources/catalog.json "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Logo.svg Resources/MenuBarIcon.svg "$APP/Contents/Resources/"
swift Scripts/build_icon.swift Resources/Logo.svg "$APP/Contents/Resources/AppIcon.icns"
for bundle in "$BIN"/*.bundle; do
  [ -e "$bundle" ] && cp -R "$bundle" "$APP/Contents/Resources/"
done
codesign --force --options runtime --sign "$SIGN_ID" "$APP/Contents/Helpers/cappuccino"
codesign --force --options runtime --entitlements Resources/Cappuccino.entitlements --sign "$SIGN_ID" "$APP"
codesign --verify --strict "$APP"

pkill -x Cappuccino || true
while pgrep -x Cappuccino >/dev/null; do sleep 0.2; done
DEST="/Applications/Cappuccino.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
rm -rf "$DEST" "$HOME/Applications/Cappuccino.app"
ditto "$APP" "$DEST"
"$LSREGISTER" -u "$PWD/$APP" 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$HOME/.local/bin"
ln -sf "$DEST/Contents/Helpers/cappuccino" "$HOME/.local/bin/cappuccino"
/System/Library/CoreServices/pbs -update
open "$DEST" || { sleep 2; open "$DEST"; }
echo "installed $DEST, signed by: $SIGN_ID"

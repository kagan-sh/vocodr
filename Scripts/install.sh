#!/bin/sh
# Build Vocodr.app, sign it with a stable Apple identity, install it to
# /Applications/Vocodr.app (the only copy) and start it. A stable identity and a fixed path
# keep the Microphone and Accessibility grants across rebuilds. The app downloads
# its models itself (Settings > Models), pinned and checked against catalog.json.
#   VOCODR_SIGN_ID=<identity or SHA-1>  pick the identity (default: the
#                                           first "Apple Development" one)
set -eu
cd "$(dirname "$0")/.."

SIGN_ID="${VOCODR_SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')}"
[ -n "$SIGN_ID" ] || { echo "error: no Apple Development identity; set VOCODR_SIGN_ID" >&2; exit 1; }

swift build -c release --product Vocodr
swift build -c release --product VocodrCLI
BIN="$(swift build -c release --show-bin-path)"

APP=".build/Vocodr.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources/Helper"
cp "$BIN/Vocodr" "$APP/Contents/MacOS/Vocodr"
cp "$BIN/VocodrCLI" "$APP/Contents/Helpers/vocodr"
cp Helper/voice.py Helper/pyproject.toml Helper/uv.lock "$APP/Contents/Resources/Helper/"
cp Resources/catalog.json "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
swift Scripts/build_icon.swift Resources/Logo.svg "$APP/Contents/Resources/AppIcon.icns"
for bundle in "$BIN"/*.bundle; do
  [ -e "$bundle" ] && cp -R "$bundle" "$APP/Contents/Resources/"
done
codesign --force --options runtime --sign "$SIGN_ID" "$APP/Contents/Helpers/vocodr"
codesign --force --options runtime --entitlements Resources/Vocodr.entitlements --sign "$SIGN_ID" "$APP"
codesign --verify --strict "$APP"

pkill -x Vocodr || true
while pgrep -x Vocodr >/dev/null; do sleep 0.2; done
DEST="/Applications/Vocodr.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
rm -rf "$DEST" "$HOME/Applications/Vocodr.app"
ditto "$APP" "$DEST"
"$LSREGISTER" -u "$PWD/$APP" 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$HOME/.local/bin"
ln -sf "$DEST/Contents/Helpers/vocodr" "$HOME/.local/bin/vocodr"
/System/Library/CoreServices/pbs -update
open "$DEST" || { sleep 2; open "$DEST"; }
echo "installed $DEST, signed by: $SIGN_ID"

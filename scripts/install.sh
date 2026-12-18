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

APP=".build/Vocodr.app"
scripts/bundle.sh release "$SIGN_ID" "$APP"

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

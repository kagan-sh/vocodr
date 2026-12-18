#!/bin/sh
# Build Cappuccino.app, sign it with a stable Apple identity, install it to
# ~/Applications/Cappuccino.app, set up the voice and start it. A stable identity
# and a fixed path keep the Microphone and Accessibility grants across rebuilds.
# The voice: a uv env in Application Support/Cappuccino/helper, and Caramel-2
# (code and weights, 2.4 GB, pinned) in Application Support/Cappuccino/caramel-2.
#   CAPPUCCINO_SIGN_ID=<identity or SHA-1>  pick the identity (default: the
#                                           first "Apple Development" one)
set -eu
cd "$(dirname "$0")/.."

SIGN_ID="${CAPPUCCINO_SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')}"
[ -n "$SIGN_ID" ] || { echo "error: no Apple Development identity; set CAPPUCCINO_SIGN_ID" >&2; exit 1; }
command -v uv >/dev/null || { echo "error: uv is missing; brew install uv" >&2; exit 1; }

SUPPORT="$HOME/Library/Application Support/Cappuccino"
CARAMEL_REVISION=c9d3330b16626cbbf49339387c67386326aed792
mkdir -p "$SUPPORT"
UV_PROJECT_ENVIRONMENT="$SUPPORT/helper" uv sync --project Helper --frozen --quiet
"$SUPPORT/helper/bin/hf" download naklecha/caramel-2 --revision "$CARAMEL_REVISION" --quiet \
  --local-dir "$SUPPORT/caramel-2" caramel.py LICENSE NOTICE config.json tokenizer.json \
  model.safetensors vocoder.safetensors voices.safetensors >/dev/null

swift build -c release --product Cappuccino
swift build -c release --product CappuccinoCLI
BIN="$(swift build -c release --show-bin-path)"

APP=".build/Cappuccino.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
cp "$BIN/Cappuccino" "$APP/Contents/MacOS/Cappuccino"
cp "$BIN/CappuccinoCLI" "$APP/Contents/Helpers/cappuccino"
cp Helper/voice.py "$APP/Contents/Resources/voice.py"
cp Resources/Info.plist "$APP/Contents/Info.plist"
for bundle in "$BIN"/*.bundle; do
  [ -e "$bundle" ] && cp -R "$bundle" "$APP/Contents/Resources/"
done
codesign --force --options runtime --sign "$SIGN_ID" "$APP/Contents/Helpers/cappuccino"
codesign --force --options runtime --entitlements Resources/Cappuccino.entitlements --sign "$SIGN_ID" "$APP"
codesign --verify --strict "$APP"

pkill -x Cappuccino || true
DEST="$HOME/Applications/Cappuccino.app"
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$APP" "$DEST"
mkdir -p "$HOME/.local/bin"
ln -sf "$DEST/Contents/Helpers/cappuccino" "$HOME/.local/bin/cappuccino"
open "$DEST"
echo "installed $DEST, signed by: $SIGN_ID"

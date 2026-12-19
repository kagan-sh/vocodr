#!/bin/sh
# Build Vocodr.app at <app> and sign it: scripts/bundle.sh <debug|release> <identity> <app>.
# Identity "-" signs ad hoc (CI and the smoke test); install.sh passes a stable Apple identity.
set -eu
cd "$(dirname "$0")/.."
[ $# -eq 3 ] || { echo "usage: scripts/bundle.sh <debug|release> <identity> <app>" >&2; exit 2; }
config=$1
sign_id=$2
app=$3

swift build -c "$config" --product Vocodr
swift build -c "$config" --product VocodrCLI
bin="$(swift build -c "$config" --show-bin-path)"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources/Helper"
cp "$bin/Vocodr" "$app/Contents/MacOS/Vocodr"
cp "$bin/VocodrCLI" "$app/Contents/Helpers/vocodr"
cp Helper/voice.py Helper/pyproject.toml Helper/uv.lock "$app/Contents/Resources/Helper/"
cp Resources/catalog.json "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp LICENSE NOTICE "$app/Contents/Resources/"
fluid=.build/checkouts/FluidAudio
mkdir -p "$app/Contents/Resources/Licenses/FluidAudio"
cp -R "$fluid/LICENSE" "$fluid/ThirdPartyLicenses" "$app/Contents/Resources/Licenses/FluidAudio/"
swift scripts/build_icon.swift Resources/Logo.svg "$app/Contents/Resources/AppIcon.icns"
for bundle in "$bin"/*.bundle; do
  case $bundle in *Tests.bundle) continue ;; esac
  [ -e "$bundle" ] && cp -R "$bundle" "$app/Contents/Resources/"
done
codesign --force --options runtime --sign "$sign_id" "$app/Contents/Helpers/vocodr"
codesign --force --options runtime --entitlements Resources/Vocodr.entitlements --sign "$sign_id" "$app"
codesign --verify --strict "$app"

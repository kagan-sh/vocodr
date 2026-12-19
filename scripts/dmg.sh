#!/bin/sh
# Pack Vocodr.app into a styled macOS installer .dmg:
#   scripts/dmg.sh <Vocodr.app> <out.dmg> [sign-identity]
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"
[ $# -eq 2 ] || [ $# -eq 3 ] || { echo "usage: scripts/dmg.sh <Vocodr.app> <out.dmg> [sign-identity]" >&2; exit 2; }
app=$1
out=$2
sign_id=${3:-}

[ -d "$app" ] || { echo "dmg: app not found: $app" >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/tmp}/vocodr-dmg.XXXXXX")
device=""
cleanup() {
  if [ -n "$device" ]; then
    hdiutil detach "$device" -force >/dev/null 2>&1 || true
  fi
  rm -rf -- "${work:?}"
}
trap cleanup EXIT

stage="$work/stage"
mkdir -p "$stage/.background"
ditto "$app" "$stage/Vocodr.app"
ln -s /Applications "$stage/Applications"
if [ -f "$app/Contents/Resources/AppIcon.icns" ]; then
  cp "$app/Contents/Resources/AppIcon.icns" "$stage/.VolumeIcon.icns"
fi

# Render @1x and @2x from the SVG and merge into a Retina-aware TIFF for Finder.
swift scripts/build_icon.swift --png design/dmg-background.svg 660 400 "$work/bg.png"
swift scripts/build_icon.swift --png design/dmg-background.svg 1320 800 "$work/bg@2x.png"
tiffutil -cathidpicheck "$work/bg.png" "$work/bg@2x.png" -out "$stage/.background/background.tiff" >/dev/null

rw_dmg="$work/Vocodr-rw.dmg"
hdiutil create -volname "Vocodr" -srcfolder "$stage" -ov -format UDRW -fs HFS+ "$rw_dmg" >/dev/null

attach_plist="$work/attach.plist"
hdiutil attach -readwrite -noverify -noautoopen -plist "$rw_dmg" > "$attach_plist"
mount_info=$(python3 -I - "$attach_plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as f:
    entities = plistlib.load(f).get("system-entities", [])
entry = next((e for e in entities if "mount-point" in e), None)
if entry:
    print(f"{entry['dev-entry']}\t{entry['mount-point']}")
PY
)
tab=$(printf '\t')
device=${mount_info%%"$tab"*}
mount=${mount_info#*"$tab"}
[ -n "$mount" ] && [ -n "$device" ] && [ "$mount" != "$device" ] || { echo "dmg: failed to mount $rw_dmg" >&2; exit 1; }

if [ -f "$mount/.VolumeIcon.icns" ]; then
  SetFile -a C "$mount"
  SetFile -a V "$mount/.VolumeIcon.icns"
  chflags hidden "$mount/.VolumeIcon.icns"
fi
SetFile -a V "$mount/.background"
chflags hidden "$mount/.background"

vol_name=$(basename "$mount")
osascript - "$vol_name" <<'APPLESCRIPT'
on run argv
  set volName to item 1 of argv
  tell application "Finder"
    tell disk volName
      open
      set current view of container window to icon view
      set toolbar visible of container window to false
      set statusbar visible of container window to false
      set bounds of container window to {400, 120, 1060, 548}
      set viewOptions to icon view options of container window
      set arrangement of viewOptions to not arranged
      set icon size of viewOptions to 128
      set text size of viewOptions to 13
      set background picture of viewOptions to file ".background:background.tiff"
      set position of item "Vocodr.app" of container window to {170, 140}
      set position of item "Applications" of container window to {480, 140}
      try
        set position of item ".background" of container window to {330, 520}
      end try
      try
        set position of item ".VolumeIcon.icns" of container window to {330, 520}
      end try
      close
      open
      update without registering applications
      delay 2
      close
    end tell
  end tell
end run
APPLESCRIPT

chmod -Rf go-w "$mount" 2>/dev/null || true
rm -rf "$mount/.fseventsd" 2>/dev/null || true
sync

tries=0
while ! hdiutil detach "$device" >/dev/null 2>&1; do
  tries=$((tries + 1))
  [ "$tries" -lt 10 ] || { hdiutil detach "$device" -force >/dev/null; break; }
  sleep 1
done
device=""

mkdir -p "$(dirname "$out")"
rm -f "$out"
hdiutil convert "$rw_dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$out" >/dev/null

if [ -n "$sign_id" ] && [ "$sign_id" != "-" ]; then
  codesign --force --timestamp --sign "$sign_id" "$out"
  codesign --verify --verbose "$out"
fi
echo "dmg: wrote $out"

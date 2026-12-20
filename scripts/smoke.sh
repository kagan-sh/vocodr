#!/bin/sh
# End to end: build Vocodr.app (debug, signed ad hoc), start it with its own bundle id and an empty
# data folder beside any installed Vocodr, and drive it through the real socket with the bundled CLI.
# Needs no models and no permissions: with no voice on disk, `say` must be refused with the reason.
# On first launch the app starts fetching the hearing model into the empty folder; the run deletes it.
set -eu
cd "$(dirname "$0")/.."

id=sh.kagan.vocodr.smoke
work=$(mktemp -d /tmp/vocodr-smoke.XXXXXX)
app="$work/Vocodr.app"
data="$work/data"
pid=
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
finish() {
  rc=$?
  if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  "$lsregister" -u "$app" 2>/dev/null || true
  defaults delete "$id" 2>/dev/null || true
  rm -rf -- "${work:?}"
  exit "$rc"
}
trap finish EXIT
fail() { echo "smoke: $*" >&2; exit 1; }

scripts/bundle.sh debug - "$app" >"$work/build.log" 2>&1 || { cat "$work/build.log" >&2; fail "the build failed"; }
plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
codesign --force --entitlements Resources/Vocodr.entitlements --sign - "$app" 2>/dev/null

mkdir -p "$data"
VOCODR_DATA_DIR="$data" "$app/Contents/MacOS/Vocodr" >"$work/app.log" 2>&1 &
pid=$!
vocodr() { VOCODR_DATA_DIR="$data" "$app/Contents/Helpers/vocodr" "$@"; }

tries=0
until [ -S "$data/vocodr.sock" ]; do
  tries=$((tries + 1))
  [ "$tries" -le 100 ] || { cat "$work/app.log" >&2; fail "the app made no socket in 20 s"; }
  kill -0 "$pid" 2>/dev/null || { cat "$work/app.log" >&2; fail "the app quit at launch"; }
  sleep 0.2
done

tries=0
while status=$(vocodr status) && printf '%s' "$status" | grep -q '"state":"loading"'; do
  tries=$((tries + 1))
  [ "$tries" -le 50 ] || fail "the voice is still loading after 10 s: $status"
  sleep 0.2
done
[ "$status" = '{"queued":0,"state":"failed","voice":"none"}' ] || fail "unexpected status: $status"

if out=$(vocodr say "Smoke test." 2>&1); then fail "say was accepted with no voice on disk"; fi
case $out in *"No voice can speak"*) ;; *) fail "say was refused for another reason: $out" ;; esac
vocodr stop || fail "stop failed"
vocodr skill | grep -q 'vocodr say' || fail "skill printed no guidance"
vocodr dict add "vocoder, vocal" "Vocodr" || fail "dict add failed"
vocodr dict list | grep -q '^vocoder, vocal -> Vocodr$' || fail "dict list missed added entry"
vocodr dict remove "Vocodr" || fail "dict remove failed"
[ -z "$(vocodr dict list)" ] || fail "dict list not empty after remove"
kill -0 "$pid" 2>/dev/null || fail "the app quit during the run"
echo "smoke: the app answered status, say, stop, dict and skill through its socket"

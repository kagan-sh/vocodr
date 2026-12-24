#!/bin/sh
# End to end: build Vocodr.app (debug, signed ad hoc), start it headless with its own bundle id and
# an empty data folder beside any installed Vocodr, and drive it through the real socket.
set -eu
cd "$(dirname "$0")/.."

id=sh.kagan.vocodr.smoke
work=$(mktemp -d /tmp/vocodr-smoke.XXXXXX)
app="$work/Vocodr.app"
data="$work/data"
pid=
suite="vocodr.headless.smoke.$$"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
finish() {
  rc=$?
  if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  "$lsregister" -u "$app" 2>/dev/null || true
  defaults delete "$id" 2>/dev/null || true
  defaults delete "$suite" 2>/dev/null || true
  rm -rf -- "${work:?}"
  exit "$rc"
}
trap finish EXIT
fail() { echo "smoke: $*" >&2; exit 1; }

scripts/bundle.sh debug - "$app" >"$work/build.log" 2>&1 || { cat "$work/build.log" >&2; fail "the build failed"; }
plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
codesign --force --entitlements Resources/Vocodr.entitlements --sign - "$app" 2>/dev/null

mkdir -p "$data"
VOCODR_DATA_DIR="$data" \
  VOCODR_HEADLESS="$data/control.sock" \
  VOCODR_HEADLESS_SUITE="$suite" \
  VOCODR_CATALOG="$app/Contents/Resources/catalog.json" \
  "$app/Contents/MacOS/Vocodr" >"$work/app.log" 2>&1 &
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
[ "$status" = '{"queued":0,"state":"ready","voice":"caramel-2-male"}' ] || fail "unexpected status: $status"

vocodr say "Smoke test." || fail "say failed"
status=$(vocodr status)
printf '%s' "$status" | grep -q '"state":"speaking"' || fail "say was not speaking: $status"
vocodr stop || fail "stop failed"
vocodr skill | grep -q 'vocodr say' || fail "skill printed no guidance"
vocodr dict add "vocoder, vocal" "Vocodr" || fail "dict add failed"
vocodr dict list | grep -q '^vocoder, vocal -> Vocodr$' || fail "dict list missed added entry"
vocodr dict remove "Vocodr" || fail "dict remove failed"
[ -z "$(vocodr dict list)" ] || fail "dict list not empty after remove"
if [ -d "$data/models" ] && [ -n "$(find "$data/models" -type f)" ]; then fail "the headless app wrote model files"; fi
kill -0 "$pid" 2>/dev/null || fail "the app quit during the run"
echo "smoke: the headless app answered status, say, stop, dict and skill through its socket"

#!/bin/sh
# Refuses a binary that still carries the debug-only headless test mode. --self-test checks that the
# debug build is refused, so the guard itself can fail.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"
if [ "${1:-}" = "--self-test" ]; then
  debug="$(swift build --show-bin-path)/Vocodr"
  if scripts/headless-check.sh "$debug" >/dev/null 2>&1; then
    echo "headless-check: the debug binary was accepted; the guard is broken" >&2
    exit 1
  fi
  cli="$(swift build --show-bin-path)/VocodrCLI"
  scripts/headless-check.sh "$cli" >/dev/null
  echo "headless-check: the debug binary is refused and a clean binary is accepted"
  exit 0
fi
binary=${1:?usage: scripts/headless-check.sh <binary> | --self-test}
[ -f "$binary" ] || { echo "headless-check: no binary at $binary" >&2; exit 2; }
if nm -U "$binary" 2>/dev/null | grep -Eq 'Headless|ScriptedSpeechEngine|RecordedSpeech|ScriptedHotkey'; then
  echo "headless-check: headless symbols found in $binary" >&2
  exit 1
fi
if strings "$binary" | grep -Eq 'VOCODR_HEADLESS|VOCODR_HEADLESS_SUITE|HeadlessControl|HeadlessPanel'; then
  echo "headless-check: headless strings found in $binary" >&2
  exit 1
fi
echo "headless-check: no headless code in $binary"

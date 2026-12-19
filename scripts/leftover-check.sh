#!/bin/sh
# Refuses what an experiment leaves behind: a TODO, FIXME, XXX, HACK or TEMP comment, print debugging
# (debugPrint, dump, NSLog; print outside the CLI and the app's file modes; Python breakpoints), and a
# focused or disabled test.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"

markers=$(git grep -n -E '(#|//|/\*) *(TODO|FIXME|XXX|HACK|TEMP|TEMPORARY)([^A-Za-z]|$)' -- \
  Sources Tests Helper scripts .githooks .github ':!scripts/leftover-check.sh' || true)
debug=$(git grep -n -E '\b(debugPrint|dump|NSLog)\(' -- Sources Tests || true)
prints=$(git grep -n -E '(^|[^.A-Za-z])print\(' -- Sources ':!Sources/VocodrCLI' ':!Sources/Vocodr/App/main.swift' || true)
python=$(git grep -n -E '\b(breakpoint\(\)|import pdb|pdb\.set_trace)' -- '*.py' || true)
tests=$(git grep -n -E '\.disabled\(|withKnownIssue' -- Tests || true)

found=$(printf '%s\n' "$markers" "$debug" "$prints" "$python" "$tests" | sed '/^$/d')
if [ -n "$found" ]; then
  echo "leftover-check: remove the leftovers before committing:" >&2
  printf '%s\n' "$found" >&2
  exit 1
fi
echo "leftover-check: no leftovers"

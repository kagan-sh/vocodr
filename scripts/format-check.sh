#!/bin/sh
# swift-format lint, strict, with the toolchain's swift-format at the pinned version (.swift-format;
# Tests/.swift-format allows force unwraps and force try). --staged lints only the staged Swift files.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"
want=$(cat scripts/swift-format-version)
got=$(swift format --version)
if [ "$got" != "$want" ]; then
  echo "format-check: need swift-format $want (Xcode's toolchain), found $got" >&2
  exit 1
fi
if [ "${1:-}" = --staged ]; then
  files=$(git diff --cached --name-only --diff-filter=ACMR -- '*.swift')
  [ -n "$files" ] || exit 0
  # shellcheck disable=SC2086 # one path per word; the repo has no spaces in Swift paths
  swift format lint --strict --parallel $files
else
  swift format lint --strict --parallel -r Sources Tests scripts Package.swift
fi
echo "format-check: swift-format $got, clean"

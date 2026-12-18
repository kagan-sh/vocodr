#!/bin/sh
# The product source files the comment check and the size budget read: the app, the CLI, the core
# library and the voice helper. Tests, scripts and vendored skills are not product.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"
git ls-files --cached --others --exclude-standard -- 'Sources/*.swift' 'Helper/*.py' | while IFS= read -r f; do
  [ -f "$f" ] && printf '%s\n' "$f"
done | sort

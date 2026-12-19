#!/bin/sh
# Reads a pull request body on stdin and checks it against .github/PULL_REQUEST_TEMPLATE.md.
# HTML comments and markdown image/video embeds are excluded from the length limit.
set -eu

check_body() {
  python3 -I -c '
import re
import sys

body = re.sub(r"<!--.*?-->", "", sys.stdin.read(), flags=re.S)
lines = [line.strip() for line in body.splitlines() if line.strip()]
errors = []

sections = ["## What", "## Why", "## How", "## Screenshots", "## Notes", "## Test plan"]
heads = [line for line in lines if re.match(r"#+ ", line)]
unknown = [h for h in heads if h not in sections]
if unknown:
    errors.append("unknown heading: " + ", ".join(unknown) + " (use only What, Why, How, Screenshots, Notes, Test plan)")
order = [sections.index(h) for h in heads if h in sections]
if heads[:2] != sections[:2]:
    errors.append("the first two headings must be ## What, then ## Why")
elif order != sorted(set(order)):
    errors.append("headings are out of order; the order is What, Why, How, Screenshots, Notes, Test plan")

closes = [i for i, line in enumerate(lines) if re.match(r"Closes\s+(?:[\w.-]+/[\w.-]+)?#\d+", line, re.I)]
if closes and closes[0] != 0:
    errors.append("the Closes line must be the first line of the body")

prose = re.sub(r"!\[[^\]]*\]\([^)]*\)|<img\b[^>]*>", "", body).strip()
size = len(prose)
if size > 1200:
    errors.append(f"the body is {size} characters outside comments; the limit is 1200")

if errors:
    for error in errors:
        print(f"pr-body-check: {error}", file=sys.stderr)
    sys.exit(1)
print("pr-body-check: the body follows the template shape")
'
}

case "${1:-}" in
  --test)
    printf '%s\n' 'Closes #12' '' '## What' 'Adds a thing.' '' '## Why' 'Needed.' '' '## Screenshots' '![ui](https://example.com/a.png)' | check_body >/dev/null
    if printf '%s\n' '## Summary' 'Wrong heading.' | check_body >/dev/null 2>&1; then
      echo "pr-body-check: expected unknown heading to fail" >&2
      exit 1
    fi
    if printf '%s\n' '## Why' 'Out of order.' '' '## What' 'Oops.' | check_body >/dev/null 2>&1; then
      echo "pr-body-check: expected out-of-order headings to fail" >&2
      exit 1
    fi
    echo "pr-body-check: all samples passed or failed as expected"
    ;;
  "")
    check_body
    ;;
  *)
    echo "usage: pr-body-check.sh [--test]" >&2
    exit 2
    ;;
esac

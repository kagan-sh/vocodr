#!/bin/sh
# Scans every commit reachable from HEAD for secrets with the pinned gitleaks (other refs, such as
# old backup tags, never leave this machine), and the files for a home folder path or an email.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"
tools=$(scripts/tools.sh)
"$tools/gitleaks" git --log-opts=HEAD --redact --no-banner --log-level warn .
private=$(git grep -nIE '/Users/[A-Za-z]|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z.]{2,}' -- . \
  ':!*.lock' ':!eval/package-lock.json' ':!scripts/secret-scan.sh' ':!scripts/commit-msg-test.sh' | grep -vE '@[0-9]+x\.png' || true)
if [ -n "$private" ]; then
  echo "secret-scan: a home folder path or an email; keep personal data out of the repo:" >&2
  printf '%s\n' "$private" >&2
  exit 1
fi
echo "secret-scan: no secrets in the history of HEAD, no personal paths or emails in the files"

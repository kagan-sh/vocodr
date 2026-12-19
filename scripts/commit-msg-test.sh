#!/bin/sh
# Runs .githooks/commit-msg on sample messages: each must pass or fail as marked.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf -- "${tmp:?}"' EXIT
failures=0

expect() {
  want=$1
  printf '%b\n' "$2" > "$tmp/msg"
  if .githooks/commit-msg "$tmp/msg" 2>/dev/null; then got=pass; else got=fail; fi
  if [ "$got" != "$want" ]; then
    echo "commit-msg-test: expected $want, got $got for: $2" >&2
    failures=$((failures + 1))
  fi
}

expect pass 'fix(voice): stop on barge-in'
expect pass 'feat!: the new name\n\nWorks in Claude Code and Codex.'
expect pass 'docs: credit models\n\nCo-authored-by: Sam Lee <sam@example.com>'
expect pass 'build: pin pip\n\nGenerated with scripts/pin.py.'
expect fail 'Fix the voice'
expect fail 'fix: this subject runs on and on well past the limit of seventy-two chars'
expect fail 'fix: x\n\nCo-authored-by: Claude <noreply@anthropic.com>'
expect fail 'fix: x\n\nco-authored-by: GitHub Copilot <copilot@github.com>'
expect fail 'fix: x\n\nGenerated with Cursor'
expect fail 'fix: x\n\nAssisted-by: OpenAI Codex'
expect fail 'fix: x\n\nMade-with: Gemini'
expect fail 'fix: x\n\nCo-Authored-By: DeepSeek, Kimi, Grok and OpenCode'
expect fail 'fix: x\n\nCo-authored-by: renovate[bot] <bot@example.com>'
expect fail 'fix: x\n\nSent from noreply@anthropic.com'
expect fail 'fix: x\n\n🤖 Generated with some tool'

[ "$failures" -eq 0 ] || exit 1
echo "commit-msg-test: every sample passed or failed as expected"

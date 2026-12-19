#!/bin/sh
# Refuses AI attribution in the text on stdin (a commit message or a pull request body): a
# Co-authored-by, Generated-with, Assisted-by, Created-with or Made-with line that names an AI tool or a
# bot, Anthropic's noreply address, or a line that starts with the robot emoji. Case does not matter.
set -eu
text=$(cat)
trailer='^[[:space:]]*(co-authored-by|generated[- ]with|generated[- ]by|assisted[- ]by|created[- ]with|created[- ]by|made[- ]with)'
names='claude|anthropic|gpt|openai|codex|copilot|cursor|gemini|deepseek|opencode|kimi|grok|\[bot\]'
found=$(printf '%s\n' "$text" | grep -Ei "$trailer" | grep -Ei "$names" || true)
found="$found$(printf '%s\n' "$text" | grep -Ei 'noreply@anthropic\.com|^[[:space:]]*🤖' || true)"
if [ -n "$found" ]; then
  echo "attribution-check: no AI attribution in commits or pull requests:" >&2
  printf '%s\n' "$found" >&2
  exit 1
fi

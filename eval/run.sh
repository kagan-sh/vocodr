#!/bin/sh
# Runs the eval and scores it: eval/run.sh <name> [promptfoo options], e.g.
#   eval/run.sh iter0 --repeat 3
#   eval/run.sh final --repeat 3 --filter-providers '^(today|shipped)$'
set -eu
cd "$(dirname "$0")"
name="$1"; shift
[ -d node_modules ] || npm ci --ignore-scripts --silent
# The shipped arm is whatever the CLI and voice line in Sources/ say today.
(cd .. && swift build --product VocodrCLI >/dev/null)
cli="$(cd .. && swift build --show-bin-path)/VocodrCLI"
mkdir -p arms/shipped
"$cli" skill > arms/shipped/skill.md
"$cli" --help > arms/shipped/help.txt
python3 -c 'import re, sys; s = open(sys.argv[1]).read().split("voiceLine =")[1].split("public static func")[0]; print("".join(re.findall(r"\"((?:[^\"\\\\]|\\\\.)*)\"", s)))' \
  ../Sources/VocodrCore/PasteText.swift > arms/shipped/voice-line.txt
mkdir -p results
PROMPTFOO_DISABLE_TELEMETRY=1 PROMPTFOO_DISABLE_UPDATE=1 \
  npx promptfoo eval -c promptfooconfig.yaml --no-cache --max-concurrency 8 -o "results/$name.json" "$@" >"results/$name.log" 2>&1 || true
node report.js "results/$name.json"

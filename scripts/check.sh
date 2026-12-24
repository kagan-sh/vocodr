#!/bin/sh
# Everything CI runs, in the order a failure is cheapest to find. The pre-push hook runs it.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"

step() { printf '\n== %s\n' "$1"; }

step "toolchain"
xcodebuild -version | head -1
swift --version 2>&1 | head -1
tools=$(scripts/tools.sh)
step "format"
scripts/format-check.sh
step "shell scripts"
"$tools/shellcheck" scripts/*.sh .githooks/* eval/run.sh
echo "shellcheck: clean"
step "commit messages"
scripts/commit-msg-test.sh
scripts/pr-body-check.sh --test
step "release version"
scripts/release-version.sh --test
step "comment rules"
scripts/tools.sh run ast-grep test -c .config/sgconfig.yml --skip-snapshot-tests
scripts/comment-check.sh
step "size budget"
scripts/size-budget.sh
step "leftovers"
scripts/leftover-check.sh
step "typos"
"$tools/typos" --config .config/typos.toml
echo "typos: clean"
step "duplicates"
scripts/tools.sh run jscpd --config .config/jscpd.json --silent Sources Tests Helper scripts
echo "jscpd: no clones"
step "workflows"
"$tools/actionlint" -shellcheck "$tools/shellcheck"
echo "actionlint: clean"
"$tools/zizmor" --offline --quiet .github
step "secrets"
scripts/secret-scan.sh
step "build (warnings are errors)"
swift build
step "release guard"
scripts/headless-check.sh --self-test
step "tests"
swift test --parallel
step "smoke"
scripts/smoke.sh
printf '\ncheck: all passed\n'

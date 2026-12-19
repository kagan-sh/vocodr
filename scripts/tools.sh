#!/bin/sh
# Prints a folder holding the pinned check tools, fetching any missing one first, checked by sha256.
# ast-grep and jscpd run through `scripts/tools.sh run <tool> ...`: the installed one when its version
# is the pinned one, otherwise npx with the pinned version.
set -eu
root=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
bin="$root/.build/tools"
ast_grep=$(cat "$root/scripts/ast-grep-version")
jscpd=5.4.4
typos=1.53.0
typos_sha=a4877e9ec7062dcd4115a65184c31452dbdc59f06e42c81e13a2230710d92717
gitleaks=8.30.1
gitleaks_sha=b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5
actionlint=1.7.12
actionlint_sha=aba9ced2dee8d27fecca3dc7feb1a7f9a52caefa1eb46f3271ea66b6e0e6953f
shellcheck=0.12.0
shellcheck_sha=c014f7e5f766d68c9ce6f2cd322f8c2b7e531dc7ad7f008b30ec76b6d606a307
zizmor=1.33.1
zizmor_sha=68516d45723aac36e9c87c47d56e8418009fcb919c6ceb44514d85b9d0c1c011

# A cached tool is kept only while it reports the pinned version.
fetch() {
  name=$1 version=$2 url=$3 sha=$4 inner=${5:-$1}
  if [ -x "$bin/$name" ] && "$bin/$name" --version 2>/dev/null | grep -qF "$version"; then return 0; fi
  mkdir -p "$bin"
  tmp=$(mktemp -d)
  curl -fsSL "$url" -o "$tmp/tool.tar.gz"
  echo "$sha  $tmp/tool.tar.gz" | shasum -a 256 -c - >/dev/null
  tar -xzf "$tmp/tool.tar.gz" -C "$tmp"
  mv "$tmp/$inner" "$bin/$name"
  rm -rf -- "${tmp:?}"
}

case ${1:-} in
  run)
    shift
    tool=$1
    shift
    case $tool in
      ast-grep)
        if [ "$(ast-grep --version 2>/dev/null)" = "ast-grep $ast_grep" ]; then exec ast-grep "$@"; fi
        exec npx --yes --package "@ast-grep/cli@$ast_grep" ast-grep "$@"
        ;;
      jscpd)
        if [ "$(jscpd --version 2>/dev/null)" = "$jscpd" ]; then exec jscpd "$@"; fi
        exec npx --yes "jscpd@$jscpd" "$@"
        ;;
      *) echo "tools: no runner for $tool" >&2; exit 2 ;;
    esac
    ;;
  "")
    fetch typos "$typos" "https://github.com/crate-ci/typos/releases/download/v$typos/typos-v$typos-aarch64-apple-darwin.tar.gz" "$typos_sha"
    fetch gitleaks "$gitleaks" "https://github.com/gitleaks/gitleaks/releases/download/v$gitleaks/gitleaks_${gitleaks}_darwin_arm64.tar.gz" "$gitleaks_sha"
    fetch actionlint "$actionlint" "https://github.com/rhysd/actionlint/releases/download/v$actionlint/actionlint_${actionlint}_darwin_arm64.tar.gz" "$actionlint_sha"
    fetch shellcheck "$shellcheck" "https://github.com/koalaman/shellcheck/releases/download/v$shellcheck/shellcheck-v$shellcheck.darwin.aarch64.tar.gz" "$shellcheck_sha" "shellcheck-v$shellcheck/shellcheck"
    fetch zizmor "$zizmor" "https://github.com/zizmorcore/zizmor/releases/download/v$zizmor/zizmor-aarch64-apple-darwin.tar.gz" "$zizmor_sha"
    echo "$bin"
    ;;
  *) echo "usage: scripts/tools.sh [run <ast-grep|jscpd> args...]" >&2; exit 2 ;;
esac

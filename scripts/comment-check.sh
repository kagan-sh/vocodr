#!/bin/sh
# Refuses a doc comment on a private declaration, a narrative comment and an ast-grep-ignore with no
# reason (.config/ast-grep/rules), and keeps each product Swift file's comment count at or below
# .config/comment-baseline.txt. --staged checks the index, as the commit will have it. --counts prints
# the counts for the baseline.
set -eu
root=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

mode=tree
out=check
case ${1:-} in
  --staged) mode=index ;;
  --counts) out=counts ;;
  "") ;;
  *) echo "comment-check: usage: comment-check.sh [--staged | --counts]" >&2; exit 2 ;;
esac

tmp=$(mktemp -d)
trap 'rm -rf -- "${tmp:?}"' EXIT

if [ "$mode" = index ]; then
  git diff --cached --name-only --diff-filter=ACMR -- 'Sources/*.swift' | sort > "$tmp/files"
else
  scripts/product-files.sh | grep '\.swift$' > "$tmp/files" || true
fi
if [ ! -s "$tmp/files" ]; then
  [ "$out" = counts ] || echo "comment-check: 0 product files, within the baseline"
  exit 0
fi

scan=Sources
prefix=
if [ "$mode" = index ]; then
  while IFS= read -r f; do
    mkdir -p "$tmp/src/${f%/*}"
    git show ":$f" > "$tmp/src/$f"
  done < "$tmp/files"
  scan="$tmp/src"
  prefix="$tmp/src/"
fi

set +e
scripts/tools.sh run ast-grep scan -c .config/sgconfig.yml --json=stream "$scan" > "$tmp/hits" 2> "$tmp/err"
rc=$?
set -e
if [ "$rc" -gt 1 ] || { [ -s "$tmp/err" ] && ! grep -q 'error(s) found' "$tmp/err"; }; then
  cat "$tmp/err" >&2
  echo "comment-check: ast-grep could not scan" >&2
  exit 1
fi

python3 -I - "$prefix" "$tmp/hits" > "$tmp/counts" 2> "$tmp/fails" <<'PY'
import collections, json, sys
prefix, hits = sys.argv[1], sys.argv[2]
count = collections.Counter()
for raw in open(hits, encoding="utf-8"):
    hit = json.loads(raw)
    path = hit["file"].removeprefix(prefix)
    if hit["ruleId"] == "comment":
        count[path] += 1
    else:
        print(f'{path}:{hit["range"]["start"]["line"] + 1}: {hit["message"]} ({hit["ruleId"]})', file=sys.stderr)
for path in sorted(count):
    print(path, count[path])
PY

if [ "$out" = counts ]; then
  cat "$tmp/counts"
  exit 0
fi

if [ "$mode" = index ]; then git show :.config/comment-baseline.txt; else cat .config/comment-baseline.txt; fi > "$tmp/base" 2>/dev/null || : > "$tmp/base"
awk '
  FILENAME == ARGV[1] { if ($0 !~ /^#/ && NF == 2) base[$1] = $2; next }
  {
    allowed = ($1 in base) ? base[$1] : 0
    if ($2 + 0 > allowed + 0)
      print $1 ": " $2 " comments, above its baseline of " allowed " (comment-check)"
  }
' "$tmp/base" "$tmp/counts" >> "$tmp/fails"

if [ -s "$tmp/fails" ]; then
  sort "$tmp/fails" >&2
  exit 1
fi
echo "comment-check: $(wc -l < "$tmp/files" | tr -d '[:space:]') product files, $(awk '{ n += $2 } END { print n + 0 }' "$tmp/counts") comments, within the baseline"

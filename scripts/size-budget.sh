#!/bin/sh
# Line alarms for product code (scripts/product-files.sh), from .config/size-budget.txt: a total
# ceiling, a cap per file (300 unless listed) and per function (80 unless its file is listed). A count
# is an alarm, not a goal: split only along a real seam, or raise the line with the reason.
set -eu
cd "$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)"
budget=.config/size-budget.txt
tmp=$(mktemp -d)
trap 'rm -rf -- "${tmp:?}"' EXIT

scripts/product-files.sh > "$tmp/files"
while IFS= read -r f; do
  printf '%s %s\n' "$f" "$(wc -l < "$f" | tr -d '[:space:]')"
done < "$tmp/files" > "$tmp/lines"
grep '\.swift$' "$tmp/files" | tr '\n' '\0' |
  xargs -0 scripts/tools.sh run ast-grep scan -r .config/ast-grep/measure/function.yml --json=stream > "$tmp/functions"

python3 -I - "$budget" "$tmp/lines" "$tmp/functions" <<'PY'
import json, sys
budget_path, lines_path, functions_path = sys.argv[1:]
file_cap, function_cap, total_cap, fails = {}, {}, None, []
for number, raw in enumerate(open(budget_path, encoding="utf-8"), 1):
    words = raw.split("#", 1)[0].split()
    if not words:
        continue
    match words:
        case ["total", n] if n.isdigit():
            total_cap = int(n)
        case ["file", path, n] if n.isdigit():
            file_cap[path] = int(n)
        case ["function", path, n] if n.isdigit():
            function_cap[path] = int(n)
        case _:
            fails.append(f"{budget_path}:{number}: bad line: {raw.strip()}")
lines = dict((path, int(n)) for path, n in (raw.split() for raw in open(lines_path, encoding="utf-8")))
total = sum(lines.values())
if total_cap is None:
    fails.append(f'{budget_path} needs a "total <lines>" line')
elif total > total_cap:
    fails.append(f"product code is {total} lines, above the ceiling of {total_cap}")
for path, n in sorted(lines.items()):
    cap = file_cap.get(path, 300)
    if n > cap:
        fails.append(f"{path} is {n} lines, above its cap of {cap}")
for path in sorted(set(file_cap) | set(function_cap)):
    if path not in lines:
        fails.append(f"{path} is listed in {budget_path} but is not a product file; remove it")
for raw in open(functions_path, encoding="utf-8"):
    hit = json.loads(raw)
    start, end = hit["range"]["start"]["line"], hit["range"]["end"]["line"]
    cap = function_cap.get(hit["file"], 80)
    if end - start + 1 > cap:
        fails.append(f'{hit["file"]}:{start + 1}: a function of {end - start + 1} lines, above the cap of {cap}')
if fails:
    print("\n".join(f"size-budget: {f}" for f in fails), file=sys.stderr)
    sys.exit(1)
print(f"size-budget: {total} product lines, within the ceiling of {total_cap} ({total_cap - total} to spare)")
PY

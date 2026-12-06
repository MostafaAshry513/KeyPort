#!/usr/bin/env bash
# Copies the assets tree twice and breaks it in the two ways a hand-edited index can be broken.
#   ./make-broken-trees.sh <repo-root> <out-dir>
set -euo pipefail
REPO=${1:?repo root} OUT=${2:?out dir}
SRC="$REPO/app/src/main/assets"
rm -rf "$OUT" && mkdir -p "$OUT"

# A: an index entry whose grammar file is gone (this is what a renamed/deleted asset looks like)
cp -r "$SRC" "$OUT/stale-entry"
rm -f "$OUT/stale-entry/textmate/languages-extra/yaml/yaml.tmLanguage.json"

# B: an index entry whose declared scopeName disagrees with the scopeName inside the grammar file
cp -r "$SRC" "$OUT/scope-mismatch"
python3 - "$OUT/scope-mismatch/textmate/languages-extra.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
for e in d["languages"]:
    if e.get("scopeName") == "source.yaml":
        e["scopeName"] = "source.yaml.wrong"
json.dump(d, open(p, "w"), indent=2)
PY
echo "broken trees under $OUT"

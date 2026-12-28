#!/usr/bin/env bash
# f03_tree_refresh_selftest.sh - the F03-TREE-REFRESH decision, measured without a device.
#
# THE ROW IS A FUNCTION OF TWO DUMPS, SO IT CAN BE MEASURED HERE. The product fix (eefee74a) re-lists the root when the tree is
# asked for; the row says the file that arrived is a row afterwards. Three cases, so a decision that always answers 1 cannot pass:
#   1. absent before, a row after      -> 1
#   2. already a row before            -> 0 (it proves nothing about a refresh)
#   3. never arrives                   -> 0
. "$(cd "$(dirname "$0")" && pwd)/lib/tree_rows.inc.sh"
FOLDER=kp_saf_split
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mk() { # out, then the row names
  local out=$1; shift
  { printf '<?xml version="1.0"?><hierarchy>'
    printf '<node class="android.widget.TextView" text="%s" bounds="[0,100][200,120]"/>' "$FOLDER"
    local i=0
    for n in "$@"; do printf '<node class="android.widget.TextView" text="%s" bounds="[0,%d][200,%d]"/>' "$n" $((140 + i*40)) $((160 + i*40)); i=$((i+1)); done
    printf '</hierarchy>'; } > "$out"
}
mk "$T/before.xml" a.py b.py sub
mk "$T/after.xml" a.py b.py sub late.py
OUT=$T
r1=$(tree_refresh_ok before after late.py)
r2=$(tree_refresh_ok after after late.py)
r3=$(tree_refresh_ok before before late.py)
printf 'tree refresh self-test: absent-then-present=%s already-present=%s never-arrives=%s\n' "$r1" "$r2" "$r3"
[ "$r1" = 1 ] && [ "$r2" = 0 ] && [ "$r3" = 0 ] && { echo "3 checks, 3 PASS"; exit 0; }
echo "3 checks, FAIL"; exit 1

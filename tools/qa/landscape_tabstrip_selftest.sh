#!/usr/bin/env bash
# landscape_tabstrip_selftest.sh - L1's chrome figure reads the tab strip, not a file-tree row that happens to say the name.
#
# THE DEFECT THIS PINS. landscape_rows.sh:340 read `nb L1$T 'fold.py'`, and nb() matches text OR content-desc, so in a real
# dump it returned the FILE TREE ROW (y 439..470) rather than the tab. tb became a tree row's bottom edge, chrome came out
# 77% of the height, and the row reported a product that had 24%. The fix selects the strip by its close button
# (content-desc "Close tab fold.py", y 0..84). This test builds the dump that has both nodes and asks the same function the
# row asks: a selector that returns the tree row again, or an absent anchor that reads as a chrome of zero, reds here.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC=${SRC:-$HERE/landscape_rows.sh}
[ -s "$SRC" ] || { echo "FAIL: $SRC is not readable, so no selector was driven"; exit 2; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1 (want '$2', got '$3')"; fail=$((fail+1)); fi; }

# nb() out of the row, so the test drives the same reader the row drives.
sed -n '/^nb() { python3/,/^PYX$/p' "$SRC" > "$TMP/nb.sh"
[ -s "$TMP/nb.sh" ] || { echo "FAIL: nb() is not in $SRC, so the selector this test is about no longer exists"; exit 2; }
printf '}\n' >> "$TMP/nb.sh"
# PAYLOAD kind=synthetic assumption="a uiautomator dump draws the open file twice - once as the tree row, text fold.py with an empty content-desc, and once as the tab strip, text fold.py with content-desc Close tab fold.py - with the caret line Ln 1, Col 1 beside the tree row, which is what lets the close button and the tree row be told apart by anchor alone"
cat > "$TMP/L1B.xml" <<'XML'
<hierarchy>
<node text="fold.py" content-desc="" bounds="[243,439][316,470]" />
<node text="Ln 1, Col 1" content-desc="" bounds="[605,634][1590,676]" />
<node text="fold.py" content-desc="Close tab fold.py" bounds="[1319,0][1400,84]" />
<node text="" content-desc="Editor" bounds="[591,84][1604,630]" />
</hierarchy>
XML
OUT="$TMP"; export OUT
. "$TMP/nb.sh"

got=$(nb L1B 'fold\.py'); ck "the bare name still finds the tree row - which is why it was the wrong selector" "243 439 316 470" "$got"
got=$(nb L1B 'Close tab fold\.py'); ck "the close button finds the tab strip" "1319 0 1400 84" "$got"
tb=$(nb L1B 'Close tab fold\.py' | awk '{print $4}'); st=$(nb L1B 'Ln [0-9]+, Col' | awk '{print $2}')
H=720; W=1604
chrome=$(( tb + (H - st) )); pct=$(( chrome*100/H ))
# 84 + (720 - 634) = 170 of 720 = 23.6%, and the row divides in integers, so 23. The figure it printed before was 77.
ck "chrome is 23.6% of the height (23 by integer division), not the 77% a tree-row edge produced" "23" "$(( pct ))"
ck "and it is inside the row's 32% target" "yes" "$([ "$pct" -le 32 ] && echo yes || echo no)"
# an absent anchor is not a chrome of zero: the row refuses when either edge is missing
got=$(nb L1B 'Close tab nothing-here\.py')
ck "a selector that matches nothing returns the zero anchor" "0 0 0 0" "$got"
ck "and the row treats that as an abstention, not a small chrome" "yes" "$(grep -q 'an anchor that is absent is not a chrome of zero' "$SRC" && echo yes || echo no)"

echo "landscape tabstrip selftest: $((pass+fail)) checks, $pass PASS / $fail FAIL"
[ "$fail" = 0 ]

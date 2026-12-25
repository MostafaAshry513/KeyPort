#!/usr/bin/env bash
# tree_pick.inc.sh - tap a file in the editor's tree, scrolling the tree's own list until the node is there.
#
# WHY THIS EXISTS. The tree is a LIST and a uiautomator dump carries only the nodes ON SCREEN. A bare `tapt '^ *sp.py$'`
# therefore measures whether the file happened to be above the fold: on 2026-12-25 the dump stopped at nopct.md and sp.py,
# which sorts after it, was never in it, so six Arabic rows abstained with "the tap matched no node" while the file was on
# the device the whole time. The same bare tap is in a dozen scripts, so the loop lives here instead of in each of them.
#
# CONTRACT
#   tree_pick NAME [MAX_SWIPES]   -> 0 when the node was found and tapped, 1 with TREE_WHY when it was not
#   TREE_PICKS                    the number of swipes it took (0 when the node was on screen already)
#   TREE_WHY                      the named reason, for a precondition row
# Callers must have: $OUT, $ADB (or adb on PATH), tap_text DUMPNAME PATTERN (tools/qa/arabic_ime_rows.sh's, or identical),
# and lib/safpick.inc.sh for picker_list_bounds/picker_labels.
tree_pick() { # name [max swipes]
  local name="$1" max="${2:-8}" n=0 prev="" cur="" list l t r b cx y1 y2
  TREE_PICKS=0; TREE_WHY=""
  while [ "$n" -le "$max" ]; do
    if tap_text "tp$n" "^ *$name\$" >/dev/null 2>&1; then
      local xy; xy=$(tap_text "tp$n" "^ *$name\$") || { n=$((n+1)); continue; }
      ${ADB:-adb} shell input tap $xy; sleep 3; TREE_PICKS=$n; return 0
    fi
    # A LIST THAT DID NOT MOVE BETWEEN TWO DUMPS HAS ENDED: that is the end test, not a swipe count.
    cur=$(picker_labels "$OUT/tp$n.xml" 2>/dev/null)
    [ -n "$prev" ] && [ "$prev" = "$cur" ] && break
    prev="$cur"
    list=$(picker_list_bounds "$OUT/tp$n.xml" 2>/dev/null)
    if [ -n "$list" ]; then
      read -r l t r b <<< "$list"
      cx=$(( (l + r) / 2 )); y1=$(( t + (b - t) * 3 / 4 )); y2=$(( t + (b - t) / 4 ))
      ${ADB:-adb} shell input swipe "$cx" "$y1" "$cx" "$y2" 300
    else
      ${ADB:-adb} shell input swipe 400 1300 400 500 300   # no scrollable node in the dump: the old constant
    fi
    sleep 1; n=$((n+1))
  done
  TREE_WHY="$name not found in the picker tree after $n swipe(s) (the list $( [ -n "$prev" ] && [ "$prev" = "$cur" ] && echo ended || echo was still moving ))"
  return 1
}

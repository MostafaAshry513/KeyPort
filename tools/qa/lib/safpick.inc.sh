#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# safpick.inc.sh - scrolling a SAF picker to a file, by the list's own bounds and the list's own movement.
#
# WHY THIS EXISTS. F13-RS and F13-DOCKER failed twice on a 1080x2340 device and passed on 1080x2400. The picker lists
# files alphabetically and the row's loop swiped a fixed `input swipe 400 1300 400 500` up to five times, then tried the
# roots and swiped five more. On the shorter screen the list was still showing f13.go through f13.sql when the loop gave
# up, so f13.rs and Dockerfile - the last two alphabetically - never came into view and the row reported tab none /
# log none. So the precondition carried TWO defects in one line: a fixed coordinate, and an assumed depth - the row
# assumed the file it wanted was within five swipes of the top of a list it never measured.
#
# WHAT REPLACES THEM.
#   1. The swipe is a distance across the scrollable list's own bounds, read from the dump just taken. The constant is
#      kept only for a dump that carries no scrollable node, and says so.
#   2. The loop runs until the target appears, or until the list stops moving - two successive dumps with the same
#      labels is a list that has ended - with a generous hard bound as a safety net, not as the rule.
#   3. The two failures are told apart. A list that ENDED without the target is a fixture or device-state answer and
#      says so, naming the rows it last showed; a list still moving when the bound ran out is a scroll that did not
#      reach the target and says that instead. Neither is allowed to look like the other.
#   4. PICKER_WHY carries the scroll count, whether the list was still moving on the last swipe, and the bounds it
#      derived from, so the next geometry mismatch is numbers rather than "tab none".
#
# CONTRACT
#   picker_scroll_to NAME   taps the row named NAME in the picker; 0 when tapped, 1 with PICKER_WHY naming what was seen.
#                           Sets PICKER_SCROLLS, PICKER_MOVED (1 = still moving at the end), PICKER_BOUNDS.
#   picker_verdict FOUND MOVED   found | ended | scrolling - pure, so a self-test can hold the three branches.
#   picker_labels DUMP      the dump's own text, sorted, one string: what "the list moved" is measured on.
#   Callers must have $ADB, $OUT and tap_text (tools/qa/qa_touch.sh's, or an identical one).

picker_verdict() { # found(1/0) still_moving(1/0) -> found | ended | scrolling
  if [ "${1:-0}" = 1 ]; then echo found
  elif [ "${2:-1}" = 0 ]; then echo ended
  else echo scrolling; fi
}

picker_labels() { # dump path -> every text on the screen, sorted, joined; what two successive dumps are compared on
  python3 - "$1" <<'PYX'
import re,sys,html
x=open(sys.argv[1],errors='ignore').read()
out=[]
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):
    t=re.search(r' text="([^"]*)"',m.group(0))
    if t and t.group(1).strip(): out.append(html.unescape(t.group(1)))
print('\x01'.join(sorted(out)))
PYX
}

picker_list_bounds() { # dump path -> "l t r b" of the largest scrollable node, nothing when there is none
  python3 - "$1" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); best=None
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):
    n=m.group(0)
    if 'scrollable="true"' not in n: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not b: continue
    l,t,r,bt=map(int,b.groups()); area=(r-l)*(bt-t)
    if best is None or area>best[0]: best=(area,l,t,r,bt)
if best: print(best[1],best[2],best[3],best[4])
PYX
}

PICKER_SCROLLS=0; PICKER_MOVED=1; PICKER_BOUNDS=""; PICKER_WHY=""
# WHETHER THE RUN DERIVED ANYTHING IS PART OF THE ROW, NOT A LINE IN A LOG. A picker dump with no scrollable node falls
# back to the old constant, and a run where that happened used to produce a PASS that read exactly like one where the
# swipe came from the list's own bounds. picker_cell puts the answer in the words the ledger already uses on F13: the
# bounds on a pass, DERIVATION-NOT-RUN when the constant was used.
PICKER_USED=0

picker_open_drawer() { # TAG -> 0 when the drawer control was tapped and its rows are on screen; 1 with PICKER_WHY
  # THE DRAWER TAP WAS BLIND IN SIX SCRIPTS: `tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Download$'`.
  # The second tap assumed the first one opened something, and a drawer that did not open makes the second tap land on
  # whatever the picker was showing. The effect is measurable with what this file already has: the drawer's own labels
  # are compared before and after, and a screen that did not change is a drawer that did not open.
  local tag=${1:-safpick} before after
  PICKER_WHY=""
  dump_to "$tag-before" || { PICKER_WHY="the picker could not be read before the drawer tap ($tag-before)"; return 1; }
  before=$(picker_labels "$OUT/$tag-before.xml")
  tap_text "$tag-drawer" 'Show roots|Open drawer|Navigate up' >/dev/null || {
    PICKER_WHY="the drawer control was not on screen, so the drawer was never opened ($tag-drawer)"; return 1; }
  sleep 1
  dump_to "$tag-after" || { PICKER_WHY="the picker could not be read after the drawer tap ($tag-after)"; return 1; }
  after=$(picker_labels "$OUT/$tag-after.xml")
  [ "$before" = "$after" ] && { PICKER_WHY="nothing on the picker changed after the drawer control was tapped ($tag-after), so the drawer did not open"; return 1; }
  printf '%s\n' "$after" | grep -qx 'Download' || {
    PICKER_WHY="the drawer opened but carries no Download row ($tag-after), so the tap that follows would land on whatever is there"; return 1; }
  return 0
}

picker_pick_root() { # TAG ERE -> 0 when the row was tapped and the picker changed; 1 with PICKER_WHY
  # THE SECOND HALF OF THE DRAWER, MEASURED THE SAME WAY. Tapping the Download row and then scrolling for a file assumes the
  # tap landed; a tap that missed leaves the drawer up and the scroll then moves the drawer, not the folder. The effect that
  # can be read without inventing what the folder contains is the picker changing at all.
  local tag=${1:-safpick} pat=${2:-^Download$} before after
  PICKER_WHY=""
  dump_to "$tag-pick-before" || { PICKER_WHY="the picker could not be read before the node tap ($tag-pick-before)"; return 1; }
  before=$(picker_labels "$OUT/$tag-pick-before.xml")
  tap_text "$tag-pick" "$pat" >/dev/null || { PICKER_WHY="no picker node matched $pat ($tag-pick)"; return 1; }
  sleep 2
  dump_to "$tag-pick-after" || { PICKER_WHY="the picker could not be read after the node tap ($tag-pick-after)"; return 1; }
  after=$(picker_labels "$OUT/$tag-pick-after.xml")
  [ "$before" = "$after" ] && { PICKER_WHY="nothing on the picker changed after the node matching $pat was tapped ($tag-pick-after), so the tap was not taken"; return 1; }
  return 0
}

picker_cell() { # what this run's picker scroll was, for a row's evidence cell
  if [ "${PICKER_SCROLLS:-0}" = 0 ]; then
    # NO SCROLL HAPPENED, so neither the bounds nor the constant describe this row: saying DERIVATION-NOT-RUN here would
    # be a cell asserting a fallback that was never reached, which is the same defect one layer down. This is also why
    # F13's inline `case` needs this function: a row that found its file on the first dump has empty bounds and would
    # otherwise say the old constant was used, which it was not.
    echo "no scroll needed (the row was on the picker's first dump)"
  else
    case "${PICKER_BOUNDS:-}" in
      ""|none*) echo "DERIVATION-NOT-RUN (${PICKER_BOUNDS:-no bounds recorded}); the old constant was used" ;;
      *)        echo "bounds ${PICKER_BOUNDS}" ;;
    esac
  fi
}

picker_scroll_to() { # name -> 0 when the node is on screen and tapped, 1 with PICKER_WHY naming what was seen
  local name="$1" n=0 prev="" cur="" list cx y1 y2 l t r b
  PICKER_SCROLLS=0; PICKER_MOVED=1; PICKER_BOUNDS=""; PICKER_WHY=""; PICKER_USED=1
  while [ "$n" -lt 20 ]; do
    if xy=$(tap_text "saf_$n" "^$name\$"); then
      PICKER_WHY=""; $ADB shell input tap "$xy"; sleep 4; return 0
    fi
    cur=$(picker_labels "$OUT/saf_$n.xml")
    # A DUMP IDENTICAL TO THE ONE BEFORE IT IS A LIST THAT HAS ENDED, and that is the test, not a swipe count.
    if [ -n "$prev" ] && [ "$prev" = "$cur" ]; then PICKER_MOVED=0; break; fi
    prev="$cur"
    list=$(picker_list_bounds "$OUT/saf_$n.xml")
    if [ -n "$list" ]; then
      read -r l t r b <<< "$list"
      PICKER_BOUNDS="[$l,$t][$r,$b]"
      cx=$(( (l + r) / 2 )); y1=$(( t + (b - t) * 3 / 4 )); y2=$(( t + (b - t) / 4 ))
      $ADB shell input swipe "$cx" "$y1" "$cx" "$y2" 300; sleep 1
    else
      # KEPT, WITH ITS REASON: no scrollable node in this dump, so there are no bounds to derive a swipe from. This is
      # the old constant, and PICKER_BOUNDS says "none" so a reader can see it was used.
      PICKER_BOUNDS="none (no scrollable node in the dump, so the old constant was used)"
      $ADB shell input swipe 400 1300 400 500 300; sleep 1
    fi
    n=$((n+1)); PICKER_SCROLLS=$n
  done
  case "$(picker_verdict 0 "$PICKER_MOVED")" in
    ended) PICKER_WHY="the picker's list ended without a row named $name after $PICKER_SCROLLS swipe(s): the list stopped moving (bounds $PICKER_BOUNDS); last rows seen: $(printf '%s' "$cur" | tr '\001' ' ' | tail -c 160)" ;;
    *)     PICKER_WHY="the picker was still scrolling after $PICKER_SCROLLS swipe(s) and never showed a row named $name (bounds $PICKER_BOUNDS; the list was still moving on the last swipe, so this is a scroll that ran out, not a list that ended)" ;;
  esac
  return 1
}

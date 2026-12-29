#!/usr/bin/env bash
# f06b_grid_why_selftest.sh - prove the F06b abstention says WHICH reason there was no grid, and carries the dump's own words.
#
# WHY THIS EXISTS
#   Both F06b rows said the same sentence about four different states: "no terminal text was readable to measure (grid 'X')".
#   NOPNG (no frame), NOEDITOR (no terminal box in the dump), EMPTY (a frame with no text) and - the one that matters - a
#   dump that never happened all read alike, so a row that could not see the screen blamed the screen. The reader could not
#   tell a product absence from an unread instrument, which is the distinction every row in this tree is supposed to keep.
#
#   The function under test is the shipped one: it is moved out of tools/qa/f06b_term_font_rows.sh verbatim, and the row
#   text below is built the way the row builds it - "$(grid_unmeasured "$G") (grid '$G'), so ...". SABOTAGE=1 puts the old
#   one-sentence-for-four-states function back, and every case below must red.
#
# USAGE
#   bash tools/qa/f06b_grid_why_selftest.sh      exit 0 when the reason travels, 1 when it does not, 2 when extraction fails
set -u
SRC=tools/qa/f06b_term_font_rows.sh
[ -f "$SRC" ] || { echo "f06b_grid_why_selftest: $SRC is missing"; exit 2; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

awk '/^grid_unmeasured\(\) \{/{on=1} on{print} on && /^\}$/{exit}' "$SRC" > "$tmp/why.sh"
grep -q '^grid_unmeasured() {' "$tmp/why.sh" || { echo "f06b_grid_why_selftest: could not extract grid_unmeasured from $SRC"; exit 2; }
# THE CALLER IS THE SUBJECT NOW, NOT ONLY THE ARM IT CALLS. grid_unmeasured is data with a shape - three printf arms and no
# comparison - so a fixture that asserts only on its strings cannot fail when the thing that CHOOSES an arm is wrong. The
# caller decides which arm is used, whether a reason came back, and where the sentence sits in the abstention; that is what
# the cases below drive, and it is what the helper operator can break.
awk '/^grid_why_row\(\) \{/{on=1} on{print} on && /^\}$/{exit}' "$SRC" >> "$tmp/why.sh"
grep -q '^grid_why_row() {' "$tmp/why.sh" || { echo "f06b_grid_why_selftest: could not extract grid_why_row from $SRC - the caller this test drives is not there"; exit 2; }
if [ "${SABOTAGE:-0}" = 1 ]; then
  printf '%s\n' 'grid_unmeasured() { printf "no terminal text was readable to measure"; }' > "$tmp/why.sh"
  printf '%s\n' 'grid_why_row() { printf "%s (grid '"'"'%s'"'"'), so %s" "$(grid_unmeasured "$1")" "$1" "$2"; }' >> "$tmp/why.sh"
  echo "SABOTAGE=1: the four states are one sentence again, and the caller no longer refuses a state with no reason"
fi
# shellcheck disable=SC1090
. "$tmp/why.sh"

pass=0; fail=0
ck() { if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); echo "     text: $3"; fi; }

DWHY=''
t=$(grid_unmeasured NOPNG)
ck 'a missing frame names the frame, not the terminal text' 'case "$t" in *f06b-term.png*) true;; *) false;; esac' "$t"

DWHY='the dump wrote nothing to /sdcard/u.xml and still exited 0: ERROR: null root node returned by UiTestAutomationBridge.'
t=$(grid_unmeasured NOEDITOR)
ck 'an unreadable screen carries the dump helper own words' 'case "$t" in *"null root node returned by UiTestAutomationBridge"*) true;; *) false;; esac' "$t"
ck 'and says the screen could not be read rather than that it held nothing' 'case "$t" in "the screen could not be read"*) true;; *) false;; esac' "$t"
row="$(grid_unmeasured NOEDITOR) (grid 'NOEDITOR'), so nothing was measured about clipping"
ck 'and the reason reaches the row text the arms build' 'case "$row" in *"null root node"*) true;; *) false;; esac' "$row"

DWHY=''
t=$(grid_unmeasured NOEDITOR)
ck 'a screen that WAS read and has no editor node says so' 'case "$t" in *"carries no editor node"*) true;; *) false;; esac' "$t"
ck 'and does not claim the screen could not be read' 'case "$t" in *"could not be read"*) false;; *) true;; esac' "$t"

t=$(grid_unmeasured EMPTY)
ck 'an empty frame is named as an empty frame' 'case "$t" in *"no terminal text"*) true;; *) false;; esac' "$t"

# THE CALLER: which arm, whether a reason came back, and where the sentence sits.
r=$(grid_why_row NOPNG 'this row cannot say whether the font is monospace')
ck 'the caller puts the reason first and the row own clause last' 'case "$r" in "the frame f06b-term.png could not be read"*"(grid '"'"'NOPNG'"'"'), so this row cannot say whether the font is monospace") true;; *) false;; esac' "$r"
r=$(grid_why_row EMPTY 'nothing was measured about clipping')
ck 'and names the state it was given, not one it chose' 'case "$r" in *"(grid '"'"'EMPTY'"'"'), so nothing was measured about clipping") true;; *) false;; esac' "$r"
# A STATE WITH NO REASON IS A HOLE, NOT AN ABSTENTION. The caller must refuse rather than emit "(grid 'X'), so ..." with
# nothing in front of it, which reads as a failed measurement instead of a missing reason.
grid_why_row BOGUS 'x' >/dev/null 2>&1; rc=$?
ck 'a state with no reason is refused rather than half-written' '[ "$rc" = 1 ]' "rc=$rc"
out=$(grid_why_row BOGUS 'x' 2>/dev/null); rc=$?
ck 'and it writes nothing at all' '[ -z "$out" ]' "out=$out"

echo "f06b grid why selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]

#!/usr/bin/env bash
# popup_items_selftest.sh - the popup predicate, held on the window it used to accept and the window it is for.
#
# WHY. `items>=1` with a `showing=true h>0` carrier says a list of SOMETHING was drawn, not that the list was members. A
# dot that publishes the snippet pack draws exactly that window with jedi=0, and it satisfied popup_items_probe until
# 2026-12-26 - so ACCEPT-POPUP-ITEMS-FLIP and ACCEPT-IME-* judged a commit against a list of snippets. Case 1 below is
# that window: it must refuse now. Cases 2-4 hold the other three directions so the predicate cannot be satisfied by
# refusing everything.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
. "$HERE/lib/popup_items.inc.sh"
# SABOTAGE=1 PUTS THE PRE-PATCH PREDICATE BACK: before this patch popup_items_probe accepted a window on items and a
# showing carrier alone, which is what let a snippet pack satisfy a row about members. Shadowing the member count is
# that predicate (items and a showing carrier, members never consulted), and case 1 below must then go red - which is
# what proves the cases can fail at all.
if [ "${SABOTAGE:-0}" = 1 ]; then
  eval "$(declare -f popup_items_probe | sed '1s/^popup_items_probe ()/_pip_with_members ()/')"
  popup_items_probe() { _pip_with_members "$@" && return 0
    [ -n "$PI_ITEMS" ] && [ "${PI_ITEMS:-0}" -ge 1 ] && [ -n "$PI_SHOWH" ] && [ "${PI_SHOWH:-0}" -gt 0 ] && return 0
    return 1; }
fi
# SABOTAGE=2 PUTS THE PRE-PATCH COMMIT PREDICATE BACK: before this patch the row pressed the commit key as soon as a
# `popup-pos ... items>=1` line appeared, i.e. it never looked at the adapter's showing/sel fields. Case 5 below must then
# go red, which is what proves the state cases can fail at all.
if [ "${SABOTAGE:-0}" = 2 ]; then
  eval "$(declare -f popup_commit_state | sed '1s/^popup_commit_state ()/_pcs_real ()/')"
  popup_commit_state() { PI_STATE="sabotage: a drawn list is not the adapter's state"
    tail -n +$(($2 + 1)) "$1" 2>/dev/null | grep -q 'popup-pos .*items=[1-9]'; }
fi
fail=0

check() { # name want(0 accept / 1 refuse) window
  local name=$1 want=$2 win=$3 got
  printf '%s\n' "$win" > "$TMP/log.txt"
  if popup_items_probe "$TMP/log.txt" 0; then got=0; else got=1; fi
  if [ "$got" != "$want" ]; then
    echo "FAIL: $name - probe returned $([ "$got" = 0 ] && echo accept || echo refuse), wanted $([ "$want" = 0 ] && echo accept || echo refuse); PI_EV='$PI_EV'"
    fail=1
  fi
}

# 1. THE SNIPPET PACK: items drawn, window showing, and not one member. The old predicate accepted this (RED under
# SABOTAGE=1, by design: the shadowed member count is that predicate).
check "a showing window full of snippets and no members" 1 \
'popup-pos x=10 y=20 items=12
popup-show h=300 showing=true
py-complete published jedi=0 snippets=12 prefix='"''"

# 2. the window the rows are about: members published, items drawn, window showing.
check "a showing window of members" 0 \
'popup-pos x=10 y=20 items=7
popup-show h=300 showing=true
py-complete published jedi=7 snippets=0 prefix='"'"'A'"'"

# 3. members published and items drawn, but the window never reported itself showing.
check "members with no showing carrier" 1 \
'popup-pos x=10 y=20 items=7
py-complete published jedi=7 snippets=0'

# 4. the window reports itself showing with no item count.
check "showing with no items" 1 \
'popup-show h=300 showing=true
py-complete published jedi=7 snippets=0'

check_state() { # name want(0 press / 1 abstain) window
  local name=$1 want=$2 win=$3 got
  printf '%s\n' "$win" > "$TMP/state.txt"
  if popup_commit_state "$TMP/state.txt" 0; then got=0; else got=1; fi
  if [ "$got" != "$want" ]; then
    echo "FAIL: $name - commit state returned $([ "$got" = 0 ] && echo press || echo abstain), wanted $([ "$want" = 0 ] && echo press || echo abstain); PI_STATE='$PI_STATE'"
    fail=1
  fi
}

# 5. THE WINDOW THAT STARTED THIS: a list drawn, and the adapter saying it is not showing with nothing selected. The
#    pre-patch row pressed Tab here (RED under SABOTAGE=2, by design).
check_state "a drawn list the adapter is not showing, nothing selected" 1 \
'popup-pos x=10 y=20 items=41
popup-show h=300 showing=false inProgress=false sel=-1 thread=false count=41'

# 6. the window the row is for: showing, a row selected.
check_state "showing with the first row selected" 0 \
'popup-pos x=10 y=20 items=7
popup-show h=300 showing=true inProgress=false sel=0 thread=false count=7'

# 7. showing, but still nothing selected - a key here commits nothing, so it is not a commit to judge.
check_state "showing with no selection" 1 \
'popup-show h=300 showing=true inProgress=false sel=-1 thread=false count=7'

# 8. no state line at all: an absent line is not agreement.
check_state "no state line in the window" 1 \
'popup-pos x=10 y=20 items=7'

# 9. THE ROW ASKS THIS LIBRARY, IT DOES NOT KEEP ITS OWN COPY OF THE QUESTION. completion_ime_rows.sh waited on
# `grep -q 'popup-pos .*items=[1-9]'` before asking popup_commit_state - one third of the predicate, written at the call
# site. Four mutations of that line (delete the guard, loosen the regex, break the text, invert the commit condition) left
# every test in the suite green on 2026-12-27, because no test read the block at all. A private grep here is the row going
# blind in its own copy: it says "no popup" and the row abstains on something this library would have seen.
ROW_SRC=${ROW_SRC:-$HERE/completion_ime_rows.sh}
if [ ! -s "$ROW_SRC" ]; then
  echo "  FAIL the row script is not readable, so whether it keeps a private popup grep was never asked"
  fail=1
else
  if ! grep -q 'popup_items_probe "$OUT/logcat-full.txt" "$PYT0"' "$ROW_SRC"; then
    echo "  FAIL completion_ime_rows does not ask popup_items_probe for the popup wait"; fail=1
  fi
  # THE ASSERTION IS SCOPED TO THE BLOCK THIS FILE IS ABOUT. Two more private copies of the same grep live further down
  # the row (MDT_POP at :664 and MDT_POP1 at :674, in the dot and member rows) and they are their own item: a case that
  # reds on them here would report this patch as broken for a defect it did not touch. Scoped, the case says exactly what
  # changed - the popup wait this file proves.
  pyt_block=$(sed -n '/^PYT0=\$(wc -l/,/^PYT_POP=""/p' "$ROW_SRC")
  # A COMMENT IS NOT A CALL. The block explains the old grep in its own comment, and a matcher that reads comments would
  # red the very fix it documents - the same shape that named 64 scripts as quoting $ADB when the quotes only met in prose.
  if printf '%s\n' "$pyt_block" | grep -v '^[[:space:]]*#' | grep -qE 'popup-pos .*items='; then
    echo "  FAIL the PYT block keeps a private popup-pos items= grep beside the library it already sources"; fail=1
  fi
fi

# 10. THE COUNT AND THE BOOLEAN COME FROM ONE READER. Two rows publish the count in their cell; they wrote the grep
# themselves, which is the same expression as this library's and drifts the first time the predicate changes. Three cases:
# a window with two such lines, one with none (a reading, not a failure), and a file that could not be read (not a zero).
printf 'popup-pos x=1 y=2 items=3\npopup-pos x=1 y=2 items=0\npopup-pos x=3 y=4 items=7\n' > "$TMP/count.txt"
got=$(popup_items_lines "$TMP/count.txt"); rc=$?
if [ "$got" = 2 ] && [ "$rc" = 0 ]; then :; else echo "  FAIL popup_items_lines counted '$got' (want 2) rc $rc on a window with two items>=1 lines"; fail=1; fi
printf 'popup-pos x=1 y=2 items=0\n' > "$TMP/none.txt"
got=$(popup_items_lines "$TMP/none.txt"); rc=$?
if [ "$got" = 0 ] && [ "$rc" = 0 ]; then :; else echo "  FAIL popup_items_lines said '$got' (want 0) rc $rc on a window whose only line is items=0"; fail=1; fi
got=$(popup_items_lines "$TMP/never-written.txt"); rc=$?
if [ -z "$got" ] && [ "$rc" = 2 ]; then :; else echo "  FAIL a file that could not be read came back as '$got' rc $rc (want nothing, rc 2)"; fail=1; fi
# and the rows take their counts from it, not from a grep of their own
ROW_SRC=${ROW_SRC:-$HERE/completion_ime_rows.sh}
if [ ! -s "$ROW_SRC" ]; then
  echo "  FAIL the row script is not readable, so whether it keeps its own count was never asked"; fail=1
elif ! grep -q 'popup_items_lines "$OUT/accept-py-dot-window.txt"' "$ROW_SRC"; then
  echo "  FAIL completion_ime_rows does not take the dot window's count from popup_items_lines"; fail=1
fi

if [ "$fail" = 0 ]; then
  echo "popup items: a snippet pack refuses, a member window is accepted, neither carrier alone is enough, the commit key is pressed only into a popup that reports showing with a row selected, and the row asks this library rather than a copy of it"
fi
exit $fail

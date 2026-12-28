# popup_items.inc.sh - "was a completion popup with items actually showing", read from the app's own lines.
#
# WHY THIS IS SHARED. Two scripts ask the same question before they judge a commit - completion_ime_rows.sh (the ACCEPT-IME
# family and ACCEPT-PY-COUNT) and merged_flip_rows.sh (ACCEPT-PY-OK-FLIP) - and the answer has to be the same in both or a
# reader has to learn two conventions for one situation. The parsing lives here once; the emitters stay in the scripts,
# because `res` and `resn` are defined per script.
#
# WHY IT IS ASKED AT ALL. A commit row that reads the caret after Enter cannot tell "the popup was there and the key
# committed" from "the popup was never there": a key landing on no popup leaves the caret on a new line at column 1, and so
# does an Enter that committed nothing. IM-OVERLAY spent weeks red on a subject it had never established (a prefix shared by
# seven writers satisfied its own "it opened" check), so the question is asked once, before the rows that depend on it, and
# the answer is carried in POPUP_OK.
#
# THE PREFIX CHECK, because a shared prefix is exactly how IM-OVERLAY lied. Measured in the tree:
#   `py-complete `  one writer   - PythonCompletion.kt, log() at line 54, every py-complete line goes through it
#   `popup-`        three writers - sora-editor EditorPopupWindow (popup-show / popup-update / popup-place / popup-dismiss)
#                                   and EditorAutoCompletion (popup-pos / popup-hide / popup-hide-notshowing)
#   `commit-key `   one writer   - KpCompletionWindow.kt line 74, at the key
# A `popup-` match alone therefore does not say WHICH window moved, so the predicate wants the provider's own publish line
# as well as a showing carrier, and the evidence names all of them.
#
# THE THREE CARRIERS AND WHY ALL THREE ARE NEEDED. `popup-pos ... items=N` is the adapter's count at the placement;
# `popup-show`/`popup-update ... h=<height> showing=true` is the window reporting itself; `py-complete published jedi=N` is
# the provider saying what it handed over. items alone is not enough - run 50899229527 read items=1 with h=0, a list that
# existed in the adapter and not on the screen - and a placement line alone was contradicted by a screenshot the same run
# showed drawn. So: provider published members AND a window with h>0 reporting itself as showing AND items>=1.
#
# THE MEMBERS ARE A CARRIER, NOT A FOOTNOTE. `items>=1` with `showing=true h>0` says a list of SOMETHING was drawn; it
# does not say the list was members. A dot that publishes the snippet pack draws a window with items=12, h>0, showing=true
# and jedi=0, and that window satisfied this predicate until 2026-12-26: the row then judged a commit against a list of
# snippets. So the provider's published member count is part of the answer now (jedi>=1), and a window with a showing
# carrier and no members refuses - the same refusal as h=0, for the same reason.
#
# WHAT IT CANNOT SEE. A window that is drawn but reports h=0 or never writes a line reads as not established, which is the
# refusal this file exists to make - not a finding about the popup. The uiautomator dump is not used as a carrier: the popup
# is its own window and a dump that carries the activity only will report zero rows for a popup that is on screen.

# popup_items_probe LOGFILE FROMLINE
#   Reads only the lines after FROMLINE, so a popup from an earlier row cannot satisfy this one.
#   Sets, and leaves for the caller:
#     PI_ITEMS   the last `popup-pos ... items=N` count in the window (empty when the line is absent)
#     PI_SHOWH   the last `popup-show|popup-update ... h=N showing=true` height in the window (empty when absent, 0 when it
#                reported itself showing with no height)
#     PI_PUB     the last `py-complete published jedi=N snippets=M` line in the window (empty when absent)
#     PI_MEMBERS the jedi member count from PI_PUB (empty when the line is absent)
#     PI_EV      one evidence sentence naming all three plus the counts of each prefix in the window
#   Returns 0 when a popup with at least one item was showing, 1 otherwise. Never writes a row.
popup_items_probe() { # logfile fromline
  local f=$1 from=$2 win
  win=$(tail -n +$((from + 1)) "$f" 2>/dev/null)
  PI_ITEMS=$(printf '%s\n' "$win" | grep -o 'popup-pos .*items=[0-9]*' | sed -n 's/.*items=\([0-9]*\).*/\1/p' | tail -1)
  PI_SHOWH=$(printf '%s\n' "$win" | grep -E 'popup-(show|update) ' | grep 'showing=true' | sed -n 's/.* h=\([0-9]*\).*/\1/p' | tail -1)
  PI_PUB=$(printf '%s\n' "$win" | grep -o 'py-complete published jedi=[0-9]* snippets=[0-9]*' | tail -1)
  local npyp npopp
  npyp=$(printf '%s\n' "$win" | grep -c 'py-complete ')
  npopp=$(printf '%s\n' "$win" | grep -cE 'popup-(pos|show|update|hide)')
  PI_MEMBERS=$(printf '%s\n' "$PI_PUB" | sed -n 's/.*jedi=\([0-9]*\).*/\1/p')
  PI_EV="popup-pos items=${PI_ITEMS:-none}; window showing h=${PI_SHOWH:-none}; provider '${PI_PUB:-none}' (members jedi=${PI_MEMBERS:-none}); the window carried $npyp py-complete line(s) and $npopp popup- line(s)"
  [ -n "$PI_ITEMS" ] && [ "${PI_ITEMS:-0}" -ge 1 ] && [ -n "$PI_SHOWH" ] && [ "${PI_SHOWH:-0}" -gt 0 ] \
    && [ -n "$PI_MEMBERS" ] && [ "${PI_MEMBERS:-0}" -ge 1 ] && return 0
  return 1
}

# popup_commit_state LOGFILE FROMLINE
#   The commit key is pressed only into a popup the app itself says is showing WITH A ROW SELECTED. On 2026-12-26 the app
#   logged `showing=false inProgress=false sel=-1 thread=false count=41` at the moment ACCEPT-PY-COUNT pressed Tab, and a
#   `popup-show ... showing=true` followed 150ms later: the row pressed the commit key before the thing it was testing
#   existed and then read the `hide=` field as that key's outcome. A `popup-pos ... items>=1` line does not answer this -
#   it says a list was drawn, which is exactly what the snippet-pack window above also does. So the last line in the window
#   carrying the adapter's own fields decides, and its own words go into the row's evidence.
#   Sets PI_STATE (that line's showing=/sel= pair, or "no line carrying sel=" when the window has none).
#   Returns 0 only when it says showing=true and sel>=0.
# THE COUNT AND THE BOOLEAN COME FROM ONE READER. Two rows publish "how many popup-pos lines carried items>=1" in their
# cell, and they wrote the grep themselves: the same expression as this file's, so the first time this file's predicate
# changes, those cells keep printing a number computed by a rule nothing maintains - wrong, and silently so. The count
# still travels; it just travels from the reader that answers the question.
#
# A FILE THAT COULD NOT BE READ IS NOT A COUNT OF ZERO. grep -c exits 1 when the pattern is simply absent, which is a
# reading, and 2 when the file could not be opened, which is not one. This returns 2 for the second and prints nothing,
# so a caller that wants to abstain can; a caller that prints the number never prints a zero it did not measure.
popup_items_lines() { # <logfile> -> count of popup-pos lines carrying items>=1 on stdout; 2 when the file was not read
  [ -r "$1" ] || return 2
  local n rc
  n=$(grep -c 'popup-pos .*items=[1-9]' "$1" 2>/dev/null); rc=$?
  case $rc in
    0|1) printf '%s' "${n:-0}"; return 0 ;;
    *) return 2 ;;
  esac
}

popup_commit_state() { # logfile fromline
  local f=$1 from=$2 win
  win=$(tail -n +$((from + 1)) "$f" 2>/dev/null)
  PI_STATE=$(printf '%s\n' "$win" | grep 'sel=' | tail -1 | grep -o 'showing=[a-z]*\|sel=-\{0,1\}[0-9]*' | tr '\n' ' ')
  PI_STATE=${PI_STATE% }
  [ -n "$PI_STATE" ] || PI_STATE="no line carrying sel="
  printf '%s' "$PI_STATE" | grep -q 'showing=true' && printf '%s' "$PI_STATE" | grep -Eq 'sel=[0-9]+' && return 0
  return 1
}

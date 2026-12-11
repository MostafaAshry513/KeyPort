# ready.inc.sh - the cold-start race, in one place: "the editor has taken a character, and the document is empty".
#
# WHY THIS IS AN INCLUDE. Run 48569875649's R06 block typed 'left' after a cold start and the editor kept 'ft': the two
# leading characters went nowhere. The same row code on the same APK kept all four in run 48550500642, so the loss is the
# fixture typing before the editor accepted input, not the product dropping keys - but a row cannot say that unless it
# has established the precondition first, and a second copy of this wait in another script is how two scripts drift into
# disagreeing about what "ready" means.
#
# WHAT IT NEEDS FROM THE CALLING SCRIPT: txt (types text), ctrl (a named key combination), status (the dump's "Ln N,
# Col M" line) and adb. Every script that runs rows against the editor defines all four.
#
# edready returns 0 once the editor has taken a character AND has been reset to an empty document, 1 when it never did.
# The reset is Ctrl+A then delete; the rows that use this one assert on the buffer they read after it, so a reset that
# did not empty the document shows up in the next read rather than being assumed here.

col() { status "$1" | sed -E 's/.*Col ([0-9]+).*/\1/'; }

# READY_ATTEMPTS is how many probe characters it took before the editor accepted one: 1 on a warm editor, more when the
# cold start is slow, 12 when it never took one. It is set on EVERY call and it is the only thing a caller may read for
# timing - the return value stays 0/1, because qa_features.sh tests it in `if` and `&&` and a helper that starts returning
# a count where its callers test success quietly breaks every one of them. Read it in the same shell: `edready` called
# inside $( ) would lose the assignment, exactly like any other variable set in a subshell.
READY_ATTEMPTS=0

edready() { # cold-start race: retry until the editor really accepts a char, then reset to an empty doc
  local i; READY_ATTEMPTS=0
  for i in $(seq 1 12); do
    READY_ATTEMPTS=$i
    txt "a"
    [ "$(col edr)" = 2 ] && { ctrl a; adb shell input keyevent 67; sleep 0.5; return 0; }
    sleep 1
  done
  return 1
}

# DURATIONS, SO A COLD START'S COST IS A READING AND NOT AN IMPRESSION. A fixture that waits for state still takes
# minutes, and nothing in the ledger said where they went: the same two cold starts cost ~8.4 minutes a run and no cell
# carried a number. ms() is the clock and since() turns a start reading into the "12s.4" a cell can print. Neither
# decides anything - they report - so a row's verdict cannot depend on them.
ms() { date +%s%3N; }
since() { local d=$(( $(ms) - ${1:-0} )); printf '%ds.%d' $(( d / 1000 )) $(( (d % 1000) / 100 )); }

# THE WELCOME PANEL IS PART OF THE COLD START, SO ITS DISMISSAL LIVES HERE. It was inline in run_f01_f22.sh and the
# caret arm needs it for the same reason that file does: a row that types into the editor has to know the panel is
# gone first, and it loops on the dump rather than on a sleep. One copy, two callers.
dismiss_welcome() { # $1 = dump name; prints nothing on stdout (the exit code is the answer)
  local n=0
  texts "$1" >/dev/null
  while grep -q "Don.t show this again" "$OUT/$1.xml"; do
    # OVERLAY_UP IS THE CALLER'S SENTENCE AND MOST CALLERS DO NOT SET IT. Before kp-178 the twelve members that now
    # source this file for fresh() carried their own dismiss_welcome and printed the sentence themselves; moving the
    # function into the lib left the sentence behind, so the tap-failure path printed "  (dump s3.xml)" with the reason
    # missing. The default keeps the sentence where a caller has one and supplies it where a caller has none.
    [ $n -ge 3 ] && { echo "  ${OVERLAY_UP:-the welcome overlay did not close after 3 taps, so the editor was never reached} (dump $1)" >&2; return 1; }
    tapt "${1}_w$n" "Don.t show this again" || { echo "  overlay tap failed (dump $1)" >&2; return 1; }
    sleep 2; n=$((n+1)); texts "$1" >/dev/null
  done
  return 0
}

# ---------------------------------------------------------------------------------------------------------------------
# fresh(): THE COLD START, AND IT CAN FAIL.
#
# WHAT WAS WRONG. Every row script carried its own copy, and every copy ended with `sleep 1` - so the function returned 0
# whether the editor appeared on the first iteration or never appeared at all. A caller could not tell "the app was ready"
# from "the app never became ready", and the row then measured a screen that was never ready: a cold-start failure became a
# product FAIL, or a PASS on whatever happened to be on screen. Proven host-side before this change: with the loop cut to
# three iterations and a stub that never shows the status bar, fresh() returned 0 after 6s, the same as a warm start.
#
# THE SHAPE NOW. The wait is bounded by the clock, not by an iteration count, because an iteration is a uiautomator dump
# and a dump on a 12 MB tab takes longer than the sleep it sits next to - the same "30" meant ~60s on an empty editor and
# minutes on a large file. It returns 1 when it exhausts, and it sets three readings the caller can print:
#   FRESH_SECONDS     how long the cold start took, to a tenth
#   FRESH_ITERATIONS  how many dumps it took
#   FRESH_FAILED      the sentence to use when it gave up, empty when it did not. lib/row_cells.inc.sh turns that sentence
#                     into NO-SIGNAL for every row emitted after a failed cold start, so a caller that ignores the return
#                     value cannot write a verdict about a screen that never arrived.
fresh() { # [clear] : force-stop (and optionally clear data), start, wait for the editor, bounded by time
  local deadline=$(( $(date +%s) + ${FRESH_TIMEOUT:-90} )) i=0
  FRESH_SECONDS=0; FRESH_ITERATIONS=0; FRESH_FAILED=""
  local t0=$(date +%s)
  adb shell am force-stop "$PKG"
  [ "${1:-}" = clear ] && { adb shell pm clear "$PKG" >/dev/null; sleep 1; }   # the pause some members had between clear and start
  command -v storage_grant >/dev/null 2>&1 && storage_grant >/dev/null   # a clear revokes it, the picker needs it
  adb shell am start -n "$PKG/.MainActivity" >/dev/null
  while [ "$(date +%s)" -lt "$deadline" ]; do
    i=$((i+1))
    sleep 1
    if texts boot 2>/dev/null | grep -qE 'Ln [0-9]+, Col|Welcome'; then
      FRESH_ITERATIONS=$i; FRESH_SECONDS=$(( $(date +%s) - t0 ))
      sleep 1
      return 0
    fi
    if [ -s "${OUT:-}/boot.xml" ] && grep -q "isn't responding\|has stopped" "$OUT/boot.xml"; then
      tapt anr 'Wait|Close app|OK' >/dev/null 2>&1
      adb shell am start -n "$PKG/.MainActivity" >/dev/null
    fi
  done
  FRESH_ITERATIONS=$i; FRESH_SECONDS=$(( $(date +%s) - t0 ))
  FRESH_FAILED="the app never reached the editor in ${FRESH_SECONDS}s over $i dump(s), so this row has no reading of the feature"
  return 1
}

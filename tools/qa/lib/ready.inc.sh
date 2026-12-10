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

# palette_rows.inc.sh - how many rows the palette had, and what a row may say about a palette that had none.
#
# WHY. r11a's two palette rows read FAIL on run 52011133547 while the app's own log said
# `palette key code=66 action=0 mode=GIT rows=0 index=0` and then
# `palette enter mode=GIT index=0 of 0 row=<none> reason=no-row-at-index`. The palette opened on a Git panel with no entries,
# so there was no row to open and nothing to open it with. A row that writes FAIL there reports a product defect nobody
# measured - the same family as the empty-pane and missed-tap abstentions this script already carries.
#
# THREE STATES, AND ONLY ONE OF THEM IS A VERDICT:
#   the dump was not written        -> NO-SIGNAL naming the dump: nothing was read at all
#   the palette line is missing     -> NO-SIGNAL: the count was never recorded, so nothing is known
#   rows=0                          -> NO-SIGNAL naming mode=<MODE> rows=0: no row existed to measure
#   rows>0, subject absent          -> FAIL: the palette had rows and this one was not among them
#   rows>0, subject present         -> ok
#
# PALETTE_ROWS_SABOTAGE=1 turns the rows=0 abstention back into the FAIL it replaced, so the self-test can show which case
# refuses it. A guard that cannot fail in the other direction is invisible.

palette_rows_count() { # logfile [mode] -> the row count from the last "palette key ... mode=<mode> rows=N", or nothing
  local f=${1:-} mode=${2:-GIT}
  [ -f "$f" ] || return 1
  grep -oE "palette key .*mode=${mode} rows=[0-9]+" "$f" 2>/dev/null | tail -1 \
    | sed -nE 's/.*rows=([0-9]+).*/\1/p'
}

palette_verdict() { # ROWS DUMPNAME MODE DUMP_OK SUBJECT_OK [REMOTE_OK] [REMOTE_WHY] -> ok | fail:<sentence> | nosignal:<sentence>
  local rows=${1:-} dump=${2:-} mode=${3:-GIT} dok=${4:-0} sok=${5:-0} rok=${6:-} rwhy=${7:-}
  # THE REMOTE COMES FIRST, because it is the reason the other states exist. The Git panel reads remoteFs.cwd and nothing else
  # (MainActivity.kt:2674-2678), so when the server folder was never opened the palette's zero rows are a consequence of an
  # empty directory rather than a reading of the panel - and a cell that says "rows=0" without saying that sends the next
  # reader after the palette.
  if [ "$rok" = "0" ]; then
    printf 'nosignal:%s' "${rwhy:-the server folder the panel reads was never opened, so the palette had no directory behind it}"
    return 0
  fi
  if [ "$dok" != 1 ]; then
    printf 'nosignal:%s was not written, so neither the palette nor its row was read' "$dump"; return 0
  fi
  if [ "$rows" = "" ]; then
    printf 'nosignal:no palette key line with mode=%s rows= was written in this row window, so the row count was never recorded' "$mode"; return 0
  fi
  if [ "$rows" -eq 0 ]; then
    if [ "${PALETTE_ROWS_SABOTAGE:-0}" = 1 ]; then
      printf 'fail:the palette opened with mode=%s rows=0 and this was written as a verdict (PALETTE_ROWS_SABOTAGE=1)' "$mode"; return 0
    fi
    printf 'nosignal:the palette opened with mode=%s rows=0 - it had no row at all, so no row could be opened and the subject this row measures was never reached' "$mode"; return 0
  fi
  if [ "$sok" = 1 ]; then printf 'ok'; return 0; fi
  printf 'fail:the palette had %s row(s) in mode=%s and the subject this row measures was not in %s' "$rows" "$mode" "$dump"
}

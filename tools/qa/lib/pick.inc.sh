#!/usr/bin/env bash
# pick.inc.sh - one candidate, or a refusal that names them all.
#
# WHY THIS EXISTS
#   Three readers in the tree chose among files with `... | head -1`: the release row's APK, and the two APKs the
#   overlay-IME row installs. A `head -1` cannot tell you it saw two, so the row measures whichever the directory order
#   put first and its evidence says nothing about the choice. gate_entry_check had the same shape with namelist()[0] and it
#   cost a refresh: the archive held ten ledgers, the reader opened gap/results.md, and gate_walk was judged against
#   gap_rows' counts and reported as stale. Nothing was wrong with the entry.
#
# THE RULE
#   One candidate: print it, return 0. More than one: print the refusal on stderr naming every candidate, return 3 - a
#   REFUSAL is not a failure to read, and it used to share 2 with that. None: return 1 and print nothing - a missing file is
#   the caller's own subject, and a refusal there would be noise on every run that has no artifact yet.
#   2 IS RESERVED FOR "THE LIST COULD NOT BE READ" and this function never returns it: it is handed a list, so only a caller
#   that built one can say the building failed, and it passes 2 through. That is what makes the three answers tellable apart
#   at the call site: 1 the artifact is not there, 2 nobody looked, 3 there was more than one and this reader will not choose.

pick_one() { # <label> <candidate>... : 0 one, 1 none, 3 refused (2 is the caller's own unreadable list)
  local label=$1; shift
  if [ "$#" -eq 0 ]; then return 1; fi
  if [ "$#" -eq 1 ]; then printf '%s\n' "$1"; return 0; fi
  { printf 'refusing: %s has %d candidates and this reader will not choose between them: ' "$label" "$#"
    printf '%s ' "$@"; printf '\n'; } >&2
  # SABOTAGE=1 puts the old shared code back so pick_selftest.sh can prove this line is what keeps a refusal out of 2.
  [ "${SABOTAGE:-0}" = 1 ] && return 2
  return 3
}

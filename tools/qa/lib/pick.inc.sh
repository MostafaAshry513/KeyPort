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
#   One candidate: print it. More than one: print the refusal on stderr, naming every candidate, and return 2 so the caller
#   stops instead of guessing. None: return 1 and print nothing - a missing file is the caller's own subject, and a refusal
#   there would be noise on every run that has no artifact yet.

pick_one() { # <label> <candidate>...
  local label=$1; shift
  if [ "$#" -eq 0 ]; then return 1; fi
  if [ "$#" -eq 1 ]; then printf '%s\n' "$1"; return 0; fi
  { printf 'refusing: %s has %d candidates and this reader will not choose between them: ' "$label" "$#"
    printf '%s ' "$@"; printf '\n'; } >&2
  return 2
}

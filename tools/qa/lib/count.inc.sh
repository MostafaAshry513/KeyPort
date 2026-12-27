# count.inc.sh - count matches in a file that has to be READ before it is counted.
#
# THE RULE THIS FILE STATES ONCE, FOR THE WHOLE QA TREE: a helper whose failure is discarded must not be able to make a
# row pass. A row that cannot read its subject says so in the cell - NO-SIGNAL naming the file - and never reports the
# number a failed read happens to look like.
#
# WHY THIS EXISTS
#   `adb shell grep -c PATTERN FILE || true` prints NOTHING when the read itself fails - the file is not there, adb died,
#   the device dropped - and an empty value reads as 0 in every comparison a row makes. In the rows that count something a
#   document must NOT contain, 0 IS the pass condition: SETTINGS-IME-TERM, SETTINGS-FOCUS-TREE and SETTINGS-FOCUS-PANEL all
#   went green in run 3 on a read that could have failed and said so with the same number as a clean document. The same
#   shape is `grep -c ... "$OUT/x.xml" || true`, where a dump that failed leaves an empty file and the count reads 0.
#
# CONTRACT
#   dev_count VAR PATTERN DEVFILE   pull DEVFILE to $OUT/count-<name>.txt, strip CR, count PATTERN in it locally.
#                                   0 = the file came back: VAR holds the count (0 when nothing matched).
#                                   1 = it did not: VAR is left EMPTY and COUNT_WHY says which part failed.
#                                   Never sets VAR to 0 on a failed read.
#   xml_count VAR PATTERN XMLFILE   the same for a dump already on disk: a missing or empty file is a failed read, not a 0.
#   COUNT_WHY                       why the last count failed; empty after a success.
COUNT_WHY=""
_count_local() { # $1 pattern, $2 file; echoes the line count, or fails and says what came back
  local f=$2 n
  [ -s "$f" ] || { COUNT_WHY="$f is empty or absent, so there is no count of '$1' in it"; return 1; }
  n=$(grep -cE -- "$1" "$f" 2>/dev/null)
  case "$n" in ''|*[!0-9]*) COUNT_WHY="the count of '$1' in $f came back as '${n:-nothing}'"; return 1;; esac
  printf '%s\n' "$n"; return 0
}
dev_count() { # VAR PATTERN DEVFILE
  local var=$1 pat=$2 dev=$3 out n
  COUNT_WHY=""
  out="$OUT/count-$(printf '%s' "$dev" | tr '/' '_')"
  if ! adb exec-out cat "$dev" > "$out.raw" 2>/dev/null; then
    COUNT_WHY="the read of $dev did not come back (adb exec-out cat failed), so there is no count of '$pat'"
    eval "$var="; rm -f "$out.raw"; return 1; fi
  if [ ! -s "$out.raw" ]; then
    COUNT_WHY="the read of $dev came back empty, so there is no count of '$pat'"
    eval "$var="; rm -f "$out.raw"; return 1; fi
  tr -d '\r' < "$out.raw" > "$out"; rm -f "$out.raw"
  if ! n=$(_count_local "$pat" "$out"); then eval "$var="; return 1; fi
  eval "$var=\$n"; return 0
}
# dcnt FILE PATTERN [EXTRA_FLAGS] - the same question as xml_count, in the form that ECHOES its answer, for a caller that
# reads it with `X=$(dcnt ...)`. It lived in tools/qa/gap_rows.sh, where it was written for that file's own rows; pty_rows.sh
# calls it too and could not see it, so `CS=$(dcnt "$OUT/g0.xml" 'Close settings')` was a status-127 whose answer was an
# empty string, and a row comparing that number would have judged a screen nobody read. A counter belongs here, not in the
# first script that needed one. It prints NOTHING when the file was not written (return 1), which is why every caller has to
# treat an empty answer as an abstention rather than a 0.
dcnt() { # file pattern [extra flags] -> occurrence count, or nothing when the file was not written
  local f="$1" pat="$2" fl="${3:-o}"
  [ -s "$f" ] || return 1
  grep -"$fl" -- "$pat" "$f" | wc -l
}

xml_count() { # VAR PATTERN XMLFILE
  local var=$1 pat=$2 f=$3 n
  COUNT_WHY=""
  if [ ! -s "$f" ]; then
    COUNT_WHY="$f is empty or absent, so there is no count of '$pat' in it (a dump that failed leaves it empty)"
    eval "$var="; return 1; fi
  if ! n=$(_count_local "$pat" "$f"); then eval "$var="; return 1; fi
  eval "$var=\$n"; return 0
}

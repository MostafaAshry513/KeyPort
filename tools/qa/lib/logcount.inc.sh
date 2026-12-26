# Counting lines out of the streaming logcat capture ($OUT/logcat-full.txt).
#
# WHY A MARK IS REQUIRED. The capture is never cleared between phases, so a count taken over the whole file silently
# includes every earlier phase. A row that passed because an earlier phase wrote the line would be worse than the red
# it replaced: a check that cannot see its own subject. So `logcount` refuses to count without a mark - it prints
# REFUSED, which cannot satisfy an integer comparison at the call site - and the one deliberate whole-file form is
# called `logcount_whole`, so a reader sees the exception at the call site instead of inferring it.
#
# The ring buffer is not an option: `adb logcat -d` rotates in seconds under GMS spam on this image (19,116 lines in
# 40s in gate 47824214907), which is what made R15TAB-DOCK alternate and what would have made the LINK rows alternate.

logmark() { wc -l < "${OUT:?OUT is not set}/logcat-full.txt" 2>/dev/null | tr -d ' '; }

logcount() { # <pattern> <mark>: matching lines from the mark onwards. No mark, no count.
  local pat=${1:-} mark=${2:-} n
  if [ -z "$pat" ] || [ -z "$mark" ]; then echo "REFUSED"; return 0; fi
  n=$(tail -n "+$(( mark + 1 ))" "$OUT/logcat-full.txt" 2>/dev/null | grep -c -- "$pat")
  echo "${n:-0}"
}

logcount_whole() { # <pattern>: the whole capture, only for a line the app writes once per run.
  local pat=${1:-} n
  if [ -z "$pat" ]; then echo "REFUSED"; return 0; fi
  n=$(grep -c -- "$pat" "$OUT/logcat-full.txt" 2>/dev/null)
  echo "${n:-0}"
}

# TELLING "NO MATCH" FROM "COULD NOT READ" - the whole point of the ratchet.
# `grep -c` exits 0 with a count, 1 when it selected no line, and >1 when the read itself failed. Every count in this tree
# was written `$(grep -c ... 2>/dev/null || true)` with `${var:-0}` on top, which turns all three into 0 - so a capture
# that never opened reads as "the app logged nothing" and the row reports a product fact it never observed. The two forms
# above still do that (they print ${n:-0}); this one does not. It sets two globals instead of printing, because the caller
# owns the verdict and needs both halves: LC_N is the count, and LC_WHY is the sentence a row must carry INSTEAD of a
# verdict when the read failed. A successful read that selected nothing is LC_N=0 with LC_WHY empty, which is a reading.
logcount_capture() { # <pattern> <mark|-> ; sets LC_N and LC_WHY; returns 1 when the read failed
  local pat=${1:-} mark=${2:-} rc=0 n
  LC_N=0; LC_WHY=""
  if [ -z "$pat" ]; then
    LC_WHY="no pattern was given, so there was nothing to count in the capture"
    return 1
  fi
  if [ ! -s "${OUT:?OUT is not set}/logcat-full.txt" ]; then
    LC_WHY="the logcat capture $OUT/logcat-full.txt was not written or is empty, so there was no log to count in"
    return 1
  fi
  if [ "$mark" = "-" ]; then
    n=$(grep -c -- "$pat" "$OUT/logcat-full.txt" 2>/dev/null) || rc=$?
  else
    case "$mark" in ''|*[!0-9]*) LC_WHY="the mark '$mark' is not a line number, so there is no window to count in"; return 1 ;; esac
    n=$(tail -n "+$(( mark + 1 ))" "$OUT/logcat-full.txt" 2>/dev/null | grep -c -- "$pat") || rc=$?
  fi
  case "$rc" in
    0) LC_N=$n ;;
    1) LC_N=0 ;;   # a read that succeeded and selected no line: a reading, not a failure
    *) LC_WHY="counting '$pat' in the logcat capture failed (grep exit $rc), so a zero here would be the instrument, not the app"
       return 1 ;;
  esac
  return 0
}

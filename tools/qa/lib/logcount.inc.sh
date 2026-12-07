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

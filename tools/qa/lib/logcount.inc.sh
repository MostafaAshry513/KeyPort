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

# THE SAME TWO ANSWERS FOR A FILE THAT IS NOT THE LOGCAT: a uiautomator dump, a bounded window, an artifact a helper wrote.
# `A=$(grep -c 'Paused at line 5' "$OUT/dbg9a.xml" 2>/dev/null || true); A=${A:-0}` reads a dump that was never written as
# "the screen does not say it", which is the same collapsed zero logcount_capture exists for - and it is the most common way
# a row ends up judging nothing at all.
#
# FOUR STATES, FOUR SENTENCES, because in the code this replaces they are one number:
#   1. the dump was never written          -> "$f was never written"
#   2. it was written and is empty         -> "$f was written and is empty"
#   3. it was written, read, no match      -> LC_N=0 with no reason: a READING, and the only one of the four that is
#   4. the read itself failed              -> "counting ... failed (grep exit N)"
#
# STATE 2 IS A CHOICE THE CALL SITE MAKES, AND IT MAKES IT IN WORDS. A dump that holds nothing has no node to count; a log
# that holds nothing has simply not said the thing yet, and a grant that did not take effect makes the capture command SUCCEED
# and print nothing - so for those the empty file IS the reading of zero, and refusing it would turn the red the row exists to
# produce into an abstention. The two answers are one function with an explicit flag rather than two functions with opposite
# semantics, because the next person would pick between two names blind. The rule behind both: the tool's state decides
# whether there was a read, and the content decides the number.
count_read() { # [--empty-is-zero] <file> <pattern> ; sets LC_N and LC_WHY; returns 1 unless the read happened
  local empty_zero=0 f pat rc=0 n
  if [ "${1:-}" = "--empty-is-zero" ]; then empty_zero=1; shift; fi
  f=${1:-}; pat=${2:-}
  LC_N=0; LC_WHY=""
  if [ -z "$pat" ]; then LC_WHY="no pattern was given, so there was nothing to count in the file"; return 1; fi
  if [ -z "$f" ]; then LC_WHY="no file was given, so there was nothing to read"; return 1; fi
  if [ ! -e "$f" ]; then LC_WHY="$f was never written, so there was nothing in it to count"; return 1; fi
  if [ ! -s "$f" ]; then
    if [ "$empty_zero" = 1 ]; then LC_N=0; return 0; fi   # read, and it holds nothing: a reading of zero, because the caller said so
    LC_WHY="$f was written and is empty, so there is no node in it to count"; return 1
  fi
  n=$(grep -c -- "$pat" "$f" 2>/dev/null) || rc=$?
  case "$rc" in
    0) LC_N=$n ;;
    1) LC_N=0 ;;   # read, and the file does not carry the pattern: a reading
    *) LC_WHY="counting '$pat' in $f failed (grep exit $rc), so a zero here would be the instrument, not the file"
       return 1 ;;
  esac
  return 0
}

# THE SAME STATES FOR AN OCCURRENCE COUNT. `grep -o ... | wc -l` counts occurrences where `grep -c` counts lines, and a
# uiautomator dump is one line - so the rows that ask "how many nodes carry this" need this form. A separate function rather
# than a flag, because the two answers differ on the same file and a caller that wanted one and got the other would be
# judging a number it did not ask for. (The empty-file choice IS a flag, on both, because that decision belongs to the call
# site: see count_read().)
count_occurrences() { # [--empty-is-zero] <file> <pattern> ; sets LC_N and LC_WHY; returns 1 unless the read happened
  local empty_zero=0 f pat rc=0 n
  if [ "${1:-}" = "--empty-is-zero" ]; then empty_zero=1; shift; fi
  f=${1:-}; pat=${2:-}
  LC_N=0; LC_WHY=""
  if [ -z "$pat" ]; then LC_WHY="no pattern was given, so there was nothing to count in the file"; return 1; fi
  if [ -z "$f" ]; then LC_WHY="no file was given, so there was nothing to read"; return 1; fi
  if [ ! -e "$f" ]; then LC_WHY="$f was never written, so there was nothing in it to count"; return 1; fi
  if [ ! -s "$f" ]; then
    if [ "$empty_zero" = 1 ]; then LC_N=0; return 0; fi   # read, and it holds nothing: a reading of zero, because the caller said so
    LC_WHY="$f was written and is empty, so there is no node in it to count"; return 1
  fi
  n=$(grep -o -- "$pat" "$f" 2>/dev/null | wc -l | tr -d ' ') || rc=$?
  case "$rc" in
    0) LC_N=${n:-0} ;;
    1) LC_N=0 ;;
    *) LC_WHY="counting occurrences of '$pat' in $f failed (grep exit $rc), so a zero here would be the instrument, not the file"
       return 1 ;;
  esac
  return 0
}

# A BYTE COUNT TAKEN ON THE DEVICE IS A READ TOO, and it fails in three ways the shell collapses into one:
#   `DEV=$(adb shell "wc -c < /sdcard/x" | tr -dc '0-9'); DEV=${DEV:-0}`
# gives 0 when adb could not run, 0 when the file is not there, 0 when wc could not read it, and 0 when the file really is
# empty. The rows that use this pattern call the result a precondition ("read from the device: notes.md is $DEV bytes
# there"), so a failed measurement was reported as a fact about the fixture. The reason names the device path, because that
# is what could not be measured - not the capture the harness streams and not the ledger the row writes.
dev_bytes() { # <device path> ; sets LC_N and LC_WHY; returns 1 unless the measurement happened
  local p=${1:-} out rc=0
  LC_N=0; LC_WHY=""
  if [ -z "$p" ]; then LC_WHY="no device path was given, so there was nothing to measure"; return 1; fi
  out=$(${ADB:-adb} shell "wc -c < '$p'" 2>/dev/null) || rc=$?
  out=$(printf '%s' "$out" | tr -dc '0-9')
  if [ "$rc" -ne 0 ]; then
    LC_WHY="asking the device for the size of $p failed (adb exit $rc), so its byte count is not known"
    return 1
  fi
  if [ -z "$out" ]; then
    LC_WHY="$p could not be measured on the device - no byte count came back, so the file is not there or wc could not read it"
    return 1
  fi
  LC_N=$out
  return 0
}

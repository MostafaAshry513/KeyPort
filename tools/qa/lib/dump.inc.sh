ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# dump.inc.sh - the one dump helper. Source it; do not define your own.
#
# WHY THIS EXISTS
#   uiautomator dump writes /sdcard/u.xml and LEAVES THE PREVIOUS FILE IN PLACE when it fails, which is what happens in the
#   second or two after a force-stop while the app is still coming up. Forty-nine row scripts in this tree each defined the
#   same helper -
#     dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml"; }
#   - which throws away the command's output and its exit status and then reads whatever is on the device. None checked the
#   exit status, none checked that the file was written, none compared timestamps, and because every script uses the same
#   path a failed dump could return the previous ROW's screen. Run 47727565939 measured it: r16r.xml, taken after the
#   restart, was byte-identical to r16pre.xml taken before the kill (md5 68b5be9d9f3e6ebea5abb1a84de1b0b0), and r2.xml was
#   identical to r1.xml. Every post-restart assertion in that run was certifying an image of the past.
#
#   Call sites are not countable by pattern: three filters on 317682a gave 46, 88 and 28, because a call whose artifact is
#   read on a later line and a call whose pipe runs over two lines each fall out of a different one. So the population here
#   is script-level, not a call-site census - and a call-site census waits for this helper's own dump-stats.txt, which counts
#   every call it makes.
#
# MIGRATION
#   Replace the script's own dump() with `. "$(dirname "$0")/lib/dump.inc.sh"` and leave the call sites alone - they pipe
#   the same content they always did. Then delete the local definition. A script that keeps a bare `uiautomator dump` call
#   still looks correct and is still wrong: it reads whatever is on the device, which may be the previous row's screen.
#   After the change `grep -n 'uiautomator dump' <script>` returns nothing but this include.
#
# WHAT IT GUARANTEES
#   A dump either returns the screen as it was when dump() was called, or returns nothing with a non-zero status and a
#   reason naming what failed. It cannot return an older image: the device file is deleted before every attempt, the local
#   file is emptied first so a failed attempt leaves an empty file rather than yesterday's, and what comes back has to be
#   non-empty, parse as a hierarchy, and carry an mtime no older than the moment the dump was asked for. A device that
#   cannot report that mtime, or its own clock, is a failure with its own reason ("no freshness proof") - never a pass.
#
# CONTRACT, AND WHY IT IS THE OLD ONE
#   dump NAME [PATH] prints the XML on success (as the helper it replaces did), writes $OUT/NAME.xml, returns 0
#                    on failure prints nothing, leaves $OUT/NAME.xml empty, returns 1. PATH names the device file for this
#                    call only, for the scripts that dump the foreground to fg.xml and the screen to u.xml in the same run;
#                    it defaults to DUMP_DEVICE_PATH and never changes it.
#   dump_to NAME     the same, without printing: for callers that only want the file
#   dump_reason      why the last dump failed, empty after a success
#   dump_stats       "dumps=N retries=R failures=F" for the run summary
#   $OUT/last-dump.txt  the last dump's outcome, as outcome<TAB>name<TAB>reason. For an emitter that writes a verdict from
#                    a count the row took in a subshell and cannot ask the caller whether the screen was read.
#   dump_last_ok     false when that last dump failed; dump_last_name / dump_last_reason name it and say why;
#                    dump_last_consume clears it once a row has reported it.
#   dump_row ID      names the row the following dumps belong to. $OUT/dump-stats.txt carries one line per dump -
#                    row=... dump=... outcome=ok|FAIL attempts=N retries=R reason=... - so a failure is attributed to the
#                    row that broke, not to the run. Defaults to the dump's own name, which in this tree is usually the row id.
#                    A dump that succeeded only after a retry reads reason=ok_recovered with the last failure in a separate
#                    recovered_from= field: one line, one verdict, and nothing for a grep to read both ways.
#   Printing the content rather than the path keeps every existing call site working - `texts` pipes the old helper's
#   output - so adopting this is a source line, not a rewrite of forty-nine scripts.
#
# A row uses it like this:
#   if ! dump s12 >/dev/null; then resn F19 "the palette row" "NO-SIGNAL: $(dump_reason)"; return; fi
#   n=$(grep -c 'Change-line-ending' "$OUT/s12.xml")
#
# ENVIRONMENT
#   DUMP_ATTEMPTS      attempts before failing (default 5)
#   DUMP_SETTLE        seconds between attempts (default 1)
#   DUMP_DEVICE_PATH   device path (default /sdcard/u.xml)
#   DUMP_ADB           adb command; defaults to the sourcing script's $ADB, resolved at call time, else `adb`. A test
#                      points this at a fake, which is why the self-test needs no device.
#   OUT                artifact directory; required, because a dump with no artifact directory is not evidence
#   DUMP_STATS         per-dump log (default $OUT/dump-stats.txt), one line per dump with its outcome and attempt count
#   hidekb             if the sourcing script defines it, it runs before each attempt, as the two scripts that had it did

# A DEVICE THAT CANNOT BE READ IS ONE FACT FOR THE WHOLE LEG. The helper names it on every failure and nothing above a
# single script reads it, so the marker is written here, where the exhaustion happens, and read by the install stop.
. "$(dirname "${BASH_SOURCE[0]}")/device_mark.inc.sh"

DUMP_ATTEMPTS=${DUMP_ATTEMPTS:-5}
DUMP_SETTLE=${DUMP_SETTLE:-1}
# A DUMP THAT NEVER RETURNS IS A THIRD FAILURE MODE, AND THE RETRY CANNOT SEE IT. The empty read the marker covers is a
# dump that writes nothing and exits 0. On the MB2 leg (2026-12-29) the same device then overran its extended TTL by 614
# seconds with the log frozen and an orphaned `adb shell uiautomator dump` (pid 2665716) that never returned at all - and
# for that one DUMP_ATTEMPTS never fires, because the FIRST call is still blocked, so the helper never reaches the code that
# writes a reason or the leg's marker. The timeout makes a wedged uiautomator a failed attempt like any other: same reason
# path, same retries, same marker, same stop.
# THE NUMBER IS DELIBERATE. The tests-lane preflight measured a healthy dump at 21,760 bytes returning in well under a
# second, so 25 s is generous by more than an order of magnitude and still catches a hang inside a leg's TTL. Worst case
# here is DUMP_ATTEMPTS x DUMP_TIMEOUT = 125 s for a dump that is wedged every time, against the 614 s the orphan cost.
DUMP_TIMEOUT=${DUMP_TIMEOUT:-25}
DUMP_DEVICE_PATH=${DUMP_DEVICE_PATH:-/sdcard/u.xml}
DUMP_REASON=
DUMP_LASTFAIL=
DUMP_ROW=${DUMP_ROW:-}
DUMP_TOTAL=0
DUMP_RETRIES=0
DUMP_FAILURES=0

dump_reason() { printf '%s\n' "$DUMP_REASON"; }
dump_stats()  { printf 'dumps=%d retries=%d failures=%d\n' "$DUMP_TOTAL" "$DUMP_RETRIES" "$DUMP_FAILURES"; }

dump_row() { DUMP_ROW=$1; }

# THE LAST DUMP'S OUTCOME, IN A FILE. A row reads its screen through a command substitution - `n=$(texts s57 | grep -c x)` -
# and a variable set inside that subshell never reaches the emitter that writes the verdict, so the emitter cannot ask the
# caller whether the screen it counted was ever read. It reads this file instead. Written in dump(), the one place that
# knows the outcome, so every caller of the helper gets it without doing anything, and a script that judges from a dump
# can no longer turn a failed one into a verdict about the product (run 48167159951: uiautomator died walking a 2 MB text
# node, every dump came back empty, and rows reported "app not running" and "first-line nodes 0" about a live app).
# One line, tab-separated: outcome<TAB>dump name<TAB>reason. A caller with no OUT has no evidence and writes nothing.
_dump_mark() { # name outcome reason
  [ -n "${OUT:-}" ] || return 0
  printf '%s\t%s\t%s\n' "$2" "$1" "$(printf '%s' "$3" | tr '\t\n' '  ')" > "${DUMP_LAST:-$OUT/last-dump.txt}" 2>/dev/null || true
}

# The same fact, in the shape an emitter asks for it: `dump_last_ok || resn ID WHAT "..."` reads as a sentence. No marker
# file yet (a row that never dumped) is ok, because there is nothing to overrule.
dump_last_ok()     { [ "$(cut -f1 "${DUMP_LAST:-${OUT:-}/last-dump.txt}" 2>/dev/null)" != FAIL ]; }
dump_last_name()   { cut -f2 "${DUMP_LAST:-${OUT:-}/last-dump.txt}" 2>/dev/null; }
dump_last_reason() { cut -f3 "${DUMP_LAST:-${OUT:-}/last-dump.txt}" 2>/dev/null; }
# The failure belongs to the row that took the dump, so it is reported once and cleared. Without this a later row that
# judges from a log line and takes no dump of its own inherits the previous row's failure and reads as unmeasured
# (fix owner's review of patch 08). The direction was safe - it could only turn a PASS into NO-SIGNAL - but a row that
# was never broken should not look it.
# WHICH FILE IS OPEN IS THE TAB, AND THE TAB'S NAME LIVES IN ITS CONTENT-DESC: "Close tab <name>".
# ONE OWNER FOR FOUR CALLERS. This test was copied verbatim into bigfile_rows.sh:243, persist_rows.sh:177 and
# remote_open_probe.sh:125, and the ANR cell needed a fifth copy - which is the shape this tree keeps paying for: two
# implementations of one question, and nothing that makes them agree. It is a dump reader, so it lives beside the other
# dump readers, and every caller already sources this file.
# LIMIT, stated rather than hidden: the name is matched inside a quoted content-desc, so a fixture name carrying a quote
# or an XML-escapable character would not match. The four names in the tree are plain; a name that is not would need
# unescaping here rather than a special case at the call site.
tab_open() { # $1 = a dump name (resolved under $OUT) or a path to a .xml; $2 = the tab's name
  local f=${1:-}
  case "$f" in *.xml) ;; *) f="${OUT:-}/$f.xml" ;; esac
  grep -q "content-desc=\"Close tab $2\"" "$f" 2>/dev/null
}

dump_last_consume() { : > "${DUMP_LAST:-${OUT:-}/last-dump.txt}" 2>/dev/null; }

_dump_log() { # name outcome attempts
  [ -n "${OUT:-}" ] || return 0
  local f=${DUMP_STATS:-$OUT/dump-stats.txt} why
  # One line per dump, naming the row: a stats file that only totals a run cannot say which row a failure broke.
  # A success carries ONE verdict. Writing the last failed attempt's reason onto a successful line reads as a failure to
  # anyone grepping reason= and as a success to anyone grepping outcome=, so a retried success says ok_recovered and puts
  # the failure it recovered from in its own field.
  case "$2" in
    ok) if [ "$3" -gt 1 ] && [ -n "${DUMP_LASTFAIL:-}" ]; then
          why="reason=ok_recovered recovered_from=${DUMP_LASTFAIL// /_}"
        else
          why="reason=ok"
        fi ;;
    *)  why="reason=${DUMP_REASON// /_}" ;;
  esac
  mkdir -p "$(dirname "$f")" 2>/dev/null || true
  { printf 'row=%s dump=%s outcome=%s attempts=%s retries=%s %s\n' \
      "${DUMP_ROW:-$1}" "$1" "$2" "$3" "$(( $3 - 1 ))" "$why" >> "$f"; } 2>/dev/null || true
}

# THE REASON OUTLIVES THE SUBSHELL THAT SAW IT. DUMP_LASTFAIL is a shell variable, and the way rows read a screen is
# `TXT=$(texts name)` - a subshell - so the variable a failed dump set is gone by the time the row decides what to say.
# That is why run after run reported "the screen could not be read" and never the reason the helper had already written:
# on 2026-12-27 a row lost 30 consecutive dump failures to it, and the run had to be rebuilt to ask a question the
# instrument had answered 30 times. So the first reason is also kept in $OUT/dumpfail-<name>.txt, which a subshell cannot
# swallow, and dump_why reads it. First, not last: the first failure is what the retries were trying to get past.
_dump_why_keep() { # NAME
  [ -n "${OUT:-}" ] || return 0
  local f="${OUT}/dumpfail-$1.txt"
  [ -s "$f" ] && return 0
  printf '%s\n' "$DUMP_REASON" > "$f" 2>/dev/null || true
}

dump_why() { # NAME -> the first reason this dump name failed, or nothing when it never did
  [ -n "${OUT:-}" ] && [ -s "${OUT}/dumpfail-$1.txt" ] && cat "${OUT}/dumpfail-$1.txt"
  return 0
}

dump_to() { # NAME [DEVICE_PATH] : the screen into $OUT/NAME.xml, with nothing on stdout
  # ONE READER, TWO NAMES, AND THE IMPLEMENTATION IS THE QUIET ONE. This body used to be dump(), with dump_to() written as
  # `dump "$@" >/dev/null` underneath it - and a DUMP_SOURCE=file switch that called dump_to from inside dump. That is a
  # mutual recursion with no base case: six scripts set DUMP_SOURCE=file, so the first dump of each recursed until the
  # shell died of stack exhaustion (exit 139, "Segmentation fault (core dumped)", no case, no verdict) and the pairwise
  # matrix job read as a red test for six days. The switch is gone; the implementation lives here and dump() is the
  # wrapper that prints, which is what the 144 other callers already expected of it.
  local name=$1 dev=${2:-$DUMP_DEVICE_PATH} f=${OUT:-}/$1.xml attempt=0 t0 t1 msg rc=0 COMP="" t0s=$SECONDS
  local A=${DUMP_ADB:-${ADB:-adb}}
  DUMP_REASON=
  if [ -z "${OUT:-}" ]; then
    DUMP_REASON='OUT is not set, so there is nowhere to keep the evidence'
    return 1
  fi
  while [ "$attempt" -lt "$DUMP_ATTEMPTS" ]; do
    attempt=$((attempt + 1))
    DUMP_TOTAL=$((DUMP_TOTAL + 1))
    [ "$attempt" -gt 1 ] && DUMP_RETRIES=$((DUMP_RETRIES + 1))
    declare -F hidekb >/dev/null && hidekb
    rm -f "$f"
    # The device file goes first: a dump that writes nothing then cannot leave the previous screen behind, so the
    # existence check below is a freshness proof rather than a guess.
    $A shell rm -f "$dev" >/dev/null 2>&1
    t0=$($A shell date +%s 2>/dev/null | tr -d '\r')
    t0s=$SECONDS
    # THE TIMEOUT IS ON THE INVOCATION, NOT ON THE LOOP. timeout(1) kills the wedged child and answers 124; the branch below
    # names a hang, so a reader can tell it from an empty read without opening a process list.
    msg=$(timeout "$DUMP_TIMEOUT" $A shell uiautomator dump $COMP "$dev" 2>&1); rc=$?
    if [ "$rc" = 124 ]; then
      # A HANG, NAMED AS ONE. It is retried like any other failed attempt - a wedged uiautomator sometimes answers the next
      # time - but the sentence says what happened, and the attempt count and the window travel with it.
      DUMP_REASON="the dump did not return within ${DUMP_TIMEOUT}s (killed at the timeout, attempt $attempt of $DUMP_ATTEMPTS): uiautomator is wedged rather than answering an empty read, so this attempt was killed and the device held the call for the whole window"
      DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
      sleep "$DUMP_SETTLE"; continue
    fi
    if [ "$rc" -ne 0 ]; then
      local out; out=$(printf '%s' "$msg" | tr -d '\r' | head -1)
      # THE REASON NAMES ITSELF. Run 48237489497 wrote "the dump command failed: " fourteen times with nothing after the
      # colon - no exit status, no output, no attempt count - and it cost the whole R01B block: every row after it was
      # NO-SIGNAL and the 12 MB tab never opened. The exit status and whether uiautomator said anything at all are the two
      # facts that separate a timeout (it prints "could not get idle state") from a kill (it prints nothing).
      DUMP_REASON="the dump command failed (exit $rc after $((SECONDS-t0s))s, attempt $attempt of $DUMP_ATTEMPTS${COMP:+, compressed}): ${out:-no output at all from uiautomator}"
      DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
      # ASK FOR A SMALLER TREE ONCE. Empty output with a non-zero exit is what a killed uiautomator looks like, and
      # --compressed is the same screen with the per-node attributes dropped: on the 12 MB screen that is the difference
      # between a dump and no dump. One named attempt, not a silent retry loop.
      if [ -z "$out" ] && [ -z "$COMP" ]; then
        COMP="--compressed"; DUMP_REASON="$DUMP_REASON; asking again with --compressed"
        DUMP_LASTFAIL=$DUMP_REASON; continue
      fi
      sleep "$DUMP_SETTLE"; continue
    fi
    if ! $A shell test -s "$dev" >/dev/null 2>&1; then
      # EXIT 0 AND NO FILE IS NEVER A READING, AND THE TAIL IS WHERE THE REASON IS. On 2026-12-29 the device was answering
      # `java.lang.IllegalStateException: UiAutomationService ... already registered`, thrown from
      # registerUiTestAutomationService through UiAutomationShellWrapper.connect at DumpCommand.run: rc 0, nothing written,
      # the exception on stderr. The head of that stderr was read and the tail was not, so the words "already registered"
      # - the only words that name the cause - never reached a reason, and every reader downstream read an empty screen and
      # said "app not running" or "null root node". A hung dump that a supervisor killed leaves the accessibility service
      # registered, so every dump after it inherits the corpse: this is the mode that made a whole night of walks NO-SIGNAL.
      local tail out; out=$(printf '%s' "$msg" | tr -d '\r' | grep -v '^$' | tail -2 | tr '\n' ' ' | tr -s '[:space:]' ' ')
      tail=$(printf '%s' "$msg" | tr -d '\r')
      DUMP_REASON="uiautomator exited 0 and wrote no dump to $dev: ${out:-no output at all from uiautomator}"
      DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
      # A NULL ROOT IS A RACE, NOT A VERDICT - AND IT IS POLLED, NOT COUNTED. 61 registered-but-never-fetched dumps in one
      # walk all sat within 12 s of an app kill, start or close transition: the window is being rebuilt while uiautomator
      # asks for it. A fixed count of retries is the wrong shape - three attempts is shorter than the measured 13 s tail and
      # would fail on exactly the pm-clear rows. So: poll for a root every DUMP_NULLROOT_POLL_MS until one comes back or
      # DUMP_NULLROOT_POLL_T seconds elapse, and RETURN THE MOMENT IT DOES. A dump that would have succeeded costs half a
      # second; a dump inside a 12-second app start waits exactly that long; a real wedge costs the full 15 s and then takes
      # the WEDGED branch. The waited time travels in the reason, so a row says how long it waited for its screen.
      case "$msg" in
        *"null root node returned by UiTestAutomationBridge"*)
          _nr_t0=$SECONDS
          _nr_deadline=$(( _nr_t0 + ${DUMP_NULLROOT_POLL_T:-15} ))
          _nr_got=0; _nr_win=""
          while [ "$SECONDS" -lt "$_nr_deadline" ]; do
            sleep "$(awk -v ms="${DUMP_NULLROOT_POLL_MS:-500}" 'BEGIN{printf "%.3f", ms/1000}')"
            $A shell rm -f "$dev" >/dev/null 2>&1
            $A shell uiautomator dump "$dev" >/dev/null 2>&1
            if $A shell test -s "$dev" >/dev/null 2>&1; then _nr_got=1; break; fi
            _nr_win=$($A shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')
          done
          _nr_waited=$(( SECONDS - _nr_t0 ))
          DUMP_WAITED=$_nr_waited
          if [ "$_nr_got" = 1 ]; then
            # THE DUMP SUCCEEDED, SO THE REASON MUST BE EMPTY. It used to keep the failure sentence and append the wait, and
            # rows that build their NO-SIGNAL text from dump_reason then reported a dump that HAD come back as "the screen
            # could not be read" - the poll worked and the row still abstained. The wait travels in DUMP_WAITED, which a row
            # can quote, and DUMP_REASON says nothing because nothing is wrong.
            DUMP_REASON=""
            t0=$($A shell date +%s 2>/dev/null | tr -d '\r')
            # fall through to the freshness proof and the read-back below
          else
            _nr_alive=0
            $A shell pidof app.keyport.ide >/dev/null 2>&1 && _nr_alive=1
            if [ "$_nr_alive" = 1 ] && [ -n "$_nr_win" ]; then
              command -v device_wedged_write >/dev/null 2>&1 && \
                device_wedged_write "$DUMP_REASON [no root in ${_nr_waited}s of polling; window list stable: $_nr_win; process alive]"
            fi
            DUMP_REASON="$DUMP_REASON [polled ${_nr_waited}s for a root every ${DUMP_NULLROOT_POLL_MS:-500}ms; none came back]"
            sleep "$DUMP_SETTLE"; continue
          fi ;;
        *) sleep "$DUMP_SETTLE"; continue ;;
      esac
      # NO TRAILING sleep/continue HERE. The null-root branch either falls through with a root in hand (the poll won) or
      # has already continued (the poll timed out). A shared `sleep; continue` after the esac would throw the successful
      # poll away and dump again, which is the whole wait spent for nothing.
      case "$tail" in
        *'already registered'*)
          # THE RECOVERY, AND ITS LIMIT. Kill the corpse once and retry: the service is re-registered by the next run, and a
          # single force-stop is what that needs. If it comes back with the same exception the device needs a REBOOT, and
          # this says so - the helper does not reboot anything, because a reboot is the supervisor's call, not a row's.
          if [ -z "${_DUMP_CORPSE_RETRIED:-}" ]; then
            _DUMP_CORPSE_RETRIED=1
            $A shell am force-stop com.github.uiautomator >/dev/null 2>&1
            $A shell pkill -f uiautomator >/dev/null 2>&1
            DUMP_REASON="uiautomator exited 0 and wrote no dump to $dev, and its accessibility service was already registered ($out): the corpse of an earlier dump was still registered, so it was killed and this is retried once"
            DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
            sleep "$DUMP_SETTLE"; continue
          fi
          DUMP_REASON="the device cannot dump until it is rebooted: uiautomator keeps answering 'already registered' ($out), and killing the process did not clear it, so every row below would measure nothing. A reboot is the supervisor's call, not a row's"
          DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
          break
          ;;
      esac
      sleep "$DUMP_SETTLE"; continue
    fi
    t1=$($A shell stat -c %Y "$dev" 2>/dev/null | tr -d '\r')
    # No proof is a failure, not a skipped check. A device that cannot answer date or stat leaves nothing to compare the
    # file against, and a check that quietly steps aside on that path certifies exactly the dumps it cannot vouch for.
    if [ -z "$t0" ] || [ -z "$t1" ]; then
      DUMP_REASON="no freshness proof: the device reported $( [ -z "$t0" ] && printf 'no clock time' || printf 'no mtime for %s' "$dev" ), so there is nothing to compare the file against and the dump is not evidence"
      DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
      sleep "$DUMP_SETTLE"; continue
    fi
    if [ "$t1" -lt "$t0" ] 2>/dev/null; then
      DUMP_REASON="the dump is older than the request (mtime $t1 is before $t0), so it is a screen from before the ask"
      DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
      sleep "$DUMP_SETTLE"; continue
    fi
    $A exec-out cat "$dev" > "$f" 2>/dev/null
    if [ ! -s "$f" ] || ! grep -q '<hierarchy' "$f" 2>/dev/null; then
      DUMP_REASON="what came back is not a hierarchy dump ($(wc -c < "$f" 2>/dev/null | tr -d ' ') bytes)"
      DUMP_LASTFAIL=$DUMP_REASON; _dump_why_keep "$name"
      sleep "$DUMP_SETTLE"; continue
    fi
    _dump_log "$name" ok "$attempt"
    _dump_mark "$name" ok ""
    rm -f "${OUT:-}/dumpfail-$name.txt" 2>/dev/null || true
    device_mark_clear   # the device answered, so the leg's marker is no longer true
    return 0
  done
  : > "$f"
  DUMP_FAILURES=$((DUMP_FAILURES + 1))
  _dump_log "$name" FAIL "$attempt"
  _dump_mark "$name" FAIL "$DUMP_REASON"
  # EXHAUSTED, NOT MERELY BAD ONCE. One empty dump on a 12 MB screen is a fact about that screen; every attempt in the
  # window failing is a fact about the device, and it is the leg's fact, so it outlives this process.
  device_mark_write "$name"
  return 1
}

dump() { # NAME [DEVICE_PATH] : the same read, with the file on stdout
  dump_to "$@" || return 1
  cat "${OUT:-}/$1.xml"
}

#!/usr/bin/env bash
# dump_selftest.sh - prove the dump helper refuses a dump that did not happen.
#
# WHY THIS EXISTS
#   A helper that returns the previous screen with a zero exit status is worse than no helper: every row that trusts it
#   certifies an image from before the thing it is testing. Run 47727565939 is the case - r16r.xml after the restart was
#   byte-identical to r16pre.xml taken before the kill. This test drives the four ways a dump fails against a fake adb and
#   asserts the helper refuses each one, names the reason, prints nothing and leaves an empty artifact; plus the two cases
#   that must succeed, one of them on the second attempt and reporting that it retried.
#
#   No device is needed: the fake adb is a file this test writes, and the property under test is the helper's decision.
#
# USAGE
#   bash tools/qa/dump_selftest.sh        exit 0 when every case behaves, 1 when one does not
set -u

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
INC=tools/qa/lib/dump.inc.sh
[ -f "$INC" ] || { echo "dump_selftest: $INC is missing"; exit 2; }

# PAYLOAD kind=synthetic assumption="adb's uiautomator dump writes the screen to /sdcard/u.xml and exec-out cat returns it, and the device path is the last argument of rm, test and stat alike - this is the adb contract the shipped code calls, not a screen any capture carries"
cat > "$tmp/adb" <<'FAKE'
#!/usr/bin/env bash
# fake adb: /sdcard/u.xml maps to $FAKE_STATE/u.xml; the device path is the last argument of rm, test and stat alike.
st=$FAKE_STATE
dev=$st/u.xml
map() { case "$1" in /sdcard/*) printf '%s\n' "$st/$(basename "$1")" ;; *) printf '%s\n' "$st/other" ;; esac; }
case "${1:-}" in
  shell)
    shift
    case "${1:-}" in
      rm)      if [ "$FAKE_MODE" = stale ]; then exit 0; fi; rm -f "$(map "${!#}")"; exit 0 ;;
      date)    [ "$FAKE_MODE" = dateempty ] && exit 0; date +%s; exit 0 ;;
      test)    [ -s "$(map "${!#}")" ] && exit 0 || exit 1 ;;
      am|pkill) : > "$st/killed"; exit 0 ;;
      stat)    [ "$FAKE_MODE" = statempty ] && exit 0; [ -e "$(map "${!#}")" ] || exit 1; stat -c %Y "$(map "${!#}")"; exit 0 ;;
      uiautomator)
        # THE LAST ARGUMENT IS THE PATH, because a compressed dump puts --compressed in front of it.
        out=$(map "${!#}")
        case "$FAKE_MODE" in
          # A KILLED uiautomator: non-zero exit and not one byte of output. That is what run 48237489497's fourteen
          # "the dump command failed: " lines were, and silentfail keeps it failing however hard the helper asks.
          silent)  [ "${3:-}" = "--compressed" ] && { printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>' > "$out"; exit 0; }; exit 1 ;;
          silentfail) exit 1 ;;
          failcmd) printf 'ERROR: could not get idle state.\n' >&2; exit 1 ;;
          nowrite) printf 'UI hierchary dumped to: /sdcard/u.xml\n'; exit 0 ;;
          stale)   printf 'UI hierchary dumped to: /sdcard/u.xml\n'; exit 0 ;;
          # A WEDGED uiautomator: it never returns and never writes. The MB2 leg's orphan (pid 2665716) was this, and the
          # retry loop cannot see it because the first call is still blocked - only a timeout on the invocation can.
          hang)    sleep 30; exit 0 ;;
          # THE CORPSE OF A KILLED DUMP: the accessibility service is still registered, so uiautomator exits 0, writes
          # nothing and puts the exception on stderr. This is the mode that made a night of walks read NO-SIGNAL.
          registered)
            if [ "${FAKE_REG_ONCE:-0}" = 1 ] && [ -e "$st/killed" ]; then printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>' > "$out"; exit 0; fi
            printf 'java.lang.IllegalStateException: UiAutomationService com.android.uiautomator.UiAutomationShellWrapper@6f2a1 already registered!\n\tat com.android.uiautomator.DumpCommand.run(DumpCommand.java:51)\n' >&2
            exit 0 ;;
          registered-once)
            if [ -e "$st/killed" ]; then printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>' > "$out"; exit 0; fi
            printf 'java.lang.IllegalStateException: UiAutomationService already registered!\n' >&2; exit 0 ;;
          slow)
            n=$(cat "$st/n" 2>/dev/null || echo 0)
            echo $((n + 1)) > "$st/n"
            if [ "$n" -lt 1 ]; then printf 'ERROR: could not get idle state.\n' >&2; exit 1; fi
            printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>' > "$out"; exit 0 ;;
          # THE RACE THE POLL EXISTS FOR: the app is restarting, so the dump exits 0 and writes nothing for a few asks and
          # then writes a whole screen. `late` is that, and it is a success on the ask that lands rather than on a count.
          late)
            n=$(cat "$st/n" 2>/dev/null || echo 0)
            echo $((n + 1)) > "$st/n"
            if [ "$n" -lt 3 ]; then printf 'UI hierchary dumped to: /sdcard/u.xml\n'; exit 0; fi
            printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>' > "$out"; exit 0 ;;
          # A COMPLETE DUMP WITH TRAILING WHITESPACE. Both of these are what a real dump looks like, and a reader that
          # compares the raw last bytes refuses them: that is every dump, on every row, at once.
          nl)   printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>\n' > "$out"; exit 0 ;;
          nlnl) printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>\n\n' > "$out"; exit 0 ;;
          # TRUNCATED: the header is there, the tree is not closed. This is the case the opening-tag check let through.
          trunc) printf '<hierarchy rotation="0"><node text="fresh" bounds="[0,0][1080,2400]"' > "$out"; exit 0 ;;
          *)       printf '<hierarchy rotation="0"><node text="fresh"/></hierarchy>' > "$out"; exit 0 ;;
        esac ;;
    esac ;;
  exec-out) cat "$(map "${!#}")" 2>/dev/null; exit 0 ;;
esac
exit 0
FAKE
chmod +x "$tmp/adb"

pass=0; fail=0
run() { # mode name [hidekb]
  OUTDIR=$tmp/out-$2; mkdir -p "$OUTDIR"
  HIDEKB=${3:-}
  OUT=$OUTDIR FAKE_STATE=$tmp/state-$2 FAKE_MODE=$1 DUMP_ADB="$tmp/adb" DUMP_SETTLE=0 DUMP_ATTEMPTS=${DA:-3} DUMP_ROOT_WAIT=${DRW:-0} DUMP_POLL=${DPOLL:-0} DUMP_TIMEOUT=${DT:-25} HIDEKB=$HIDEKB DUMP_ROW=${4:-} DUMP_PATH=${5:-} \
    bash -c '
      . "$1"
      if [ -n "$HIDEKB" ]; then hidekb() { echo ran >> "$OUT/hidekb.txt"; }; fi
      dump probe ${DUMP_PATH:-} > "$2/printed.txt" 2>&1; rc=$?
      dump_reason > "$2/reason.txt"; dump_stats > "$2/stats.txt"; exit $rc' \
    _ "$INC" "$OUTDIR"
  rc=$?
  REASON=$(cat "$OUTDIR/reason.txt")
  STATS=$(cat "$OUTDIR/stats.txt")
  PRINTED=$(cat "$OUTDIR/printed.txt" 2>/dev/null)
}
prep() { # name
  mkdir -p "$tmp/state-$1"
  # every case starts with a stale screen already on the device, because that is the state the defect reads
# PAYLOAD kind=synthetic assumption="a dump left on the device before a force-stop is still there afterwards, an hour old, because the defect this library guards is a reader that accepts a screen the app did not write in this run"
  printf '<hierarchy rotation="0"><node text="STALE FROM BEFORE THE KILL"/></hierarchy>' > "$tmp/state-$1/u.xml"
  touch -d '1 hour ago' "$tmp/state-$1/u.xml"
}
check() { # name condition
  if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1));
    echo "     rc=$rc reason=$REASON stats=$STATS"; echo "     printed=$(printf '%s' "$PRINTED" | head -c 120)"; fi
}

prep ok; run ok ok "" SB1a
# SABOTAGE=1 makes this case's condition false, so mutation_harness.py can prove the file is able to fail.
check 'a real dump succeeds, prints the screen and writes it' \
  '[ "${SABOTAGE:-0}" != 1 ] && [ "$rc" = 0 ] && grep -q fresh <<< "$PRINTED" && grep -q fresh "$OUTDIR/probe.xml" && [ -z "$REASON" ] && grep -q "dumps=1 retries=0 failures=0" <<< "$STATS"'
check 'the stats line names the row, so a failure is attributable' \
  'grep -q "^row=SB1a dump=probe outcome=ok attempts=1 retries=0 waited=[0-9]*s reason=ok$" "$OUTDIR/dump-stats.txt" && ! grep -q recovered_from "$OUTDIR/dump-stats.txt"'

# THE EXIT STATUS IS READ OUT OF A SENTENCE, AND `exit 1` IS A PREFIX OF `exit 127`. One pattern, used by the assertion
# that reads the status and by the case that proves it refuses the longer code: a dump that never ran (127, command not
# found) must not satisfy a row that says the command ran and exited 1. Loosen this and the case below reds.
EXIT1_RE='exit 1([^0-9]|$)'
EXIT1_FIELD_RE='exit_1([^0-9]|$)'

prep failcmd; run failcmd failcmd
check 'a dump command that fails is a failure, prints nothing, leaves an empty file' \
  '[ "$rc" = 1 ] && grep -q "dump command failed" <<< "$REASON" && [ -z "$PRINTED" ] && [ -f "$OUTDIR/probe.xml" ] && [ ! -s "$OUTDIR/probe.xml" ] && grep -q "failures=1" <<< "$STATS"'

prep silent; run silent silent
check 'a dump command that dies silently is retried compressed and the dump lands' \
  '[ "$rc" = 0 ] && grep -q fresh <<< "$PRINTED" && grep -q fresh "$OUTDIR/probe.xml"'
check 'the failure it recovered from names the exit status, the silence and the compressed retry' \
  'grep -q "ok_recovered" "$OUTDIR/dump-stats.txt" && grep -q "no_output_at_all_from_uiautomator" "$OUTDIR/dump-stats.txt" && grep -Eq "$EXIT1_FIELD_RE" "$OUTDIR/dump-stats.txt" && grep -q "compressed" "$OUTDIR/dump-stats.txt"'

prep silentfail; run silentfail silentfail
check 'a silent failure that survives the compressed retry names its exit status instead of an empty reason' \
  '[ "$rc" = 1 ] && grep -Eq "$EXIT1_RE" <<< "$REASON" && grep -q "no output at all from uiautomator" <<< "$REASON" && grep -q "compressed" <<< "$REASON" && [ ! -s "$OUTDIR/probe.xml" ]'

# `exit 1` IS A PREFIX OF `exit 127`. The assertion above reads the exit status out of a sentence, and a grep for the
# shorter string passes on the longer code - so a dump that failed to run at all (127, command not found) would satisfy a
# row that says the command ran and exited 1. The case below feeds the tightened pattern the code it must refuse, and the
# code it must accept; loosen it back to a bare `exit 1` and this reds before the row can pass on the wrong number.
check 'the exit-status assertion does not accept 127 as 1' \
  '! grep -Eq "$EXIT1_RE" <<< "the dump exited exit 127 after the compressed retry" && grep -Eq "$EXIT1_RE" <<< "the dump exited exit 1 after the compressed retry"'

# A DUMP THAT NEVER RETURNS IS A DIFFERENT FAILURE FROM ONE THAT WRITES NOTHING, and the retry cannot reach it: the first
# call is still blocked. On the MB2 leg this orphaned a uiautomator (pid 2665716) and held the device 614 s past its TTL.
DT=1 prep hang; DT=1 run hang hang
check 'a dump that never returns is killed at the timeout, not waited on' \
  '[ "$rc" = 1 ] && grep -q "did not return within 1s" <<< "$REASON"'
check 'and it is named as a hang rather than an empty read' \
  'grep -q "wedged rather than answering an empty read" <<< "$REASON" && ! grep -q "wrote nothing" <<< "$REASON"'
check 'and the attempt count travels with it, so the window is readable' \
  'grep -q "attempt 3 of 3" <<< "$REASON" && grep -q "failures=1" <<< "$STATS"'

# EXIT 0 AND NO FILE IS NEVER A READING, and the tail of stderr is where the cause is.
prep registered; run registered registered
check 'a dump that exits 0 with a still-registered service names the tail of stderr' \
  '[ "$rc" = 1 ] && grep -q "already registered" <<< "$REASON" && grep -q "DumpCommand.run" <<< "$REASON"'
check 'and a still-registered service is named as needing a reboot, not retried for ever' \
  'grep -q "cannot dump until it is rebooted" <<< "$REASON" && grep -q "reboot is the supervisor" <<< "$REASON" && grep -q "failures=1" <<< "$STATS"'
prep regonce; run registered-once regonce
check 'and the corpse is killed once and the dump recovers without a reboot' \
  '[ "$rc" = 0 ] && grep -q "already registered" <<< "$(cat "$OUTDIR/reason.txt")" && grep -q "retried once" <<< "$(cat "$OUTDIR/reason.txt")" && grep -q "fresh" <<< "$PRINTED"'

prep nowrite; run nowrite nowrite
# THE SENTENCE MOVED WITH THE REASON: it used to say "wrote nothing" and now says "wrote no dump", because the tail of
# stderr is carried beside it and "wrote nothing" alone was what hid "already registered" for a whole night. The assertion
# follows the sentence it asserts.
check 'a dump that exits 0 and writes no dump is a failure' \
  '[ "$rc" = 1 ] && grep -q "uiautomator exited 0 and wrote no dump" <<< "$REASON" && [ ! -s "$OUTDIR/probe.xml" ]'

prep stale; run stale stale
check 'a stale device file that survives the delete is a failure, and the pre-kill screen is never returned' \
  '[ "$rc" = 1 ] && grep -q "older than the request" <<< "$REASON" && [ ! -s "$OUTDIR/probe.xml" ] && ! grep -q "BEFORE THE KILL" <<< "$PRINTED"'
check 'the failure line names the row and the reason it failed' \
  'grep -q "^row=probe dump=probe outcome=FAIL attempts=3 retries=2 waited=[0-9]*s reason=the_dump_is_older_than_the_request" "$OUTDIR/dump-stats.txt"'

# THE REASON SURVIVES THE SUBSHELL, WHICH IS THE WHOLE POINT. run executes the dump inside `bash -c`, exactly the way a
# row reads a screen with `TXT=$(texts name)`: the variable the failure set is gone by the time the caller decides what to
# say. On 2026-12-27 a row lost thirty consecutive failures that way and reported "the screen could not be read" thirty
# times while the helper had written the reason thirty times. The file is what a caller can still read.
# THE CLOCK IN THE SENTENCE IS NOT PART OF THE REASON. The stale reason carries "mtime X is before Y", where Y is the
# clock read at that attempt - so a retry that lands a second later writes a different sentence for the same failure, and
# an exact string compare against the LAST reason reds whenever a second boundary falls between two attempts. That is how
# this case failed on the host on 2026-12-27 while passing 24 of 25 times here: it compared the FIRST reason the library
# keeps with the LAST one the run ended on. The numbers are normalised; the sentence is not, so a genuinely different
# reason still reds.
norm_why() { printf '%s' "$1" | sed -E 's/mtime [0-9]+ is before [0-9]+/mtime T is before T/'; }
check 'the first reason a failed dump gave is kept where the caller can read it, not only in a variable the subshell swallowed' \
  '[ "${SABOTAGE:-0}" != 1 ] && [ -s "$OUTDIR/dumpfail-probe.txt" ] && [ "$(norm_why "$(cat "$OUTDIR/dumpfail-probe.txt")")" = "$(norm_why "$REASON")" ] && [ "$(OUT=$OUTDIR bash -c ". $INC; dump_why probe")" = "$(cat "$OUTDIR/dumpfail-probe.txt")" ]'

prep path; run path path "" "" /sdcard/fg.xml
check 'a per-call device path is used for that call and written to its own artifact' \
  '[ "$rc" = 0 ] && grep -q fresh <<< "$PRINTED" && grep -q fresh "$OUTDIR/probe.xml" && [ -s "$tmp/state-path/fg.xml" ]'

prep ok2; mkdir -p "$tmp/out-ok2"; printf 'a reason an earlier failure of this name left behind\n' > "$tmp/out-ok2/dumpfail-probe.txt"
run ok ok2
check 'a dump that succeeded clears the reason an earlier one left under the same name, so the next row cannot quote it' \
  '[ "$rc" = 0 ] && [ ! -e "$OUTDIR/dumpfail-probe.txt" ]'

prep pathbad; run nowrite pathbad "" "" /sdcard/fg.xml
check 'a per-call path the dump cannot write names that path in its reason' \
  '[ "$rc" = 1 ] && grep -q "/sdcard/fg.xml" <<< "$REASON" && [ ! -s "$OUTDIR/probe.xml" ]'

prep statempty; run statempty statempty
check 'a device that reports no mtime is a failure, not a skipped check' \
  '[ "$rc" = 1 ] && grep -q "no freshness proof" <<< "$REASON" && [ ! -s "$OUTDIR/probe.xml" ] && ! grep -q fresh <<< "$PRINTED"'

prep dateempty; run dateempty dateempty
check 'a device that reports no clock is a failure too, with the same reason' \
  '[ "$rc" = 1 ] && grep -q "no freshness proof" <<< "$REASON" && ! grep -q fresh <<< "$PRINTED"'

prep slow; run slow slow
check 'a dump that fails once then succeeds is a success that reports the retry' \
  '[ "$rc" = 0 ] && grep -q fresh <<< "$PRINTED" && grep -q "dumps=2 retries=1 failures=0" <<< "$STATS"'
check 'a retried success reads as one verdict, with the failure it recovered from in its own field' \
  'grep -q "^row=probe dump=probe outcome=ok attempts=2 retries=1 waited=[0-9]*s reason=ok_recovered recovered_from=the_dump_command_failed" "$OUTDIR/dump-stats.txt" && ! grep -q "reason=the_dump_command_failed$" "$OUTDIR/dump-stats.txt"'

prep kb; run kb kb hidekb
check 'the sourcing script'"'"'s hidekb runs before the dump' \
  '[ "$rc" = 0 ] && [ -s "$OUTDIR/hidekb.txt" ]'

# THE WHOLE DUMP IS THE UNIT. The reader accepted anything that opened a hierarchy, so a tree cut off after its header
# passed as a screen; and the obvious repair - compare the raw last bytes to the closing tag - refuses every good dump,
# because a complete one usually ends with a newline. Both halves are pinned here.
prep nl; run nl nl
check 'a complete dump that ends with a newline is accepted' \
  '[ "$rc" = 0 ] && grep -q fresh <<< "$PRINTED" && [ -z "$REASON" ]'
prep nlnl; run nlnl nlnl
check 'a complete dump that ends with two newlines is accepted' \
  '[ "$rc" = 0 ] && grep -q fresh <<< "$PRINTED" && [ -z "$REASON" ]'
prep trunc; run trunc trunc
check 'a dump truncated after its header is refused, not read as a screen' \
  '[ "$rc" = 1 ] && grep -q "truncated" <<< "$REASON" && grep -q "does not close it" <<< "$REASON" && [ ! -s "$OUTDIR/probe.xml" ] && ! grep -q fresh <<< "$PRINTED"'
check 'and the refusal says how many bytes came back and how the file ended' \
  'grep -q "bytes, ending" <<< "$REASON"'

# THE POLL IS A WINDOW, NOT A COUNT. A dump that writes nothing for three asks and then writes a screen is the measured
# race (61 dumps in walk 028cde93, 47 within 3 s of a process kill, start or close, tail under 13 s). With the attempt cap
# at 3 the old loop gave up at the third ask; the window keeps asking and the row reads the screen.
prep late; DA=3 DRW=10 DPOLL=0.05 run late late
check 'a screen that arrives after the attempt count is still a screen, because the window outlasts the count' \
  '[ "$rc" = 0 ] && grep -q fresh <<< "$PRINTED" && grep -q fresh "$OUTDIR/probe.xml" && grep -q "dumps=4" <<< "$STATS"'
check 'and the stats line prints how long the wait was, so a slow device reads as slow rather than as a pass' \
  'grep -q "^row=probe dump=probe outcome=ok attempts=4 retries=3 waited=[0-9]*s reason=ok_recovered" "$OUTDIR/dump-stats.txt"'
# THE WINDOW IS BOUNDED: the same mode with no window refuses, which is the case that proves the poll cannot wait for ever.
prep latefail; DA=3 DRW=0 run late latefail
check 'with no window the same race is refused, so the poll is a window and not an unbounded wait' \
  '[ "$rc" = 1 ] && grep -q "wrote no dump" <<< "$REASON" && ! grep -q fresh <<< "$PRINTED"'

echo "selftest: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
exit 0

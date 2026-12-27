# The sentence an ANR-STALL leg owes its reader when it never fired.
#
# WHY THIS IS A FUNCTION AND NOT A LINE IN THE SCRIPT. The cell used to leave the reader to work out why the armed leg
# took no dump, and in run 48940896439 that silence was read as "this app never stalls" - a sentence that is false
# whenever the out-of-reach leg's own window carries a stall over the bar (that run's carried 240 frames, about
# 4008ms). The fix is one clause, printed only when the leg fired nothing, naming the precondition it missed. A clause
# inside a device script cannot be proved on the host, so it lives here where a self-test can call it both ways.
#
# USAGE: pre=$(anr_stall_pre "$WATCH_FIRES" "$ANR_TRIGGER_FRAMES" "$WATCH_SECS" "$WATCH_STALLS" "$WATCH_MAXF")
anr_stall_pre() {
  local fires=${1:-0} bar=${2:-?} secs=${3:-?} stalls=${4:-?} maxf=${5:-none}
  if [ "$fires" != 0 ]; then
    printf ''
    return 0
  fi
  printf 'the armed leg never met its precondition - no stall of this app passed %s frames in its %ss window (%s stall(s) seen, largest %s frames), so the trigger had nothing to fire on; ' \
    "$bar" "$secs" "$stalls" "$maxf"
}

# THE CELL'S OWN FRAME TOOLS, CHECKED BEFORE IT STARTS ANYTHING.
#
# WHY THIS IS A REFUSAL AND NOT A WARNING. Both python tools are launched in the background - anr_stall_watch starts
# anr_stallwatch.py with `&`, anr_stall_end runs anr_window.py - and a background launch that fails stops nothing: python
# writes "can't open file" into watch.err, the job dies, and the leg carries on with raw.jsonl and dumps.log empty and
# every WATCH_* unset. The leg then writes a NO-SIGNAL that reads like a measurement of the app. That is exactly what
# happened on 2026-12-23 to a copy of this cell at /tmp/anrleg: four leg directories, four identical empty watch.errs, no
# watcher on any leg, and a verdict that looked like a quiet stream.
#
# THE RESOLVED PATH IS THE WHOLE TRAP, SO THE REFUSAL PRINTS IT. Both tools are launched as `$(dirname "$0")/<tool>`, so a
# copy of this script that does not bring its two python files looks for them beside itself and finds nothing. Printing
# the path it resolved is what makes the next bad copy obvious rather than mysterious - and it is why a copy of one
# script plus a lib symlink is not a copy of the cell.
#
# READABLE, NOT EXECUTABLE. python3 is handed the path and reads the file, so -r is the predicate that decides whether it
# runs at all; a -x check would refuse a tree whose two tools are mode 644 and work.
#
# USAGE: anr_stall_tools || exit 1    (the optional argument is the directory to resolve from, for the host self-test)
anr_stall_tools() {
  local dir=${1:-$(dirname "$0")} p missing=""
  for p in "${ANR_STALLWATCH:-$dir/anr_stallwatch.py}" "$dir/anr_window.py"; do
    [ -r "$p" ] || missing="${missing}${missing:+, }$p"
  done
  [ -z "$missing" ] && return 0
  printf 'the cell cannot read its own frame tools: %s. It resolved them from %s, the directory of the script that started it. This is a refusal and not a warning: both tools are launched in the background, and a launch that fails leaves raw.jsonl and dumps.log empty while the leg carries on to write a NO-SIGNAL that reads like a measurement of the app.\n' \
    "$missing" "$dir" >&2
  return 1
}

# THE HOLD ITSELF HAS TO HAVE LANDED, AND THIS IS THE CLAUSE THAT SAYS IT DID NOT.
#
# Two ways a leg can be silent about a hold it never applied: `kill -STOP` can fail, and the frame source can decline to
# account for the window. Both used to be printed and walked past - `srs` was captured at the freeze and only echoed, and a
# WIN_SELFCHECK that was not ok left the leg to be judged on dump counts alone. On 2026-12-23 four legs ran with no watcher
# at all and every one of them reached a verdict; the exit status and the selfcheck were the two facts in hand that said so,
# and neither was read.
#
# WHAT THIS DOES NOT SAY. It does not say a freeze is a poor trigger probe. It is a good one: on 2026-12-23 the armed leg
# held pid 3228 for 3000ms and read 181 frames, about 3023ms, and the dump carried this app's stack, while the same hold
# with the trigger at ANR_TRIGGER_OFF_FRAMES read 182 frames and dumped nothing. That pair is the cleanest this cell has
# produced, and it is the reason a silent leg is a fact about the leg and not about the mechanism.
#
# USAGE: why=$(anr_stall_hold_pre "$srs" "$apid" "$WIN_SELFCHECK")
anr_stall_hold_pre() { # $1 kill -STOP exit, $2 the pid it went to, $3 the leg's WIN_SELFCHECK
  local srs=${1:-?} pid=${2:-?} self=${3:-}
  if [ "$srs" != 0 ]; then
    printf 'the hold did not land: kill -STOP on pid %s exited %s, so this leg never stopped the app and its silence belongs to the leg, not to the app; ' \
      "$pid" "$srs"
    return 0
  fi
  case "$self" in
    ok) return 0 ;;
    '') printf 'the hold landed on pid %s but the frame source returned no window at all, so nothing here says what the %s did to the frame path; ' "$pid" "hold" ;;
    *) printf 'the hold landed on pid %s, and the frame source cannot account for it: %s; ' "$pid" "$self" ;;
  esac
}

# WHAT THE STREAM ACTUALLY COST, IN THE UNIT THAT DECIDES IT: SLEEPS.
#
# TWO FALSE ALARMS IN ONE HOUR, BOTH FROM A NUMBER WHOSE UNIT NOBODY HAD CHECKED. The first divided injected events by elapsed
# time and read 69ms per event against a requested 300ms, which looks like a throttle being ignored; it is not, because
# monkey sleeps only after an event that is throttlable - MonkeyEvent.isThrottlable is true by default, MonkeyKeyEvent and
# MonkeyMotionEvent return true only for ACTION_UP, and MonkeyEventQueue appends the sleep only after a throttlable one, so
# "Events injected" counts queue entries and the sleepers are a fraction of them. The second compared a -v capture against a
# -v -v one and read 299 lines against 1331, which looks like a lost stream; it is not, because the two files are the same
# stream at two verbosities. Neither number was wrong. Both were answers to a question nobody had asked correctly.
#
# SO THE RULE, IN THE WORDS THAT STOP THE THIRD ONE: the stream's budget is the sleeps, times the throttle they were given,
# against monkey's own elapsed time. Not events over elapsed. And a -v capture is not a census of the stream: if a count of
# events is wanted, the capture goes to -v -v and the count is taken from that same file, never across two verbosities.
#
# THE MARGIN IS STATED, AND THE REFUSAL NAMES WHAT IT COMPARED. monkey's elapsed covers process start, the launch intent and
# the summary after the last sleep, so it is always a little longer than the sleeps it accounts for: the three runs of
# 2026-12-23 measured 69050, 69256 and 69483ms against 225 sleeps at 300ms (67.5s), an overhead of 1.5 to 2.0s. 5000ms is
# that with room, and it is printed with the numbers so a reader can judge it rather than take it.
#
# USAGE: line=$(anr_stall_rate "$CELL_INJ" "$sleeps" "$MONKEY_THROTTLE" "$elapsed_ms" 5000)
anr_stall_rate() { # $1 injected, $2 'Sleeping for' count, $3 throttle ms, $4 monkey's elapsed ms, $5 margin ms
  local inj=${1:-?} sleeps=${2:-0} thr=${3:-?} el=${4:-} marg=${5:-5000} want diff
  if [ -z "$el" ]; then
    printf 'the stream injected %s events, and monkey wrote no elapsed time, so this cell cannot say what the stream cost; ' "$inj"
    return 0
  fi
  if [ "${sleeps:-0}" -eq 0 ] 2>/dev/null; then
    printf 'the stream injected %s events in %sms, and the capture names no "Sleeping for" line, so it was taken at -v and cannot witness the sleep budget - capture at -v -v to check it; ' \
      "$inj" "$el"
    return 0
  fi
  want=$(( sleeps * ${thr:-0} )); diff=$(( want - el )); [ "$diff" -lt 0 ] && diff=$(( -diff ))
  if [ "$diff" -le "$marg" ]; then
    printf 'the stream injected %s events in %sms, and its sleep budget agrees with that: %s sleeps x %sms = %sms against %sms elapsed, %sms of margin; ' \
      "$inj" "$el" "$sleeps" "$thr" "$want" "$el" "$marg"
  else
    printf 'the stream injected %s events in %sms, and its sleep budget does NOT account for that: %s sleeps x %sms = %sms against %sms elapsed, a gap of %sms with a %sms margin - so either the throttle was not applied as asked or the capture is not the whole stream; ' \
      "$inj" "$el" "$sleeps" "$thr" "$want" "$el" "$diff" "$marg"
  fi
}

# MOVED HERE UNCHANGED from run_f01_f22.sh: the constants, anr_stall_dump, anr_stall_watch, anr_stall_end, anr_key_seen and
# anr_stall_leg, with their comments. anr_stall_row stays in the script that owns its ledger.

# ===== ANR-STALL: dump the main thread WHEN the app says it is slow, not at four guessed moments =====
# ANR-SAMPLE takes four dumps at four wall-clock points of the replayed stream, which is a lottery against a block that
# lasts a second or two: run 48914267329 dumped four times and every dump landed on an idle main thread, while the same
# run's log carries the app reporting 100, 84, 101, 102, 88 and 30 skipped frames. Choreographer prints "Skipped N frames!"
# from the thread that missed them, and the framework prints "Input dispatching timed out" - either is the app saying its
# main thread is in trouble, and this arm takes the dump on that signal instead of on the clock.
#
# THE TRIGGER IS THE LADDER'S HALF-BUDGET BAR, IN THE UNIT THE APP PRINTS. The dispatch budget is 5000ms, so the bar is
# 2500ms; Choreographer counts frames at 60Hz, so the bar is about 150 frames. A stall under the bar is not the defect, and
# a dump costs four seconds of a world-stopped stream, so this arm does not spend one on ordinary reflow work.
#
# THE TRIGGER IS PROVED BOTH WAYS BEFORE THE REPLAY IS BELIEVED. A 3000ms SIGSTOP freeze during a key and swipe burst is
# over the bar by construction, so the sampler must fire on it and the dump must carry this app's stack. The same freeze
# with the trigger out of reach must produce no dump while the watcher still reports the same stall. One leg alone proves
# nothing: a sampler that fires on everything passes the first, a sampler that fires on nothing passes the second, and the
# pair is what says the trigger is the thing taking the dump.
# ONE OWNER FOR THE NUMBERS THE REPLAYS SHARE. These four are read by three monkey command lines and by the leg that
# watches them - the unseeded stream, the seeded clean pass and the seeded verbose pass are three experiments and stay
# three command lines, but a second definition of any of these numbers would let the last writer win with nothing saying so.
# MONKEY_EVENTS and MONKEY_THROTTLE are the stream's shape, ANR_SEED the stream the defect was seen on.
MONKEY_EVENTS=1000
MONKEY_THROTTLE=300
ANR_SEED=1796819447468
# WHAT THIS STREAM MEASURED, AGAINST THE BAR :30 DEFINES. Run 49208773838's largest stall was 118 frames, about 1971ms:
# 1.27x short of the 150-frame bar and 2.5x short of the 5000ms defect, so the stream never fired the cell and the
# cell correctly said NO-SIGNAL. Both numbers, because the first alone reads like a stream that nearly works while the second
# is the one that decides whether the arm means anything - and a green at this bar is a HALF-BUDGET stall, not a
# reproduction of the ANR. The rule itself is stated once, at :30; this is the reading of it.
ANR_TRIGGER_FRAMES=150        # about 2505ms at 16.7ms a frame: the half-budget bar, in the unit Choreographer prints
ANR_TRIGGER_OFF_FRAMES=999999 # out of reach by construction, so the second leg's silence is the trigger's doing
ANR_WATCH_MAX_FIRES=2         # a dump stops the world, so two per stream and no more

# THE CELL OWNS ITS CAPTURE. Every read of the stream goes through anr_log_path(), and every window mark is a line count
# of that same file. The path used to be spelled "$OUT/logcat-full.txt" in five places, which made the stream the
# caller's business: a cell run on its own would have read a file nobody was writing, and a row that invoked a cell would
# have read the run's stream while the cell wrote another - two readers of one file, from the other side. A cell sets
# ANR_LOG before it starts anything; a row that shares the run's stream leaves it unset and reads the run's file.
ANR_LOG=""
# THE OPEN IS THE DOCUMENT, NOT ITS NAME. Run 49196018108 recorded an open that never happened: the cell accepted an open
# with `grep -qF "$FIX" opened12.xml` - the fixture's name anywhere in the dump - and the app's own failure dialog puts the
# URI in its message (MainActivity.kt:4946-4950: an AlertDialog titled "Cannot open file" whose message is
# "$msg\n\n${uri}\n(${e.javaClass.simpleName})"). So the EACCES failure wrote the fixture's name onto the screen, the grep
# matched, try_view returned success, and CELL_LOAD said the document opened. The check was satisfiable by the thing it
# exists to rule out, which is the third time tonight this tree has found that shape.
#
# WHAT REPLACES IT. The failure dialog is the negative and it wins outright: a dump carrying it is never an open, whatever
# else it carries. With that excluded, the document's own text is the positive - an opened capped window shows the
# fixture's first line, "line of text 0 abcdefghijklmnop" - and the filename is accepted only as the weaker second signal,
# because r15a_rows.sh:89 waits for a filename in a dump after a VIEW and its rows pass, while whether the editor's content
# reaches a uiautomator dump is not yet proved here and a false negative would cost a dispatch. Which signal answered is
# reported to the row, so the next artifact says whether the content test can be tightened to the only signal.
#
# USAGE: sig=$(anr_stall_open_signal "$dump" "$FIX" "$FSIZE"); [ -n "$sig" ] && ... ; anr_stall_open_ok "$dump" "$FIX" "$FSIZE" && ...
# The third argument is the fixture size in bytes and is what lets the status line answer; a two-argument call silently
# skips the strongest signal, which is why both real call sites pass $FSIZE.
ANR_OPEN_TEXT='line of text 0 abcdefghijklmnop'
ANR_OPEN_FAIL='Cannot open file'
# A CAPPED TAB STATES ITS OWN CONDITION, AND THAT IS THE STRONGEST SIGNAL AVAILABLE FOR THIS CELL'S OWN FIXTURE.
# The fixture is 14 MB, so it opens as a capped preview - and a capped preview has no editor node in the dump at all
# (bigfile_rows.sh:351-352, verified there), which is why the content signal above can never fire for it. What a capped
# tab does publish is its status line: LargeOpen.kt:42 composes "read-only, first ${VIEW_BYTES shr 20} of
# ${fullSize shr 20} MB", bigfile_rows.sh:4-5 records the same string from a run ("read-only, first 1 of 14 MB"), and 34
# recorded dumps on this tree carry it. So the size the app reports is compared with the size of the fixture this cell
# just built: a match is the document saying what it is, and a mismatch is a fixture change showing up as a mismatch
# rather than as a signal that quietly stopped firing.
ANR_OPEN_CAPPED='read-only, first '
anr_stall_capped_read() { # $1 = a dump: the status line's "read-only, first N of M MB", or nothing
  local f=${1:-}
  [ -n "$f" ] && [ -f "$f" ] || { printf ''; return 0; }
  grep -o 'read-only, first [0-9][0-9]* of [0-9][0-9]* MB' "$f" | head -1
}
anr_stall_capped_size() { # $1 = the status string: the M in "of M MB", or nothing
  printf '%s' "${1:-}" | sed -n 's/.* of \([0-9][0-9]*\) MB$/\1/p'
}
anr_stall_capped_ok() { # $1 = a dump, $2 = the fixture's size in bytes: true when the status line names that size
  local got m
  got=$(anr_stall_capped_read "${1:-}")
  [ -n "$got" ] || return 1
  m=$(anr_stall_capped_size "$got")
  [ -n "$m" ] && [ "$m" = "$(( ${2:-0} >> 20 ))" ]
}
anr_stall_capped_note() { # $1 = a dump, $2 = the fixture's size in bytes: what was read beside what was expected
  local got
  got=$(anr_stall_capped_read "${1:-}")
  if [ -n "$got" ]; then
    printf "read '%s', expected 'of %s MB'" "$got" "$(( ${2:-0} >> 20 ))"
  else
    printf "read no capped status line, expected 'read-only, first N of %s MB'" "$(( ${2:-0} >> 20 ))"
  fi
}
anr_stall_open_signal() { # $1 = dump, $2 = the tab name, $3 = the fixture's size in bytes; prints status, text, name, or nothing
  local f=${1:-} name=${2:-} size=${3:-}
  [ -n "$f" ] && [ -f "$f" ] || { printf ''; return 0; }
  grep -qF "$ANR_OPEN_FAIL" "$f" && { printf ''; return 0; }
  if [ -n "$size" ] && anr_stall_capped_ok "$f" "$size"; then printf 'status'; return 0; fi
  if grep -qF "$ANR_OPEN_TEXT" "$f"; then printf 'text'; return 0; fi
  # THE WEAKEST SIGNAL IS THE APP'S OWN TAB CHROME, NOT THE NAME ANYWHERE ON SCREEN. dump.inc.sh's tab_open reads
  # "Close tab <name>" out of the dump, which a recent-files list or a picker cannot satisfy; before this, any node on
  # screen carrying the name counted, and that hole was named in the report that asked for this tightening.
  if [ -n "$name" ] && tab_open "$f" "$name"; then printf 'name'; return 0; fi
  printf ''
}
anr_stall_open_ok() { # $1 = dump, $2 = the tab name, $3 = the fixture's size in bytes; true when any signal answers
  # THE SIZE IS NOT OPTIONAL HERE EVEN THOUGH A CALLER MAY PASS IT EMPTY, because a wrapper that cannot see the status
  # line answers on the two weakest signals and looks like it checked all three - the same shape as the false positive
  # this file was rewritten to remove, waiting for a caller.
  [ -n "$(anr_stall_open_signal "${1:-}" "${2:-}" "${3:-}")" ]
}
anr_stall_open_why() { # $1 = a dump, $2 = the name, $3 = the fixture bytes: one clause naming what the dump shows instead of an open
  local f=${1:-} name=${2:-} n
  if [ -n "$f" ] && [ -f "$f" ] && grep -qF "$ANR_OPEN_FAIL" "$f"; then
    printf 'the app put its own failure dialog on the screen (%s)' "$ANR_OPEN_FAIL"
    return 0
  fi
  n=$(grep -c 'text="[^"]' "$f" 2>/dev/null); n=${n:-0}
  printf 'the dump carries none of the three open signals - not a capped status line naming the fixture (%s), not the document'"'"'s own first line, not a tab naming %s (the screen had %s text node(s))' "$(anr_stall_capped_note "$f" "${3:-0}")" "${name:-the fixture}" "$n"
}

anr_log_path() { printf '%s' "${ANR_LOG:-${OUT:-}/logcat-full.txt}"; }
anr_log_lines() { local n; n=$(wc -l < "$(anr_log_path)" 2>/dev/null | tr -d ' '); printf '%s' "${n:-0}"; }
# THE CELL STARTS THE STREAM IT READS, AND IT DOES NOT CLEAR THE DEVICE BUFFER. `adb logcat -c` would cut a run's stream at
# whatever moment another row's crash window depends on it; the cell's own file therefore begins with the buffer's
# backlog, which costs lines and never a mark, because every mark is a line count of this same file.
anr_log_start() { # $1 = the file this cell will read
  ANR_LOG=$1
  mkdir -p "$(dirname "$ANR_LOG")"
  : > "$ANR_LOG"
  adb logcat -v threadtime > "$ANR_LOG" 2>/dev/null &
  ANR_LOG_PID=$!
}
anr_log_stop() {
  [ -n "${ANR_LOG_PID:-}" ] && { kill "$ANR_LOG_PID" 2>/dev/null; wait "$ANR_LOG_PID" 2>/dev/null || true; }
  ANR_LOG_PID=""
  return 0
}
# THE DUMP'S OWN READER, MOVED HERE WITH THE CELL. It reads the stack the cell pulled, so it is the cell's business which
# lines count as the main thread's top frame; it stood in run_f01_f22.sh, where a cell could not reach it.
main_top() { awk '/^"main"/{f=1;c=0;next} f&&c<5{c++; if ($0 ~ /( at | - )/) {gsub(/^ +/,""); print substr($0,1,110); exit}}' "$1" 2>/dev/null; }

anr_stall_dump() { # $1 = a trigger record (json), $2 = the arm directory: dump the pid the trigger named, or say why not
  local rec=$1 dir=$2 pid at frames trig n live krc prc f dmp="" top
  pid=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d.get("pid") or "")' 2>/dev/null)
  at=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d.get("at") or "")' 2>/dev/null)
  frames=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print("" if d.get("frames") is None else d.get("frames"))' 2>/dev/null)
  trig=$(printf '%s' "$rec" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d.get("trigger") or "")' 2>/dev/null)
  n=$(ls -d "$dir"/dump[0-9]* 2>/dev/null | wc -l | tr -d ' '); n=$((n+1))
  mkdir -p "$dir/dump$n"
  # A PID THAT IS GONE IS SAID, NOT DUMPED. kill -3 on a dead pid exits 0 on this device, so the check is the process
  # directory, and the cell then reads "the pid was gone" instead of a stack header with nothing under it.
  live=no; adb shell "test -d /proc/$pid" >/dev/null 2>&1 && live=yes
  if [ "$live" = no ]; then
    printf 'trigger %s at %s (%s frames): pid %s was gone from the device when the dump was due, so this trigger has no stack\n' \
      "${trig:-?}" "${at:-?}" "${frames:-none}" "${pid:-none}" >> "$dir/dumps.log"
    return 0
  fi
  adb shell kill -3 "$pid" >/dev/null 2>&1; krc=$?
  sleep 4
  adb pull /data/anr/. "$dir/dump$n" >/dev/null 2>&1; prc=$?
  for f in $(ls -t "$dir/dump$n" 2>/dev/null); do
    if grep -q "Cmd line: $PKG" "$dir/dump$n/$f" 2>/dev/null; then dmp="$f"; break; fi
  done
  top=""
  [ -n "$dmp" ] && top=$(main_top "$dir/dump$n/$dmp")
  printf 'trigger %s at %s (%s frames): pid %s, kill -3 exit %s, pull exit %s, %s%s%s\n' \
    "${trig:-?}" "${at:-?}" "${frames:-none}" "${pid:-none}" "${krc:-?}" "${prc:-?}" \
    "$( [ -n "$dmp" ] && echo "dump $dmp carries this app's stack" || echo "no file in the pull carries 'Cmd line: $PKG'" )" \
    "${top:+; main thread: }" "${top:-}" >> "$dir/dumps.log"
  return 0
}
anr_stall_watch() { # $1 from-line $2 frames $3 dir $4 max fires $5 seconds $6 stop file: watch, and dump on every fire
  local mark=$1 thr=$2 dir=$3 maxf=$4 secs=$5 stop=${6:-} wp seen=0 total
  mkdir -p "$dir"; : > "$dir/raw.jsonl"; : > "$dir/dumps.log"
  python3 "${ANR_STALLWATCH:-$(dirname "$0")/anr_stallwatch.py}" --log "$(anr_log_path)" --from "$mark" \
    --frames "$thr" --pkg "$PKG" --pid "${APID:-}" --max-fires "$maxf" --timeout "$secs" --stalls \
    > "$dir/raw.jsonl" 2> "$dir/watch.err" &
  wp=$!
  WATCH_READ_OK=0
  while kill -0 "$wp" 2>/dev/null; do
    if [ -n "$stop" ] && [ -e "$stop" ]; then kill -TERM "$wp" 2>/dev/null; break; fi
    # A ZERO HERE IS CORRECT INSIDE THE POLL: "no new line yet" is the normal answer while the watcher runs, so this is not
    # turned into an abstain. What it must not become is the CELL's answer when the file was never readable at all - so a
    # flag records whether any read ever succeeded, and the cell says which happened after the loop.
    total=""; total=$(wc -l < "$dir/raw.jsonl" 2>/dev/null | tr -d ' ')
    case "$total" in ''|*[!0-9]*) : ;; *) WATCH_READ_OK=1 ;; esac
    total=${total:-0}
    if [ "$total" -gt "$seen" ]; then
      sed -n "$((seen+1)),${total}p" "$dir/raw.jsonl" | while IFS= read -r rec; do
        case "$rec" in *'"end"'*) continue;; *'"stall": true'*) continue;; esac
        anr_stall_dump "$rec" "$dir"
      done
      seen=$total
    fi
    sleep 0.2
  done
  wait "$wp" 2>/dev/null || true
  # THE LOOP ENDED AND NO READ EVER SUCCEEDED: the watcher's output was never readable, so a cell reporting "no dump was
  # taken" would be describing the product from a file this run could not open. The sentence is written where the cell
  # already looks, so it travels with the evidence instead of being recomputed by each caller.
  if [ "${WATCH_READ_OK:-0}" != 1 ]; then
    printf '%s\n' "the watcher's output ($dir/raw.jsonl) was never readable during this arm, so no line count here is a reading of what it captured" > "$dir/watch-unread.txt" 2>/dev/null || true
  fi
}
anr_stall_end() { # $1 = the arm directory: the watcher's own end record as shell assignments
  FRZ_PID=""; FRZ_HOLD_MS=0; FRZ_MARK0=""; FRZ_MARK1=""
  python3 - "$1/raw.jsonl" <<'PYE'
import json, sys
rec = None
try:
    for line in open(sys.argv[1], errors='replace'):
        try:
            d = json.loads(line)
        except Exception:
            continue
        if d.get('end'):
            rec = d
except OSError:
    rec = None
if rec is None:
    print('WATCH_MISSING=1')
    raise SystemExit
g = lambda k: '' if rec.get(k) is None else str(rec.get(k))
# EVERY VALUE IS QUOTED, because this is eval'd: an unquoted timestamp read "12-12 04:00:44.481" as an assignment and then
# a command, so run 48923376838 printed "at none" for a timestamp the artifact carried.
print('WATCH_MISSING=0')
for k, v in (('WATCH_SECS', g('watched_s')), ('WATCH_LINES', g('lines')), ('WATCH_FIRES', g('fires')),
             ('WATCH_STALLS', g('stalls')), ('WATCH_MAXF', g('max_frames')), ('WATCH_MAXMS', g('max_ms')),
             ('WATCH_MAXPID', g('max_pid')), ('WATCH_MAXAT', g('max_at')),
             ('WATCH_PIDS', ' '.join(rec.get('app_pids') or []))):
    print("%s='%s'" % (k, v))
PYE
  # WHAT THE FRAME SOURCE SAW INSIDE THE WINDOW, AND WHETHER THE HOLD IS ACCOUNTED FOR. The end record above is the whole
  # watch - the largest stall anywhere in it - so it cannot answer "what did the 3000ms hold produce". This asks the
  # records the watcher wrote with their line numbers, restricted to [freeze, resume], and compares the app's own log
  # gap across the freeze against the hold the leg applied.
  if [ -n "${FRZ_MARK0:-}" ]; then
    eval "$(python3 "$(dirname "$0")/anr_window.py" --logcat "$(anr_log_path)" --raw "$1/raw.jsonl" \
      --pid "${FRZ_PID:-}" --hold-ms "${FRZ_HOLD_MS:-0}" --mark0 "${FRZ_MARK0:--1}" --mark1 "${FRZ_MARK1:--1}" \
      --tolerance-ms 1000 2>/dev/null || true)"
  else
    WIN_STALLS=0; WIN_MAXF=""; WIN_MAXMS=""; WIN_MAXAT=""; WIN_GAP_MS=""
    WIN_SELFCHECK="this leg applied no freeze, so it has no hold to account for and no window to read"
  fi
}
anr_key_seen() { # $1 = this leg's logcat line mark: "<count> <pid of the last key line>"
  # THE FREEZE PID COMES FROM THE APP'S OWN LINE, NOT FROM pidof. In 48929757936 the legs froze the pid pidof returned while
  # the app's frame loop was still warming, so a 3000ms hold reported 72 frames and a 4000ms hold 67 - while the one leg
  # that froze a process already handling keys reported 240 frames, about 4008ms, which is the hold to 8ms. A pid resolved
  # from the line that proves the app is taking input cannot be stale, and the count is the precondition.
  tail -n +"$(( ${1:-0} + 1 ))" "$(anr_log_path)" 2>/dev/null \
    | grep "KeyPort : dpad-key" | awk '{c++; p=$3} END{print c+0, p}'
}
anr_stall_leg() { # $1 frames, $2 dir, $3 label, $4 freeze ms, $5 lead s: freeze the app while it is drawing, watched
  # THE LEG'S OWN SENTENCES GO TO THE CELL'S ROW LOG. A row aggregates its legs into "$ARM/row.log"; a cell that runs
  # one leg alone has no ARM, so the sentence lands in the leg's own directory instead of nowhere.
  # THE FREEZE HAS TO LAND ON A RUNNING FRAME LOOP. Run 48923376838 froze the app 0.6s into a cold start and the app
  # reported 58 frames - the ordinary startup stall, not the 3000ms it was held for - because at that moment its frame
  # loop was not yet running and there was no pending frame to be late. So this waits for the editor and keeps frames
  # scheduled with a key burst, and only then stops the app.
  local thr=$1 dir=$2 label=$3 freeze=${4:-3000} lead=${5:-1.5} mark stopf W apid B i srs
  WATCH_MISSING=1; WATCH_SECS=""; WATCH_FIRES=""; WATCH_STALLS=""; WATCH_MAXF=""; WATCH_MAXMS=""; WATCH_MAXPID=""; WATCH_MAXAT=""
  rm -rf "$dir"; mkdir -p "$dir"
  adb shell am force-stop $PKG >/dev/null 2>&1
  mark=$(anr_log_lines)
  stopf="$dir.stop"; rm -f "$stopf"
  anr_stall_watch "$mark" "$thr" "$dir" "$ANR_WATCH_MAX_FIRES" 60 "$stopf" &
  W=$!
  adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1
  for i in $(seq 1 12); do sleep 1; texts boot 2>/dev/null | grep -qE 'Ln [0-9]+, Col' && break; done
  ( for i in $(seq 1 90); do adb shell input keyevent 20 >/dev/null 2>&1; sleep 0.1; done ) &
  B=$!
  # WAIT UNTIL THE APP IS DEMONSTRABLY TAKING KEYS, THEN FREEZE THE PID THAT LOGGED THEM. A hold applied to an app whose
  # frame loop is still warming reports the app's ordinary startup stall and not the length of the hold, which is what made
  # legs 1 and 1-retry read 72 and 67 frames for 3000ms and 4000ms while leg 2 read 240 for 4000ms.
  local n=0 lp="" k
  for k in $(seq 1 24); do
    read -r n lp <<< "$(anr_key_seen "$mark")"
    [ "${n:-0}" -ge 5 ] && [ -n "$lp" ] && break
    sleep 0.5
  done
  sleep "$lead"
  apid=$lp
  APID=$apid
  if [ -z "$apid" ]; then
    printf '%s: the app logged %s key line(s) in 12s of a key burst, so its frame loop was never shown to be taking input and no freeze was applied - this leg measured nothing\n' "$label" "${n:-0}" >> "${ARM:-$dir}/row.log"
  else
    # THE WINDOW THE LEG OPENS, IN LOG LINES. Everything the frame source reports outside [freeze, resume] belongs to
    # some other moment - run 48949309334 printed the pre-freeze startup jank as the stall its 3000ms hold produced.
    FRZ_PID=$apid; FRZ_HOLD_MS=$freeze
    FRZ_MARK0=$(anr_log_lines)
    adb shell kill -STOP "$apid" >/dev/null 2>&1; srs=$?
    sleep $(( freeze / 1000 ))
    FRZ_MARK1=$(anr_log_lines)
    adb shell kill -CONT "$apid" >/dev/null 2>&1
    printf '%s: the app had logged %s key line(s) before the freeze and pid %s is the one that logged them; froze it for %sms (kill -STOP exit %s), then resumed it\n' \
      "$label" "${n:-0}" "$apid" "$freeze" "${srs:-?}" >> "${ARM:-$dir}/row.log"
  fi
  sleep 2
  : > "$stopf"; wait "$W" 2>/dev/null || true; wait "$B" 2>/dev/null || true
  eval "$(anr_stall_end "$dir")"
  # A LEG THAT NEVER APPLIED ITS HOLD, OR WHOSE WINDOW THE FRAME SOURCE WILL NOT ACCOUNT FOR, IS NOT A LEG THAT MEASURED
  # SILENCE. It is refused by name here, where the exit status and the selfcheck are both in hand, rather than left to a
  # dump count that reads the same either way.
  if [ -n "${apid:-}" ]; then
    local holdwhy; holdwhy=$(anr_stall_hold_pre "${srs:-?}" "$apid" "${WIN_SELFCHECK:-}")
    if [ -n "$holdwhy" ]; then
      HOLD_REFUSAL="$label: $holdwhy"
      printf '%s\n' "$HOLD_REFUSAL" >> "${ARM:-$dir}/row.log"
    fi
  fi
}

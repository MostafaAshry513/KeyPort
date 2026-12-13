#!/usr/bin/env bash
# THE ANR-STALL CELL. Usage: anr_stall_cell.sh app-debug.apk outdir
#
# WHY THIS IS A SCRIPT AND NOT THE TAIL OF A ROW. Leg 3 used to start its own monkey inside run_f01_f22.sh, so the stream
# was the cell's and the session was whatever forty earlier rows had left on the device: an app that may have been
# restarted by the row before, tabs from other fixtures, a storage grant from another row's picker walk. The load is
# load-bearing and the stream is not (QA, on the population read), so the load moves here with the stream.
#
# WHAT THE CELL OWNS: the APK install, the cold start, its own 12 MB fixture and its open, the replay at ANR_SEED, and
# the logcat it reads. Nothing in this file reads a file it did not start: every read of the stream goes through
# anr_log_path(), which anr_log_start sets to the file this cell captures into.
#
# WHAT IT WRITES: $OUT/cell.env (the verdict and the sentences the row prints), $OUT/cell.log (what it did, in order),
# $OUT/logcat-cell.txt (its own stream), and one directory per leg under $OUT/anr-stall.
#
# NO-SIGNAL IS A READING ABOUT THE CELL, NOT ABOUT THE APP. If the session cannot be built - the APK will not install,
# the editor never comes up, the 12 MB document never opens - the cell says which precondition failed and the row must
# not print a quiet replay as evidence about the defect. A cell that could not build the load has not looked.
set -u
APK=${1:?usage: anr_stall_cell.sh app-debug.apk outdir}
OUT=${2:-anr-cell-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/cell.log"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/anr_stall_cell.inc.sh"
. "$(dirname "$0")/lib/dump.inc.sh"

CELL_VERDICT=NO-SIGNAL; CELL_REASON=""; CELL_ON=""; CELL_OFF=""; CELL_REP=""; CELL_PRE=""; CELL_LOAD=""
CELL_KLSHAPE=""; CELL_DUMPS=0; CELL_REPLAY_DUMPS=0; CELL_INJ=0; CELL_FWLINE=""; CELL_WATCH_SELFCHECK=""
write_env() { # %q so the row can source this file: a value with a quote in it is still a value, not a second assignment
  local k
  { for k in CELL_VERDICT CELL_REASON CELL_ON CELL_OFF CELL_REP CELL_PRE CELL_LOAD CELL_KLSHAPE CELL_DUMPS \
              CELL_REPLAY_DUMPS CELL_INJ CELL_FWLINE CELL_WATCH_SELFCHECK; do
      printf '%s=%q\n' "$k" "${!k:-}"
    done; } > "$OUT/cell.env"
}
say() { printf '%s\n' "$*" >> "$OUT/cell.log"; }
# THE CAPTURE ENDS ON EVERY PATH, INCLUDING THE ONES THAT GIVE UP: a logcat left running outlives the cell and writes into
# a file the next cell may read.
trap 'write_env; anr_log_stop' EXIT
# A CELL THAT BUILT THE SESSION HAS NO BUSINESS TAPPING THROUGH A CRASH NOTICE IT IS ABOUT TO REPORT. fresh() calls tapt to
# clear an "isn't responding" dialog; here that refusal is deliberate, and the reason fresh() then gives names the dialog.
tapt() { return 1; }
# texts NAME: the text attributes of a dump this call took. The same two lines every driver in this tree defines, and the
# cell needs it because anr_stall_leg waits for the editor through it.
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
dev_size() { adb shell "wc -c < '$1'" 2>/dev/null | tr -d '\r '; }

give_up() { # $1 = why the session could not be built: no reading of the trigger, and the reason is the cell's own
  CELL_VERDICT=NO-SIGNAL; CELL_REASON=$1
  say "NO-SIGNAL: $1"
  exit 0
}

# ---- THE PRECONDITIONS THE CELL CANNOT BUILD A SESSION WITHOUT --------------------------------------
command -v adb >/dev/null 2>&1 || give_up "adb is not on this host, so no session could be built and nothing about the app was measured"
[ -f "$APK" ] || give_up "the APK '$APK' is not on this host, so nothing could be installed and nothing about the app was measured"
adb wait-for-device >/dev/null 2>&1
STATE=$(adb get-state 2>/dev/null | tr -d '\r')
[ "$STATE" = device ] || give_up "no device in state 'device' (adb reported '${STATE:-nothing}'), so no session could be built"

# ---- THE CAPTURE IS THE CELL'S, AND IT STARTS BEFORE THE INSTALL -----------------------------------
anr_log_start "$OUT/logcat-cell.txt"
say "capture: $OUT/logcat-cell.txt, the cell's own logcat, started before the install; the device buffer was not cleared"
anr_suppress "$OUT" cell || true

# ---- THE BUILD --------------------------------------------------------------------------------------
if ! adb install -r -t "$APK" >> "$OUT/cell.log" 2>&1; then
  give_up "the APK could not be installed ($(tail -1 "$OUT/cell.log" | cut -c1-200)), so no session could be built"
fi
say "installed: $APK"
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1

# ---- THE FIXTURE: 12 MB, THE SIZE THE DEFECT WAS SEEN WITH -----------------------------------------
# Run 48192680555's ANR was an input-dispatch timeout with a 12 MB tab open, so the replay drives a session with one open.
# The generator is the one R01-SAF-12MB already uses: 400000 lines of "line of text <n> abcdefghijklmnop", about 12.8 MB,
# over the 1 MiB cap so the app opens it as its capped read-only window - the state the tab was in when the ANR happened.
FIX=big12-anrcell.txt; DIR=/sdcard/Download
python3 -c "open('/tmp/$FIX','w').write(''.join('line of text %d abcdefghijklmnop\n'%i for i in range(400000)))"
FSIZE=$(wc -c < "/tmp/$FIX" | tr -d ' ')
adb push "/tmp/$FIX" "$DIR/$FIX" >/dev/null 2>&1 || give_up "the 12 MB fixture could not be pushed to $DIR/$FIX, so the session the defect was seen in could not be built"
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$DIR/$FIX" >/dev/null 2>&1
DEVFSIZE=$(dev_size "$DIR/$FIX")
[ "$DEVFSIZE" = "$FSIZE" ] || give_up "the fixture on the device is ${DEVFSIZE:-unreadable} bytes and the one built on the host is $FSIZE, so the document this cell would open is not the one it made"
say "fixture: $DIR/$FIX, $FSIZE bytes on the host and $DEVFSIZE on the device"

# ---- THE LOAD, BUILT BEFORE ANY TRIGGER LEG IS SPENT -----------------------------------------------
# If the session cannot be built there is nothing to prove a trigger against, so the open is attempted first and the cell
# stops here rather than after two freezes. The open goes through the VIEW intent with a MediaStore URI and an explicit
# read grant: shell cannot grant an externalstorage DocumentsProvider URI (run 46278341734, r15a_rows.sh:82), and the
# picker walk that R01-SAF-12MB uses is another row's machinery - a cell that drove it would be the second reader of it.
open12() { # opens the fixture into a tab; returns 1 with OPEN_WHY set
  local id u i
  OPEN_WHY=""
  id=$(adb shell content query --uri content://media/external/file --projection _id \
        --where "_data=\\'$DIR/$FIX\\'" 2>/dev/null | grep -o '_id=[0-9]*' | head -1 | cut -d= -f2)
  if [ -n "$id" ]; then u="content://media/external/file/$id"
  else u="content://com.android.externalstorage.documents/document/primary%3ADownload%2F$FIX"; fi
  say "open: VIEW $u -t text/plain --grant-read-uri-permission -n $PKG/.MainActivity"
  adb shell am start -a android.intent.action.VIEW -d "$u" -t text/plain --grant-read-uri-permission -n $PKG/.MainActivity \
    >> "$OUT/am-start.log" 2>&1
  for i in $(seq 1 15); do
    sleep 1
    dump_to opened12 || { OPEN_WHY="no readable hierarchy after the VIEW intent: $(dump_reason)"; continue; }
    grep -qF "$FIX" "$OUT/opened12.xml" && { OPEN_WHY=""; return 0; }
    OPEN_WHY="the dump carries no node naming $FIX, so the document did not open"
  done
  return 1
}
fresh || give_up "the app never reached the editor, so the session the defect was seen in could not be built: ${FRESH_FAILED:-no reason recorded}"
open12 || give_up "the 12 MB document did not open (${OPEN_WHY:-no reason recorded}), so the session the defect was seen in could not be built; the replay is not run"
say "load: cold start, then $FIX open in a tab - the session the ANR was seen in"
CELL_LOAD="the session was built here rather than inherited: the APK was installed, the app cold-started, and $FIX ($FSIZE bytes) opened in a tab before the stream started"

# ---- THE TRIGGER, PROVED BOTH WAYS, ON THE LEGS THAT DO NOT NEED THE LOAD ---------------------------
# Legs 1 and 2 restart the app (anr_stall_leg force-stops it), which closes the tab - so they prove the trigger on an
# editor with frames running, which is all they ever needed, and the load is rebuilt for the replay below.
ARM=$OUT/anr-stall; rm -rf "$ARM"; mkdir -p "$ARM"; : > "$ARM/row.log"
anr_stall_leg "$ANR_TRIGGER_FRAMES" "$ARM/ctl-on" "leg 1 (trigger armed at $ANR_TRIGGER_FRAMES frames, 3000ms freeze)" 3000 1.5
ondump=$(grep -c "carries this app's stack" "$ARM/ctl-on/dumps.log" 2>/dev/null || true); ondump=${ondump:-0}
CELL_ON="${WATCH_FIRES:-?} fire(s) in ${WATCH_SECS:-?}s, ${WATCH_STALLS:-?} app stall(s) seen, largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, $ondump dump(s) carrying this app's stack"
[ "$ondump" -gt 0 ] && CELL_ON="$CELL_ON; $(grep -m1 "carries this app's stack" "$ARM/ctl-on/dumps.log" | cut -c1-340)"
FREEZE=3000; LEAD=1.5; RETRY=""
if [ "$ondump" -eq 0 ]; then
  RETRY="; the first attempt fired nothing, so it was retried with a 4000ms hold under a 3s-warm key burst"
  anr_stall_leg "$ANR_TRIGGER_FRAMES" "$ARM/ctl-on2" "leg 1 retry (4000ms hold, 3s-warm burst)" 4000 3
  ondump=$(grep -c "carries this app's stack" "$ARM/ctl-on2/dumps.log" 2>/dev/null || true); ondump=${ondump:-0}
  CELL_ON="retry: ${WATCH_FIRES:-?} fire(s) in ${WATCH_SECS:-?}s, ${WATCH_STALLS:-?} app stall(s) seen, largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, $ondump dump(s) carrying this app's stack (first attempt: $CELL_ON)"
  [ "$ondump" -gt 0 ] && CELL_ON="$CELL_ON; $(grep -m1 "carries this app's stack" "$ARM/ctl-on2/dumps.log" | cut -c1-340)"
  FREEZE=4000; LEAD=3
fi
CELL_PRE=$(anr_stall_pre "${WATCH_FIRES:-0}" "$ANR_TRIGGER_FRAMES" "${WATCH_SECS:-?}" "${WATCH_STALLS:-?}" "${WATCH_MAXF:-none}")
anr_stall_leg "$ANR_TRIGGER_OFF_FRAMES" "$ARM/ctl-off" "leg 2 (trigger out of reach at $ANR_TRIGGER_OFF_FRAMES frames, ${FREEZE}ms freeze)" "$FREEZE" "$LEAD"
offdump=$(grep -c "carries this app's stack" "$ARM/ctl-off/dumps.log" 2>/dev/null || true); offdump=${offdump:-0}
CELL_OFF="$offdump dump(s) with the trigger at $ANR_TRIGGER_OFF_FRAMES frames under the same ${FREEZE}ms hold, while the watcher still saw ${WATCH_STALLS:-?} app stall(s), largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none}"
CELL_DUMPS=$ondump

# ---- THE REPLAY, IN THE SESSION THE CELL BUILT ------------------------------------------------------
# THE LOAD IS REBUILT, NOT ASSUMED: legs 1 and 2 restarted the app, so the document is opened again and the monkey is
# pointed at a running app. `monkey -p` sends its launch intent first; with the tab already open that brings the session
# forward rather than replacing it, which is the difference between replaying the defect and replaying a cold start.
if ! fresh; then
  give_up "the app never reached the editor for the replay (${FRESH_FAILED:-no reason recorded}), so the replay was not run"
fi
if ! open12; then
  give_up "the 12 MB document did not open for the replay (${OPEN_WHY:-no reason recorded}), so the replay was not run and this cell has no reading of the trigger"
fi
REPLAY=$ARM/replay; rm -rf "$REPLAY"; mkdir -p "$REPLAY"
MARK=$(anr_log_lines)
STOPF=$REPLAY.stop; rm -f "$STOPF"
anr_stall_watch "$MARK" "$ANR_TRIGGER_FRAMES" "$REPLAY" "$ANR_WATCH_MAX_FIRES" 300 "$STOPF" &
W=$!
stdbuf -oL adb shell monkey -p $PKG -s $ANR_SEED -v --throttle $MONKEY_THROTTLE --pct-syskeys 0 --pct-appswitch 0 \
  --pct-nav 0 --pct-majornav 0 --ignore-security-exceptions $MONKEY_EVENTS > "$REPLAY/monkey-stall.txt" 2>&1 &
MK=$!
# THE REPLAY HAS TO BE DRIVING THE OPEN DOCUMENT, AND THE CELL ASKS RATHER THAN ASSUMES. `monkey -p` sends a launch intent
# first; MainActivity is launchMode=singleTask, which is why that launch should bring the open tab forward instead of
# replacing it - but a cell that read a cold start and reported a stall would be measuring the wrong session and calling it
# green, so the tab is confirmed from the screen a few seconds into the stream. The dump is itself a perturbation of those
# seconds, and the evidence says so rather than leaving a reader to wonder what the dump did to the numbers.
REPLAY_TAB=no; REPLAY_TAB_WHY=""; REPLAY_TAB_AT=0
for i in 1 2 3; do
  sleep 1
  REPLAY_TAB_AT=$i
  if dump_to replay-tab; then
    if grep -qF "$FIX" "$OUT/replay-tab.xml"; then REPLAY_TAB=yes; REPLAY_TAB_WHY=""; break; fi
    REPLAY_TAB_WHY="the dump taken ${i}s into the replay carries no node naming $FIX"
  else
    REPLAY_TAB_WHY="no readable hierarchy ${i}s into the replay: $(dump_reason)"
  fi
done
say "replay tab check at ${REPLAY_TAB_AT}s: $REPLAY_TAB${REPLAY_TAB_WHY:+ ($REPLAY_TAB_WHY)}"
wait "$MK" 2>/dev/null || true
sleep 2
: > "$STOPF"; wait "$W" 2>/dev/null || true
eval "$(anr_stall_end "$REPLAY")"
CELL_REPLAY_DUMPS=$(grep -c "carries this app's stack" "$REPLAY/dumps.log" 2>/dev/null || true); CELL_REPLAY_DUMPS=${CELL_REPLAY_DUMPS:-0}
CELL_INJ=$(grep -o 'Events injected: [0-9]*' "$REPLAY/monkey-stall.txt" 2>/dev/null | grep -o '[0-9]*$' | head -1); CELL_INJ=${CELL_INJ:-0}
CELL_FWLINE=$(grep -m1 "Input dispatching timed out" "$REPLAY/raw.jsonl" 2>/dev/null | cut -c1-200)
CELL_WATCH_SELFCHECK=${WIN_SELFCHECK:-ok}
if [ "$CELL_REPLAY_DUMPS" -gt 0 ]; then
  mainf=$(grep -m1 "main thread:" "$REPLAY/dumps.log" | sed 's/.*main thread: //' | cut -c1-160)
  CELL_REP="the replay caught it: ${WATCH_FIRES:-?} trigger(s) over $ANR_TRIGGER_FRAMES frames and $CELL_REPLAY_DUMPS dump(s) carrying this app's stack (${mainf:-the dump read no main frame}); $(grep -m1 "trigger " "$REPLAY/dumps.log" | cut -c1-300)"
else
  CELL_REP="no stall of this app reached $ANR_TRIGGER_FRAMES frames (about 2505ms) in ${WATCH_SECS:-?}s of replay, so no dump was taken; the largest app stall the watcher saw was ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, ${WATCH_STALLS:-?} app stall(s) in the window"
fi
CELL_REP="$CELL_REP; the stream injected $CELL_INJ of $MONKEY_EVENTS events on seed ${ANR_SEED}; the framework's dispatch-timeout line $( [ -n "$CELL_FWLINE" ] && echo "appeared in the window: $CELL_FWLINE" || echo "did not appear in the replay window" )"
say "replay: $CELL_REP"
# A REPLAY THAT DID NOT RUN AGAINST THE OPEN DOCUMENT IS NOT THIS ROW'S READING. The stall numbers above were measured, but
# in a session the cell did not mean to build, so they are reported as what they are - no reading of the trigger - rather
# than as a quiet or a caught stall. This is the load rule one step further in: the cell has to establish its own
# precondition, not just attempt it.
if [ "$REPLAY_TAB" != yes ]; then
  give_up "the replay did not run against the open document (${REPLAY_TAB_WHY:-no reason recorded}), so this leg measured a different session; the replay read: $CELL_REP"
fi
CELL_REP="$CELL_REP; the tab was confirmed from a dump taken ${REPLAY_TAB_AT}s into the stream, which perturbs those seconds"

# ---- WHICH BUILD SHAPE CARRIES THE PER-KEY LOG, READ FROM THE CELL'S OWN STREAM ---------------------
# A leg that finds no key lines has two possible causes and they must not print the same words: the app took no keys, or
# this APK cannot log them.
if grep -q 'key-log=all' "$(anr_log_path)" 2>/dev/null; then
  CELL_KLSHAPE="this build writes the per-key line for every key (key-log=all in its own startup log)"
else
  CELL_KLSHAPE="this build writes the per-key line for the DPAD pair only (no key-log=all line in its log), so a key other than DPAD_DOWN or DPAD_UP has no line in it"
fi

# ---- THE VERDICT: THE TRIGGER PATH, PROVED BOTH WAYS IN THIS CELL -----------------------------------
# A hold the frame source cannot account for is not a quiet reading: the cell refuses it rather than printing a number
# from a window it did not open (run 48949309334 printed pre-freeze jank as the hold's stall).
if [ "$CELL_WATCH_SELFCHECK" != ok ]; then
  give_up "the frame source cannot account for the hold this leg applied, so this cell has no reading of the trigger: $CELL_WATCH_SELFCHECK${RETRY}"
fi
if [ "$ondump" -gt 0 ] && [ "$offdump" -eq 0 ] && [ -n "${WATCH_MAXF:-}" ]; then
  CELL_VERDICT=PASS; CELL_REASON=""
  say "PASS: the trigger was proved both ways"
else
  CELL_VERDICT=NO-SIGNAL
  CELL_REASON="the trigger path is not proved in this cell, so a quiet replay is not evidence about the defect: ${CELL_PRE}the armed leg read $CELL_ON; the out-of-reach leg read $CELL_OFF (both legs must hold - the first says the dump happens, the second says it happens because of the trigger)${RETRY}"
  say "NO-SIGNAL: $CELL_REASON"
fi
exit 0

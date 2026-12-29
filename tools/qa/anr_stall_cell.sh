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
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2
if [ -z "$APK" ]; then
  printf 'harness: %s: the APK is required and no argument was given. usage: anr_stall_cell.sh app-debug.apk outdir\n' "${0##*/}" >&2
  exit 2
fi
OUT=${2:-anr-cell-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/cell.log"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/anr_stall_cell.inc.sh"
# THE CELL REFUSES BEFORE IT TOUCHES THE DEVICE WHEN ITS OWN FRAME TOOLS ARE NOT THERE. anr_stall_tools carries the why:
# a leg whose watcher never started writes a NO-SIGNAL that reads like a quiet app, so a missing tool is a cell that did
# not finish rather than a cell with a reading. It goes here, before the install, so a bad copy costs one second instead of
# an install, a cold start and a 12 MB open that end in four empty leg directories.
if ! _tools_refusal=$(anr_stall_tools 2>&1); then
  printf '%s\n' "$_tools_refusal" | tee -a "$OUT/cell.log"
  exit 1
fi
. "$(dirname "$0")/lib/dump.inc.sh"
# THE CELL WRITES ITS OWN ROW, through the one implementation of that emitter this tree has. Run 49183159009 stopped at
# setup with a real reason in cell.env and the run reported "split-out/results.md was absent" - so the outcome a reader
# saw was a missing file rather than the reason, which is the defect class this project keeps removing. A cell that runs
# alone has to look like every other script that runs alone: a results.md with a header and one row in it.
. "$(dirname "$0")/lib/rows.inc.sh"
. "$(dirname "$0")/lib/logcount.inc.sh"   # count_read()/count_occurrences(): a count that can say the read failed
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"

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
# THE ROW CARRIES THE REASON, WHICHEVER WAY THE CELL ENDED. A PASS row is written here rather than through an emitter
# because this cell's pass sentence is its own; the NO-SIGNAL path goes through lib/rows.inc.sh's resn, which is the same
# emitter the driver's rows use, so a NO-SIGNAL reads the same wherever it was produced. When the driver invokes the cell
# this file lands in the arm directory beside the cell's other artifacts, which is where a reader of that arm would look
# for it anyway.
write_row() {
  local feat="a main-thread dump is taken when the app reports a stall over the bar, so the next occurrence is captured instead of lost"
  # THE WINDOW CURSOR READS THIS FILE, so it exists even when the cell gave up before starting a capture: row_window.inc.sh
  # opens ${OUT}/logcat-full.txt unconditionally, and on the paths that stop at a precondition the shell printed "No such
  # file or directory" onto stderr for a run that had nothing to say there. An empty file is the truthful state - no lines
  # were captured - and it costs the cursor nothing.
  : >> "$OUT/logcat-full.txt" 2>/dev/null || true
  case "${CELL_VERDICT:-NO-SIGNAL}" in
    PASS) printf '| ANR-STALL | %s | PASS | the trigger was proved both ways in a session the cell built: %s. %s; and the same hold with the trigger at %s frames produced %s. %s; %s |\n' \
            "$feat" "$CELL_LOAD" "$CELL_ON" "$ANR_TRIGGER_OFF_FRAMES" "$CELL_OFF" "$CELL_REP" "$CELL_KLSHAPE" >> "$OUT/results.md" ;;
    *)    resn ANR-STALL "$feat" 0 "${CELL_REASON:-the cell ended without a reason} The session was built here rather than inherited: ${CELL_LOAD:-nothing was built before the cell stopped}. The replay read: ${CELL_REP:-the replay did not run}" ;;
  esac
}
# THE CAPTURE ENDS ON EVERY PATH, INCLUDING THE ONES THAT GIVE UP: a logcat left running outlives the cell and writes into
# a file the next cell may read. The row is written here too, so no path can end without one.
trap 'write_env; write_row; anr_log_stop' EXIT
# A CELL THAT BUILT THE SESSION HAS NO BUSINESS TAPPING THROUGH A CRASH NOTICE IT IS ABOUT TO REPORT. fresh() calls tapt to
# clear an "isn't responding" dialog; here that refusal is deliberate, and the reason fresh() then gives names the dialog.
tapt() { return 1; }
# texts NAME: the text attributes of a dump this call took. The same two lines every driver in this tree defines, and the
# cell needs it because anr_stall_leg waits for the editor through it.
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
dev_size() { adb shell "wc -c < '$1'" 2>/dev/null | tr -d '\r '; }
# alive(): lib/rows.inc.sh's resn asks whether the app is still up before it writes its NO-SIGNAL row, and alive is one of the
# helpers every driver defines for itself rather than one a lib owns. Without it the shell printed "alive: command not
# found" and resn fell through to FAIL - a NO-SIGNAL row reported as a measurement, which is the one thing that status
# must never be.
alive() { adb shell pidof $PKG >/dev/null 2>&1; }

# DIAG IS THE CELL'S OWN DEVICE STATE, AND IT RIDES ON EVERY GIVE-UP REASON. Run 49194877368 gave up saying the
# documents URI was refused, and the artifact could not answer the two questions that mattered next - what uid am start
# was running as, and whether MediaStore ever had a row for the fixture. A third failure should answer them in the row
# rather than cost another dispatch.
DIAG=""
give_up() { # $1 = why the session could not be built: no reading of the trigger, and the reason is the cell's own
  CELL_VERDICT=NO-SIGNAL; CELL_REASON="$1${DIAG:+ [$DIAG]}"
  say "NO-SIGNAL: $1${DIAG:+ [$DIAG]}"
  exit 0
}

# ---- THE PRECONDITIONS THE CELL CANNOT BUILD A SESSION WITHOUT --------------------------------------
command -v adb >/dev/null 2>&1 || give_up "adb is not on this host, so no session could be built and nothing about the app was measured"
[ -f "$APK" ] || give_up "the APK '$APK' is not on this host, so nothing could be installed and nothing about the app was measured"
adb wait-for-device >/dev/null 2>&1
STATE=$(adb get-state 2>/dev/null | tr -d '\r')
[ "$STATE" = device ] || give_up "no device in state 'device' (adb reported '${STATE:-nothing}'), so no session could be built"

# ---- ROOT, BEFORE THE CAPTURE, BECAUSE THE SHELL UID CANNOT GRANT THE URI THE OPEN NEEDS ----------------
# THE EXCEPTION THIS FIXES IS IN THE RECORD: run 49194877368 opened by the documents URI and am start threw a
# SecurityException - shell UID 2000 cannot grant an externalstorage DocumentsProvider URI. This tree has had the answer
# since r15a's third revision and says so at r15a_rows.sh:13-14: the CI emulator images are userdebug, so `am start` can
# run as root, and `adb root` restarts adbd - which is why it has to happen BEFORE any capture is started, in the same
# order r15a uses (root, wait-for-device, then logcat). Nine scripts in this tree do this; the cell was the one that did
# not, so it inherited the URI logic without the thing that makes the URI grantable.
ADB_UID_BEFORE=$(adb shell id 2>/dev/null | tr -d '\r')
ROOT_OUT=$(adb root 2>&1 | tr -d '\r')
if printf '%s' "$ROOT_OUT" | grep -qi 'cannot run as root'; then
  # A PRODUCTION BUILD CANNOT DO THIS, AND THE CELL SAYS SO RATHER THAN LETTING THE NEXT GRANT FAIL SILENTLY. The file://
  # route below needs no grant at all, so the open still has a way through; the fallbacks behind it do not.
  ROOT_STATE="adb root refused (${ROOT_OUT:-no output}); am start runs as ${ADB_UID_BEFORE:-an unknown uid}"
else
  adb wait-for-device >/dev/null 2>&1; sleep 3
  ROOT_STATE="adb root requested; am start runs as $(adb shell id 2>/dev/null | tr -d '\r')"
fi
DIAG="adb: $ROOT_STATE (before the request: ${ADB_UID_BEFORE:-unknown})"
say "$DIAG"

# CORRECTION TO THE COMMIT BODY ABOVE (54a20444), WHICH SAID "nine scripts run adb root". That was a file count from
# `grep -l`, and one of the nine files it found - apply_patch.sh:337 - names adb root only in a comment. The census is a
# list, not a number: `git grep -n -E '^[^#]*adb root' 063a1aec -- tools/qa` gives ten lines in eight files, and
# caret_rows.sh:66 is an echo that reports the value rather than setting it, so the real invocations at that commit are
# nine, in eight files: caret_rows.sh:59, preview_scale.sh:73 and :178, qa_matrix.sh:34, qa_touch.sh:216,
# r12_kotlin_rows.sh:18, r15a_rows.sh:14, run_f01_f22.sh:34, tablet_rows.sh:72. This file adds one at :104, and :108/:111
# are strings rather than invocations, so the census at the commit that carries this note is ten in nine.

# ---- THE CAPTURE IS THE CELL'S, AND IT STARTS BEFORE THE INSTALL -----------------------------------
# THE FILE IS NAMED WHAT THE REST OF THE TREE READS. anr_log_path() is the one owner of the path, but two other readers
# spell the name themselves - crashed() and row_window.inc.sh both look for ${OUT}/logcat-full.txt - so a capture called
# anything else leaves them reading a file that is not there. Inside the cell's own directory, logcat-full.txt IS the
# cell's stream, and the directory is what makes it the cell's.
anr_log_start "$OUT/logcat-full.txt"
say "capture: $OUT/logcat-full.txt, the cell's own logcat, started before the install; the device buffer was not cleared"
anr_suppress "$OUT" cell || true

# ---- THE BUILD --------------------------------------------------------------------------------------
if ! adb install -r -t "$APK" >> "$OUT/cell.log" 2>&1; then
  give_up "the APK could not be installed ($(tail -1 "$OUT/cell.log" | cut -c1-200)), so no session could be built"
fi
say "installed: $APK"
# DECLARING THE PERMISSION IS NOT HOLDING IT. Run 49196018108 opened the fixture by file:// as root and the app answered
# "Open failed: ... EACCES (Permission denied)" - MANAGE_EXTERNAL_STORAGE is declared in AndroidManifest.xml:7, and on this
# image the app still did not have all-files access. The grant is an appop and it is recorded rather than assumed: the
# value is read back and it rides the row, so a fourth run either has the grant or says it does not.
APPOPS_OUT=$(adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow 2>&1 | tr -d '\r')
APPOPS_READ=$(adb shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>&1 | tr -d '\r' | sed 's/^MANAGE_EXTERNAL_STORAGE:[[:space:]]*//' | head -1)
DIAG="$DIAG; MANAGE_EXTERNAL_STORAGE: ${APPOPS_READ:-unreadable}${APPOPS_OUT:+ (set said: $APPOPS_OUT)}"
say "appops: MANAGE_EXTERNAL_STORAGE read back as '${APPOPS_READ:-unreadable}'${APPOPS_OUT:+; set said '$APPOPS_OUT'}"
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1

# ---- THE FIXTURE: 12 MB, THE SIZE THE DEFECT WAS SEEN WITH -----------------------------------------
# Run 48192680555's ANR was an input-dispatch timeout with a 12 MB tab open, so the replay drives a session with one open.
# The generator is the one R01-SAF-12MB already uses: 400000 lines of "line of text <n> abcdefghijklmnop", which measured
# 14,688,890 bytes on the device in run 49183159009 - over the 1 MiB cap, so the app opens it as its capped read-only
# window, the state the tab was in when the ANR happened.
FIX=big12-anrcell.txt; DIR=/sdcard/Download
python3 -c "open('/tmp/$FIX','w').write(''.join('line of text %d abcdefghijklmnop\n'%i for i in range(400000)))"
FSIZE=$(wc -c < "/tmp/$FIX" | tr -d ' ')
adb push "/tmp/$FIX" "$DIR/$FIX" >/dev/null 2>&1 || give_up "the 12 MB fixture could not be pushed to $DIR/$FIX, so the session the defect was seen in could not be built"
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$DIR/$FIX" >/dev/null 2>&1
DEVFSIZE=$(dev_size "$DIR/$FIX")
[ "$DEVFSIZE" = "$FSIZE" ] || give_up "the fixture on the device is ${DEVFSIZE:-unreadable} bytes and the one built on the host is $FSIZE, so the document this cell would open is not the one it made"
say "fixture: $DIR/$FIX, $FSIZE bytes on the host and $DEVFSIZE on the device"
MEDIA_ROWS="not queried"
DIAG="$DIAG; fixture on device: ${DEVFSIZE:-unreadable} bytes"

# ---- THE LOAD, BUILT BEFORE ANY TRIGGER LEG IS SPENT -----------------------------------------------
# If the session cannot be built there is nothing to prove a trigger against, so the open is attempted first and the cell
# stops here rather than after two freezes. Three routes, tried in the order that asks the fewest other parties: a file://
# URI, which asks nobody (the app reads the path itself under MANAGE_EXTERNAL_STORAGE); a MediaStore row, which shell can
# read and grant; and the documents URI, which shell can only grant when am start runs as root - the failure recorded at
# r15a_rows.sh:82 and fixed in this cell by the adb root above. The picker walk R01-SAF-12MB uses is another row's
# machinery - a cell that drove it would be the second reader of it.
try_view() { # $1 = uri, $2 = the route's name; returns 0 when the dump names the fixture, and OPEN_ROUTE says which way
  local u="$1" i
  say "open: trying $2 - VIEW $u -t text/plain --grant-read-uri-permission -n $PKG/.MainActivity"
  : > "$OUT/am-start.log"
  adb shell am start -a android.intent.action.VIEW -d "$u" -t text/plain --grant-read-uri-permission -n $PKG/.MainActivity \
    >> "$OUT/am-start.log" 2>&1
  for i in $(seq 1 15); do
    sleep 1
    if dump_to opened12; then
      # THE OPEN IS THE DOCUMENT, NOT ITS NAME - lib/anr_stall_cell.inc.sh owns the test and says why it changed.
      OPEN_SIGNAL=$(anr_stall_open_signal "$OUT/opened12.xml" "$FIX" "$FSIZE")
      if [ -n "$OPEN_SIGNAL" ]; then OPEN_ROUTE="$2"; OPEN_WHY=""; return 0; fi
      OPEN_WHY="$(anr_stall_open_why "$OUT/opened12.xml" "$FIX" "$FSIZE"); after the open by $2 (am start said: $(tr '\n' ' ' < "$OUT/am-start.log" | cut -c1-200))"
    else
      OPEN_WHY="no readable hierarchy after the VIEW intent by $2: $(dump_reason)"
    fi
  done
  return 1
}
open12() { # opens the fixture into a tab; returns 1 with OPEN_WHY set
  local id u i
  OPEN_WHY=""; OPEN_ROUTE=""; OPEN_SIGNAL=""
  # FILE:// FIRST, BECAUSE IT ASKS NOBODY FOR PERMISSION. The app takes ACTION_VIEW/ACTION_EDIT and hands the data to
  # openUri (MainActivity.kt:1168-1172), openUri reads through ContentResolver (:4889, :4904, :4909) which handles the
  # file scheme, and r15a_rows.sh:118 already sends a file:// VIEW to this same component. The app declares
  # MANAGE_EXTERNAL_STORAGE (AndroidManifest.xml:7), so it can read the path itself: no MediaStore row, no URI grant, no
  # scanner to wait for. That is the difference between removing the dependency and racing it.
  if try_view "file://$DIR/$FIX" "a file:// URI to $DIR/$FIX, which needs no grant from anyone"; then return 0; fi
  local why_file="$OPEN_WHY"
  # THE MEDIA ROW IS NOT THERE THE INSTANT THE FILE LANDS, and the first execution proved it: run 49183159009 built and
  # pushed the fixture and then queried MediaStore immediately, got nothing, fell back to the documents URI - which shell
  # cannot grant, the failure recorded at r15a_rows.sh:82 - and the document never opened. The scan is asynchronous; the
  # broadcast asks for it and nothing waits for it. So the query polls, and the route it took is named in the reason
  # either way.
  for i in $(seq 1 20); do
    id=$(adb shell content query --uri content://media/external/file --projection _id \
          --where "_data=\\'$DIR/$FIX\\'" 2>/dev/null | grep -o '_id=[0-9]*' | head -1 | cut -d= -f2)
    [ -n "$id" ] && break
    sleep 1
  done
  MEDIA_ROWS="$([ -n "$id" ] && echo "1 row (_id=$id) after ${i}s" || echo "no row after 20s")"
  DIAG="$DIAG; MediaStore rows naming $FIX: $MEDIA_ROWS"
  if [ -n "$id" ]; then
    u="content://media/external/file/$id"
    try_view "$u" "a MediaStore row ($id) after ${i}s" && return 0
  else
    u="content://com.android.externalstorage.documents/document/primary%3ADownload%2F$FIX"
    try_view "$u" "the documents URI, because no MediaStore row named the fixture after 20s" && return 0
  fi
  OPEN_WHY="$why_file; then $OPEN_WHY"
  return 1
}
fresh || give_up "the app never reached the editor, so the session the defect was seen in could not be built: ${FRESH_FAILED:-no reason recorded}"
open12 || give_up "the 12 MB document did not open (${OPEN_WHY:-no reason recorded}), so the session the defect was seen in could not be built; the replay is not run"
say "load: cold start, then $FIX open in a tab - the session the ANR was seen in"
# CELL_LOAD IS DERIVED FROM THE TEST THAT PASSED, NOT NARRATED FROM THE INTENT. Run 49196018108 wrote "opened in a tab"
# over a dump that said "Cannot open file"; a sentence a reader would quote has to be the same fact the open was accepted
# on, so it names which signal answered and where that signal was read.
# WHICH SIGNAL ANSWERED IS PART OF THE SENTENCE, because the three are not equally strong: a capped status line is the
# document reporting its own size, the editor's text is the document's own bytes, and a tab is the app's chrome. A reader
# quoting this row should be able to see which one it stands on.
case "${OPEN_SIGNAL:-}" in
  status) CELL_LOAD="the session was built here rather than inherited: the APK was installed, the app cold-started, and $FIX ($FSIZE bytes) is open as a capped tab before the stream started - confirmed from $OUT/opened12.xml by the app's own status line ($(anr_stall_capped_read "$OUT/opened12.xml")), with no failure dialog on screen" ;;
  text)   CELL_LOAD="the session was built here rather than inherited: the APK was installed, the app cold-started, and $FIX ($FSIZE bytes) is open in a tab before the stream started - confirmed from $OUT/opened12.xml by the document's own first line, with no failure dialog on screen" ;;
  *)      CELL_LOAD="the session was built here rather than inherited: the APK was installed, the app cold-started, and $FIX ($FSIZE bytes) is open in a tab before the stream started - confirmed from $OUT/opened12.xml by the app's own tab chrome (\"Close tab $FIX\") and by the absence of the failure dialog, which is the weakest of the three signals and is reported as such ($(anr_stall_capped_note "$OUT/opened12.xml" "$FSIZE"))" ;;
esac

# ---- THE TRIGGER, PROVED BOTH WAYS, ON THE LEGS THAT DO NOT NEED THE LOAD ---------------------------
# Legs 1 and 2 restart the app (anr_stall_leg force-stops it), which closes the tab - so they prove the trigger on an
# editor with frames running, which is all they ever needed, and the load is rebuilt for the replay below.
# WHAT THE ARMED LEG'S LARGEST-STALL FIGURE IS, AND WHAT IT IS NOT. The leg applies a 3000ms SIGSTOP on purpose and the
# watcher reads the app's own "Skipped N frames!" lines around it, so the number is how much skipped-frame work the app
# reported while frozen and recovering - not how long its main thread took to dispatch an input. A number that can exceed
# the perturbation that produced it (run 49210650347 reported 244 frames, about 4075ms, against a 3000ms freeze) is
# measuring where the freeze landed and what the app did afterwards. So 244 on product 3ddc544b and 118 on 5281d068 are
# NOT a product comparison and must not be put in a sentence about input-dispatch latency; the leg exists to prove the
# trigger fires, and that is the only claim it carries.
ARM=$OUT/anr-stall; rm -rf "$ARM"; mkdir -p "$ARM"; : > "$ARM/row.log"
# A LEG THAT NEVER APPLIED ITS HOLD IS NOT A LEG THAT MEASURED SILENCE, so the refusal is set by the leg and read here.
HOLD_REFUSAL=""
anr_stall_leg "$ANR_TRIGGER_FRAMES" "$ARM/ctl-on" "leg 1 (trigger armed at $ANR_TRIGGER_FRAMES frames, 3000ms freeze)" 3000 1.5
# THE FIRST ATTEMPT'S COUNT IS THE SAME READ AS THE RETRY'S, and it decides whether there IS a retry: a dumps.log that
# could not be read used to read as "the first attempt fired nothing", which sends the leg into a retry it does not need and
# then reports the retry's answer as the run's.
if ! count_read "$ARM/ctl-on/dumps.log" "carries this app's stack"; then
  ondump=0; DUMPS_UNREAD0="$LC_WHY"
else
  ondump=$LC_N; DUMPS_UNREAD0=""
fi
CELL_ON="${WATCH_FIRES:-?} fire(s) in ${WATCH_SECS:-?}s, ${WATCH_STALLS:-?} app stall(s) seen, largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, $ondump dump(s) carrying this app's stack"
[ -n "$DUMPS_UNREAD0" ] && CELL_ON="$CELL_ON; the first attempt's dumps.log could not be read ($DUMPS_UNREAD0), so whether it fired is not known from the file - the retry below is taken anyway and its own count is named separately"
[ -s "$ARM/ctl-on/watch-unread.txt" ] && CELL_ON="$CELL_ON; $(cat "$ARM/ctl-on/watch-unread.txt")"
[ -s "$ARM/ctl-on2/watch-unread.txt" ] && CELL_ON="$CELL_ON; retry: $(cat "$ARM/ctl-on2/watch-unread.txt")"
[ "$ondump" -gt 0 ] && CELL_ON="$CELL_ON; $(grep -m1 "carries this app's stack" "$ARM/ctl-on/dumps.log" | cut -c1-340)"
FREEZE=3000; LEAD=1.5; RETRY=""
if [ "$ondump" -eq 0 ]; then
  RETRY="; the first attempt fired nothing, so it was retried with a 4000ms hold under a 3s-warm key burst"
  anr_stall_leg "$ANR_TRIGGER_FRAMES" "$ARM/ctl-on2" "leg 1 retry (4000ms hold, 3s-warm burst)" 4000 3
  if ! count_read "$ARM/ctl-on2/dumps.log" "carries this app's stack"; then
    ondump=0; DUMPS_UNREAD="$LC_WHY"
  else
    ondump=$LC_N; DUMPS_UNREAD=""
  fi
  CELL_ON="retry: ${WATCH_FIRES:-?} fire(s) in ${WATCH_SECS:-?}s, ${WATCH_STALLS:-?} app stall(s) seen, largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, $ondump dump(s) carrying this app's stack (first attempt: $CELL_ON)"
  [ -n "$DUMPS_UNREAD" ] && CELL_ON="$CELL_ON; the retry's dumps.log could not be read ($DUMPS_UNREAD), so the zero above is the file and not the run"
  [ "$ondump" -gt 0 ] && CELL_ON="$CELL_ON; $(grep -m1 "carries this app's stack" "$ARM/ctl-on2/dumps.log" | cut -c1-340)"
  FREEZE=4000; LEAD=3
fi
CELL_PRE=$(anr_stall_pre "${WATCH_FIRES:-0}" "$ANR_TRIGGER_FRAMES" "${WATCH_SECS:-?}" "${WATCH_STALLS:-?}" "${WATCH_MAXF:-none}")
anr_stall_leg "$ANR_TRIGGER_OFF_FRAMES" "$ARM/ctl-off" "leg 2 (trigger out of reach at $ANR_TRIGGER_OFF_FRAMES frames, ${FREEZE}ms freeze)" "$FREEZE" "$LEAD"
# THE OFF LEG'S ZERO IS THE PASSING ANSWER, SO IT IS READ THE WAY THE ON LEG'S IS. `grep -c ... || true` with `:-0` turned an
# unread ctl-off dumps.log into the 0 the verdict below wants, and the cell would have printed PASS on a leg whose dump was
# never read - the ON leg was fixed this way and the OFF leg was left with the swallow.
if ! count_read "$ARM/ctl-off/dumps.log" "carries this app's stack"; then
  offdump=0; OFF_UNREAD="$LC_WHY"
else
  offdump=$LC_N; OFF_UNREAD=""
fi
CELL_OFF="$offdump dump(s) with the trigger at $ANR_TRIGGER_OFF_FRAMES frames under the same ${FREEZE}ms hold, while the watcher still saw ${WATCH_STALLS:-?} app stall(s), largest ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none}${OFF_UNREAD:+; the leg-2 dumps.log could not be read ($OFF_UNREAD), so the zero above is the file and not the leg}"
CELL_DUMPS=$ondump
# PARTS 1 AND 2: THE HOLD ITSELF. `kill -STOP` failing and a selfcheck that is not ok were both printed and walked past -
# on 2026-12-23 every leg ran with no watcher at all and still reached a verdict. A leg that cannot say its hold landed has
# not measured the trigger, so the cell refuses here rather than letting a dump count stand in for it.
if [ -n "${HOLD_REFUSAL:-}" ]; then
  give_up "a leg's hold did not land, or the frame source would not account for it, so this cell has no reading of the trigger: ${HOLD_REFUSAL}"
fi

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
# WHAT THIS STREAM SENDS, WHAT IT CANNOT, AND WHY THE ANR'S KEY IS NOT THE THING TO CHASE.
#
# The ANR this arm exists for read "Waited 5000ms for KeyEvent(... keyCode=TV_NETWORK(241))". That names the event the input
# dispatcher could not DELIVER while the app's main thread was blocked - the bystander, not the cause. The app has no TV-key
# handling anywhere, so 241 cannot spend five seconds; injecting it would prove only that a key the app ignores is ignored.
# The state the timeout needed is a main-thread block of at least 5000ms with any input pending.
#
# WHERE 241 CAME FROM IS NOT ANSWERABLE FROM THIS COMMAND LINE, AND THAT IS THE POINT. monkey's syskeys bucket is HOME, BACK,
# CALL, ENDCALL, VOLUME_UP, VOLUME_DOWN, MUTE and POWER - 241 is none of them - and with --pct-anyevent absent no bucket here
# generates it at all. So the event was already outstanding from outside the stream, and the cell does not need to know which
# producer sent it: an input that is pending when the main thread blocks is all the dispatcher's message requires.
#
# AND THIS STREAM HAS NO ARROW KEYS AT ALL. --pct-nav 0 and --pct-majornav 0 remove monkey's two largest default buckets
# (~25% and ~15%), and nav is the input that scrolls a document - which is what produces sustained main-thread work on a 12 MB
# buffer. The original run (48192680555) used monkey's own default mix with a 12 MB read-only tab open, so this is not a
# lighter version of that stream; it is that stream with the input that makes the document work taken out.
#
# THE FIRST EXPERIMENT, IF THIS IS EVER REOPENED: restore --pct-nav 25 --pct-majornav 15, leave syskeys at 0, same seed,
# fixture and trigger. Two buckets move at once, so a rise past 150 frames shares the credit between them; if the largest
# stall does NOT rise, the next variable is nav alone at a higher weight - not the throttle, which changes the density of the
# load and is a different question from whether nav can make a document work hard enough to block for five seconds.
#
# WHAT THE NEXT ATTEMPT MUST RECORD, because this one cannot be reconstructed and a plausible reconstruction is worse than
# an honest gap: the full monkey command line with every --pct-*, --throttle and -s; the "Events injected:" count; the
# emulator's API level and core count; the watcher's window in seconds; and the /data/anr trace pulled while the device still
# has it. The trace is the one this cell already keeps, and it is why the next attempt is worth more than this one.
# NO stdbuf: see the note on the same command in run_f01_f22.sh - one plain redirect, grepped for ":Monkey" two seconds in,
# found the events already in the file, so nothing on this path buffers and the wrapper only looked like it did something.
adb shell monkey -p $PKG -s $ANR_SEED -v --throttle $MONKEY_THROTTLE --pct-syskeys 0 --pct-appswitch 0 \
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
    if [ -n "$(anr_stall_open_signal "$OUT/replay-tab.xml" "$FIX" "$FSIZE")" ]; then REPLAY_TAB=yes; REPLAY_TAB_WHY=""; break; fi
    REPLAY_TAB_WHY="$(anr_stall_open_why "$OUT/replay-tab.xml" "$FIX" "$FSIZE"), ${i}s into the replay"
  else
    REPLAY_TAB_WHY="no readable hierarchy ${i}s into the replay: $(dump_reason)"
  fi
done
say "replay tab check at ${REPLAY_TAB_AT}s: $REPLAY_TAB${REPLAY_TAB_WHY:+ ($REPLAY_TAB_WHY)}"
wait "$MK" 2>/dev/null || true
sleep 2
: > "$STOPF"; wait "$W" 2>/dev/null || true
eval "$(anr_stall_end "$REPLAY")"
if ! count_read "$REPLAY/dumps.log" "carries this app's stack"; then
  CELL_REPLAY_DUMPS=0; REPLAY_UNREAD="$LC_WHY"
else
  CELL_REPLAY_DUMPS=$LC_N; REPLAY_UNREAD=""
fi
CELL_INJ=$(grep -o 'Events injected: [0-9]*' "$REPLAY/monkey-stall.txt" 2>/dev/null | grep -o '[0-9]*$' | head -1); CELL_INJ=${CELL_INJ:-0}
CELL_FWLINE=$(grep -m1 "Input dispatching timed out" "$REPLAY/raw.jsonl" 2>/dev/null | cut -c1-200)
CELL_WATCH_SELFCHECK=${WIN_SELFCHECK:-ok}
if [ "$CELL_REPLAY_DUMPS" -gt 0 ]; then
  mainf=$(grep -m1 "main thread:" "$REPLAY/dumps.log" | sed 's/.*main thread: //' | cut -c1-160)
  CELL_REP="the replay caught it: ${WATCH_FIRES:-?} trigger(s) over $ANR_TRIGGER_FRAMES frames and $CELL_REPLAY_DUMPS dump(s) carrying this app's stack (${mainf:-the dump read no main frame}); $(grep -m1 "trigger " "$REPLAY/dumps.log" | cut -c1-300)"
else
  CELL_REP="no stall of this app reached $ANR_TRIGGER_FRAMES frames (about 2505ms) in ${WATCH_SECS:-?}s of replay, so no dump was taken; the largest app stall the watcher saw was ${WATCH_MAXF:-none} frames (about ${WATCH_MAXMS:-none}ms) on pid ${WATCH_MAXPID:-none} at ${WATCH_MAXAT:-none}, ${WATCH_STALLS:-?} app stall(s) in the window"
  [ -n "${REPLAY_UNREAD:-}" ] && CELL_REP="the replay's dumps.log could not be read ($REPLAY_UNREAD), so whether a dump carried this app's stack is not known - the zero above is the file, not the replay"
fi
# THE STREAM'S COST, IN SLEEPS: see anr_stall_rate for the two false alarms this unit exists to prevent.
SLEEPS=$(grep -c 'Sleeping for' "$REPLAY/monkey-stall.txt" 2>/dev/null || true); SLEEPS=${SLEEPS:-0}
ELAPSED_MS=$(grep -o 'elapsed time=[0-9]*ms' "$REPLAY/monkey-stall.txt" 2>/dev/null | grep -o '[0-9]*' | head -1); ELAPSED_MS=${ELAPSED_MS:-}
CELL_REP="$CELL_REP; $(anr_stall_rate "$CELL_INJ" "$SLEEPS" "$MONKEY_THROTTLE" "$ELAPSED_MS" 5000)"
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
if [ "$ondump" -gt 0 ] && [ "$offdump" -eq 0 ] && [ -z "${OFF_UNREAD:-}" ] && [ -n "${WATCH_MAXF:-}" ]; then
  CELL_VERDICT=PASS; CELL_REASON=""
  say "PASS: the trigger was proved both ways"
else
  CELL_VERDICT=NO-SIGNAL
  CELL_REASON="the trigger path is not proved in this cell, so a quiet replay is not evidence about the defect: ${CELL_PRE}the armed leg read $CELL_ON; the out-of-reach leg read $CELL_OFF (both legs must hold - the first says the dump happens, the second says it happens because of the trigger)${RETRY} Two halves are in this verdict and only one of them is about the app: the trigger legs above, and the replay's silence. A freeze is a valid trigger probe in this cell - the hold is applied on purpose and the frame path reports it, 181 frames against a 3000ms hold and a dump carrying this app's stack on 2026-12-23, with the same hold under an out-of-reach trigger dumping nothing - so a leg that fired nothing is a fact about that leg and not about whether a freeze can be seen. The replay's silence is a fact about its stream, and the stream's own sleep budget (the events monkey slept for, times the throttle it was given, against monkey's own elapsed time) has to be trusted before any conclusion about the input mix; this cell runs one stream, so no comparison of two streams exists here"
  say "NO-SIGNAL: $CELL_REASON"
fi
# THE TAIL, BECAUSE THIS SCRIPT HAS ONE ROW AND NO OTHER ROW CAN REPORT A DEATH. Its exit was an unconditional `exit 0`, and
# its colour comes from the workflow's FAIL-row count, so when the shared resn stopped judging (2026-12-14) a dead app in this
# cell became a MANUAL row with "app alive at row end: no" and the leg went green: this is the one script where no later row
# reports the death, so the run's own exit has to. lib/exit_tail.inc.sh makes a NO-SIGNAL row invalid (exit 2) the way it does
# in every other row script, and it is sourced here rather than copied for the reason the file itself gives.
#
# NO `# no-signal allowed:` LINE IS DECLARED FOR ANR-STALL HERE. Strict first: if this cell's NO-SIGNAL turns out to be a
# legitimate outcome on healthy builds, the declaration is a later commit with a reason and an expiry, and allowance_check's
# UNBUYABLE rule still refuses to buy a row that records the app gone or a crash in its window.
. "$(dirname "$0")/lib/exit_tail.inc.sh"

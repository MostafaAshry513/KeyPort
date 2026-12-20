#!/usr/bin/env bash
# KeyPort local-shell job-control rows: does ash have a controlling terminal, so `jobs`, `bg` and Ctrl+Z work?
# Usage: term_jobs_rows.sh app-debug.apk outdir
#
# The answer is a property of the pty, not of a feature someone wrote: the termux terminal JNI closes the master, calls
# setsid(), and only then opens the slave, which on Linux makes that terminal the session's controlling terminal - so
# ash enables monitor mode. A library upgrade, a different pty, or a shell whose stdin is not the tty would take it
# away, and until these rows nothing in the tree would have said so.
#
# Both rows read the pane's own accessibility node, so the verdict is the text on screen. The predicates are in
# tools/qa/lib/term_jobs.inc.sh and tools/qa/term_jobs_selftest.sh runs them device-free, including the shape a shell
# without job control leaves ("jobs: not found") and the near miss where the word Stopped appears in other output.
APK=$1; OUT=${2:-tj-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
declare -A K=([j]=38 [z]=54)
ctrl()  { adb shell input keycombination $CTRL "${K[$1]}"; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
. "$(dirname "$0")/lib/term_jobs.inc.sh"
# THE WRITER IS NOT COPIED HERE. plain_copies_check counts a local res() against a budget, and this script had one for
# no reason: lib/row_cells.inc.sh carries the same writer the gate's members share, with the pipe sanitiser and the
# evidence check that a local copy would silently lack.
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_node(): the quote-aware node reader, one home
. "$(dirname "$0")/lib/anr.inc.sh"        # crashed(): the crash check the shared writer calls
. "$(dirname "$0")/lib/row_cells.inc.sh"  # res(): the shared writer, not a copy of it

# alive() IS PART OF row_cells.inc.sh's CONTRACT AND IS NOT IN IT. res() and resn() call it to tell a dead app from a
# row that measured nothing, and this driver never defined it, so every one of its rows answered 127 and wrote
# NO-SIGNAL - lib_closure_check named it on 2026-12-20 and it means the file could not produce a PASS at all.
# Same definition as term_chords_rows.sh's, so the whole terminal family answers the question one way.
alive() { adb shell pidof $PKG >/dev/null; }
node_text() { # dump-id -> the TerminalPane node's text
  dump "$1" >/dev/null; text_attrs_node "$OUT/$1.xml" "$OUT/$1.textsrc.txt" app.keyport.ide.TerminalPane both; }

# THE PANE PUBLISHES ITS SCREEN IN content-desc, so this reads BOTH text and content-desc: a row reading an attribute the
# pane does not publish is measuring nothing. And an empty read is the other half of that - it is NO-SIGNAL, never a pass -
# so the callers below treat an empty string as the pane not being there rather than as a screen with nothing on it.
pane_precondition() { # dump-id -> 0 with the pane's text, 1 and a NO-SIGNAL note when the read is empty
  local t; t=$(node_text "$1" 2>/dev/null) || true
  [ -n "$t" ] && { printf '%s\n' "$t"; return 0; }
  echo "| (precondition) | the terminal pane's text is non-empty | NO-SIGNAL | the pane node read empty from text AND content-desc in $1, so no row below it measured anything |" >> "$OUT/results.md"
  return 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 12
for i in 1 2 3; do adb shell input tap 400 600; sleep 1; done
ctrl j; sleep 3
line "echo jobs-ready"; sleep 3

OPEN=$(node_text tj-open)
if [ -z "$OPEN" ] || [ "$(tj_has "$OPEN" 'jobs-ready')" = 0 ]; then
  line="| JOBS-BG | a background job is listed by jobs | NO-SIGNAL: the TerminalPane node carried no prompt, so no shell answered | tj-open.xml |"
  echo "$line" >> "$OUT/results.md"; echo "$line"
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
fi

# JOBS-BG: start a background job and ask for the list.
line "sleep 30 &"; sleep 2; line "jobs"; sleep 3
BG=$(node_text tj-bg)
res JOBS-BG "sleep 30 & then jobs: a numbered job is listed as Running (expect '[1]' and 'Running' and 'sleep 30' in the node)" "$(tj_running_ok "$BG")" "tj-bg.xml"
line "kill %1 2>/dev/null"; sleep 2

# JOBS-CTRL-Z: a foreground job, stopped by the tty, then resumed with bg.
line "sleep 30"; sleep 2
ctrl z; sleep 3
line "jobs"; sleep 3
STOP=$(node_text tj-stop)
res JOBS-CTRL-Z "Ctrl+Z on a foreground sleep then jobs: the job is listed as Stopped (expect '[1]' and 'Stopped' and 'sleep 30'; the tty raised SIGTSTP, which needs a controlling terminal)" "$(tj_stopped_ok "$STOP")" "tj-stop.xml"
line "bg"; sleep 2; line "jobs"; sleep 2
RESUMED=$(node_text tj-resumed)
res JOBS-BG-RESUME "bg resumes the stopped job and jobs lists it as Running again (expect '[1]' and 'Running')" "$(tj_running_ok "$RESUMED")" "tj-resumed.xml"
line "kill %1 2>/dev/null"; sleep 2

kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
grep -q "| FAIL |" "$OUT/results.md" && { echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; }
grep -q "NO-SIGNAL:" "$OUT/results.md" && exit 2
exit 0

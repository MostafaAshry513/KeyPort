#!/usr/bin/env bash
# The ANR-STALL cell's own facts, proved on the host, because neither can be proved on a device.
#
# TWO SUBJECTS. First the precondition clause: it must appear when a leg fired nothing and must not appear when it fired,
# and a missing reading must print as missing rather than as a zero. Second the capture: the path and the line count both
# follow ANR_LOG when a cell sets it and fall back to the run's stream when a row shares it, because a cell that read a
# file nobody was writing would report a quiet window it never watched.
#
# SABOTAGE=1 makes the clause print for a leg that did fire and makes a cell's own stream answer with the run's path, so
# the harness can red this self-test rather than take its word.
set -u
# THE LIB BELOW READS $PKG (anr_stall_cell.inc.sh:97,103,111,187,192) and this self-test never set it, so a
# dump case added here would build a pattern around an empty package name and match any dump at all. Set it to the package
# the rows use, once, before the lib is sourced.
PKG=${PKG:-app.keyport.ide}
. "$(dirname "$0")/lib/anr_stall_cell.inc.sh"
. "$(dirname "$0")/lib/dump.inc.sh"   # tab_open lives with the other dump readers
fails=0; cases=0
chk() { cases=$((cases+1)); if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (want '$3', got '$2')"; fails=$((fails+1)); fi; }

fired=$(anr_stall_pre 3 150 17 2 88)
quiet=$(anr_stall_pre 0 150 17 2 88)
if [ "${SABOTAGE:-0}" = 1 ]; then fired=$(anr_stall_pre 0 150 17 2 88); fi

chk "a leg that fired says nothing about a precondition" "$fired" ""
chk "a leg that never fired names the bar it missed" "$(echo "$quiet" | grep -c 'passed 150 frames')" "1"
chk "and names the window and what it did see" "$(echo "$quiet" | grep -c '17s window (2 stall(s) seen, largest 88 frames)')" "1"
chk "and says the trigger had nothing to fire on" "$(echo "$quiet" | grep -c 'nothing to fire on')" "1"
chk "a missing reading is printed as a missing reading, not a zero" "$(anr_stall_pre 0 150 '' '' '')" \
    "the armed leg never met its precondition - no stall of this app passed 150 frames in its ?s window (? stall(s) seen, largest none frames), so the trigger had nothing to fire on; "

# ---- THE CAPTURE IS THE CELL'S --------------------------------------------------------------------------------------
# Three readings of one question: which file does this code read? The run's stream and the cell's own stream have to be
# distinguishable here, or the device scripts can disagree about it and nothing on the host notices.
T=/tmp/anr_cell_selftest.$$
mkdir -p "$T/bin"
printf 'a\nb\nc\n' > "$T/logcat-full.txt"          # the run's stream, three lines
printf 'a\nb\nc\nd\ne\n' > "$T/cell.txt"           # the cell's own stream, five
row_path=$(OUT="$T" anr_log_path)
cell_path=$(ANR_LOG="$T/cell.txt" OUT="$T" anr_log_path)
cell_lines=$(ANR_LOG="$T/cell.txt" OUT="$T" anr_log_lines)
if [ "${SABOTAGE:-0}" = 1 ]; then cell_path=$row_path; cell_lines=3; fi
chk "a row that shares the run's stream reads the run's file" "$row_path" "$T/logcat-full.txt"
chk "a cell that starts its own stream reads its own file" "$cell_path" "$T/cell.txt"
chk "the line count comes from the cell's file, not from the run's" "$cell_lines" "5"
# AND THE STREAM IT STARTS IS THE ONE IT READS: a stand-in adb writes three lines into the file the cell names, and the
# cell's own line count must be those three. Without this case a cell could start a capture into one path and mark
# windows in another, which is the same defect one level down.
cat > "$T/bin/adb" <<'SH'
#!/bin/sh
i=0; while [ $i -lt 3 ]; do i=$((i+1)); echo "captured $i"; done
SH
chmod +x "$T/bin/adb"
cap=$( ( PATH="$T/bin:$PATH"; anr_log_start "$T/cap.txt"; sleep 0.8; n=$(anr_log_lines); anr_log_stop; printf '%s' "$n" ) )
chk "a cell that starts a capture reads what it captured" "$cap" "3"
rm -rf "$T"

# ---- THE OPEN IS THE DOCUMENT, NOT ITS NAME -------------------------------------------------------------------------
# THE WORLD THE INSTRUMENT FAILED IN, and the only case that would have caught it. Run 49196018108's dump carried the
# fixture's name inside the app's own failure dialog - MainActivity.kt:4946-4950 renders "Cannot open file" with the URI
# in the message - and the old test, `grep -qF "$FIX"`, matched it: the row said the document opened when the screen said
# it had not. The first case below is that dump, and it must not satisfy the open; the second states, as a fact about the
# old test rather than an opinion, that the old test called it one.
TO=/tmp/anr_cell_open_selftest.$$
mkdir -p "$TO"
FIXNAME=big12-anrcell.txt
# PAYLOAD kind=synthetic assumption="the app reports a failed open as a dialog titled 'Cannot open file' whose message carries the URI, as run 49196018108's opened12.xml records it (MainActivity.kt:4946-4950)"
cat > "$TO/fail.xml" <<XML
<?xml version='1.0' encoding='UTF-8'?>
<hierarchy><node text="Cannot open file" class="android.widget.TextView" /><node text="Open failed: /sdcard/Download/$FIXNAME: open failed: EACCES (Permission denied)" class="android.widget.TextView" /><node text="/sdcard/Download/$FIXNAME" class="android.widget.TextView" /></hierarchy>
XML
# PAYLOAD kind=synthetic assumption="an opened document under the cap publishes its first line in a CodeEditor node (bigfile_rows.sh:351); this cell's own fixture is over the cap and will never carry it, so this case proves the signal, not the cell's fixture"
cat > "$TO/open-text.xml" <<XML
<?xml version='1.0' encoding='UTF-8'?>
<hierarchy><node text="$FIXNAME" class="android.widget.TextView" /><node text="line of text 0 abcdefghijklmnop" class="android.view.View" /></hierarchy>
XML
# PAYLOAD kind=synthetic assumption="a tab's title reaches the dump as a text node, which is what r15a_rows.sh:89 waits for after a VIEW"
cat > "$TO/open-name.xml" <<XML
<?xml version='1.0' encoding='UTF-8'?>
<hierarchy><node text="$FIXNAME" content-desc="Close tab $FIXNAME" class="android.widget.TextView" /></hierarchy>
XML
# PAYLOAD kind=synthetic assumption="an idle KeyPort screen shows untitled.txt and no editor text, as the 492 recorded dumps on this tree show"
cat > "$TO/nothing.xml" <<XML
<?xml version='1.0' encoding='UTF-8'?>
<hierarchy><node text="untitled.txt" class="android.widget.TextView" /></hierarchy>
XML
# SABOTAGE turns the failing dump into an opened one, which is exactly the confusion the cases exist to stop.
if [ "${SABOTAGE:-0}" = 1 ]; then cp "$TO/open-text.xml" "$TO/fail.xml"; fi
chk "a dump naming the file only inside the failure dialog is not an open" "$(anr_stall_open_signal "$TO/fail.xml" "$FIXNAME")" ""
chk "and the old name-only test would have called that same dump an open" "$(grep -qF "$FIXNAME" "$TO/fail.xml" && echo open || echo closed)" "open"
chk "the document's own first line is an open" "$(anr_stall_open_signal "$TO/open-text.xml" "$FIXNAME")" "text"
chk "a tab naming it with no dialog is the weaker open" "$(anr_stall_open_signal "$TO/open-name.xml" "$FIXNAME")" "name"
chk "a screen with neither is not an open" "$(anr_stall_open_signal "$TO/nothing.xml" "$FIXNAME")" ""
chk "the why clause names the dialog when the dialog is what is there" "$(anr_stall_open_why "$TO/fail.xml" "$FIXNAME" | grep -c 'failure dialog')" "1"
chk "and the why clause names the missing signals when there is no dialog" "$(anr_stall_open_why "$TO/nothing.xml" "$FIXNAME" 14688890 | grep -c 'none of the three open signals')" "1"
# A CAPPED TAB'S STATUS LINE IS THE STRONGEST SIGNAL, AND IT IS THE ONLY ONE THIS CELL'S OWN FIXTURE CAN PRODUCE: the
# fixture is 14 MB, so it opens as a capped preview, and a capped preview has no editor node in the dump at all
# (bigfile_rows.sh:351-352). The size the app reports is compared with the fixture's size, so a fixture change is a
# mismatch rather than a signal that quietly stopped firing.
# PAYLOAD kind=synthetic assumption="a capped tab publishes 'read-only, first 1 of 14 MB' on its status line, as 34 recorded dumps in this tree carry it (LargeOpen.kt:42)"
cat > "$TO/capped.xml" <<XML
<?xml version='1.0' encoding='UTF-8'?>
<hierarchy><node text="Plain text, no grammar for .txt  Ln 1, Col 1  read-only, first 1 of 14 MB  UTF-8  LF" class="android.widget.TextView" /></hierarchy>
XML
# PAYLOAD kind=synthetic assumption="a screen can name the fixture without it being open - a recent-files list - so a name in a text node is not a tab"
cat > "$TO/recent.xml" <<XML
<?xml version='1.0' encoding='UTF-8'?>
<hierarchy><node text="$FIXNAME" class="android.widget.TextView" /></hierarchy>
XML
FSIZE_CAP=14688890
chk "a capped tab's status line naming the fixture's size is an open" "$(anr_stall_open_signal "$TO/capped.xml" "$FIXNAME" "$FSIZE_CAP")" "status"
chk "and the same dump against a fixture of a different size is not an open" "$(anr_stall_open_signal "$TO/capped.xml" "$FIXNAME" 15728640)" ""
chk "the mismatch is reported as what was read beside what was expected" "$(anr_stall_capped_note "$TO/capped.xml" 15728640)" "read 'read-only, first 1 of 14 MB', expected 'of 15 MB'"
chk "a name in a text node is not a tab" "$(anr_stall_open_signal "$TO/recent.xml" "$FIXNAME" "")" ""
chk "and the app's own tab chrome is what makes it one" "$(anr_stall_open_signal "$TO/open-name.xml" "$FIXNAME" "")" "name"
# THE WRAPPER HAS TO BE ABLE TO SEE THE STRONGEST SIGNAL, or it answers on the two weakest and looks like it checked all
# three - the false positive this file exists to remove, waiting for a caller.
chk "the ok wrapper accepts a capped tab when it is given the size" "$(anr_stall_open_ok "$TO/capped.xml" "$FIXNAME" "$FSIZE_CAP" && echo yes || echo no)" "yes"
chk "and the why clause names all three signals it tried" "$(anr_stall_open_why "$TO/nothing.xml" "$FIXNAME" "$FSIZE_CAP" | grep -c 'capped status line')" "1"
rm -rf "$TO"

# ---- THE CELL'S OWN FRAME TOOLS, BEFORE IT STARTS ANYTHING ----------------------------------------------------------
# THE WORLD THE CELL FAILED IN, 2026-12-23: a two-value copy at /tmp/anrleg carried anr_stall_cell.sh, its lib symlink and
# nothing else, so `$(dirname "$0")/anr_stallwatch.py` did not exist. python died into watch.err, the background job was
# gone, and all four legs ran to a verdict with no watcher - which the row read as a quiet stream. The first case is that
# copy; the last one states, as a fact about the launch rather than an opinion, that a missing file is silent.
TT=/tmp/anr_cell_tools_selftest.$$
mkdir -p "$TT/full" "$TT/watcher-only" "$TT/none"
for d in full watcher-only; do : > "$TT/$d/anr_stallwatch.py"; done
: > "$TT/full/anr_window.py"
# MODE 644 ON PURPOSE: python3 reads the file it is handed, so a tree where these two are not executable is a tree that
# works, and a -x predicate would refuse it. This case is what keeps that from being re-litigated as a tightening.
chmod 644 "$TT/full/anr_stallwatch.py" "$TT/full/anr_window.py"
full=$(anr_stall_tools "$TT/full" 2>&1 && echo ok)
bad=$(anr_stall_tools "$TT/watcher-only" 2>&1)
if [ "${SABOTAGE:-0}" = 1 ]; then bad=$(anr_stall_tools "$TT/full" 2>&1); fi
chk "a directory with both frame tools is accepted, at mode 644" "$full" "ok"
chk "a copy without the window reader is refused" "$(anr_stall_tools "$TT/watcher-only" >/dev/null 2>&1 && echo ok || echo refused)" "refused"
chk "and the refusal names the file that is missing" "$(echo "$bad" | grep -c "$TT/watcher-only/anr_window.py")" "1"
chk "and the directory it resolved them from" "$(echo "$bad" | grep -c "resolved them from $TT/watcher-only")" "1"
chk "a copy with neither is refused and names both" "$(anr_stall_tools "$TT/none" 2>&1 | grep -c 'anr_stallwatch.py, .*anr_window.py')" "1"
chk "the refusal says why it is a refusal and not a warning" "$(echo "$bad" | grep -c 'refusal and not a warning')" "1"
chk "and what a launch that fails leaves behind" "$(echo "$bad" | grep -c 'reads like a measurement of the app')" "1"
chk "the ANR_STALLWATCH override is the path that is checked" "$(ANR_STALLWATCH=/nonexistent/anr_stallwatch.py anr_stall_tools "$TT/full" 2>&1 | grep -c '/nonexistent/anr_stallwatch.py')" "1"
chk "and in this tree, with no argument, the two real tools are found" "$(anr_stall_tools && echo ok)" "ok"
rm -rf "$TT"

# ---- THE HOLD ITSELF: A LEG THAT NEVER APPLIED IT DID NOT MEASURE SILENCE -------------------------------------------
# 2026-12-23: four legs ran with no watcher, every one reached a verdict, and the two facts that said so - the freeze's own
# exit status and the frame source's selfcheck - were printed and never read. These cases are those two facts.
landed=$(anr_stall_hold_pre 0 3228 ok)
nostop=$(anr_stall_hold_pre 1 3228 ok)
nowin=$(anr_stall_hold_pre 0 3228 "held 3000ms, gap 3023ms, watcher read 181 frame(s)")
if [ "${SABOTAGE:-0}" = 1 ]; then nostop=$(anr_stall_hold_pre 0 3228 ok); fi
chk "a hold that landed and a window that accounts for it says nothing" "$landed" ""
chk "a freeze whose kill -STOP failed is refused" "$(echo "$nostop" | grep -c 'the hold did not land')" "1"
chk "and it names the pid and the exit status" "$(echo "$nostop" | grep -c 'pid 3228 exited 1')" "1"
chk "and says the silence belongs to the leg, not to the app" "$(echo "$nostop" | grep -c 'belongs to the leg, not to the app')" "1"
chk "a landed hold the frame source will not account for is refused too" "$(echo "$nowin" | grep -c 'cannot account for it: held 3000ms, gap 3023ms')" "1"
chk "and a selfcheck that is empty says there was no window at all" "$(anr_stall_hold_pre 0 3228 '' | grep -c 'no window at all')" "1"

# ---- THE STREAM'S BUDGET, IN SLEEPS: THE UNIT THAT DECIDES IT -------------------------------------------------------
# The two numbers of 2026-12-23 that produced two false alarms: events over elapsed (looked like a dropped throttle) and a
# -v file against a -v -v one (looked like a lost stream). These cases hold the unit and the sentence that prints it.
agree=$(anr_stall_rate 1000 225 300 69050 5000)
short=$(anr_stall_rate 1000 80 300 69050 5000)
quiet=$(anr_stall_rate 1000 0 300 69050 5000)
noel=$(anr_stall_rate 1000 225 300 '' 5000)
if [ "${SABOTAGE:-0}" = 1 ]; then agree=$(anr_stall_rate 1000 80 300 69050 5000); fi
chk "sleeps times throttle against elapsed agrees when it accounts for the run" "$(echo "$agree" | grep -c 'agrees with that')" "1"
chk "and the agreeing sentence prints all three quantities" "$(echo "$agree" | grep -c '225 sleeps x 300ms = 67500ms against 69050ms elapsed')" "1"
chk "a budget that does not account for the run is refused, not rounded" "$(echo "$short" | grep -c 'does NOT account for that')" "1"
chk "and the refusal names the gap and the margin, not only that they differ" "$(echo "$short" | grep -c 'a gap of 45050ms with a 5000ms margin')" "1"
chk "a -v capture names no sleeping line and says so instead of implying a rate" "$(echo "$quiet" | grep -c 'cannot witness the sleep budget')" "1"
chk "a capture with no elapsed time says the cost cannot be stated" "$(echo "$noel" | grep -c 'cannot say what the stream cost')" "1"

if [ "$fails" -eq 0 ]; then echo "anr_stall_cell: $cases cases, $cases PASS"; else echo "anr_stall_cell: $cases cases, $((cases-fails)) PASS, $fails FAIL"; fi
exit $((fails > 0))

#!/usr/bin/env bash
# KeyPort QA driver v4.7b (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
# THE COLD START IS THE LIBRARY'S NOW (kp-193). This file's copy was the canonical shape - one-second clear pause,
# storage_grant absent because this file does not source lib/storage.inc.sh so the library's `command -v` guard skips it,
# thirty dumps with the ANR dialog dismissed through tapt 'Wait|Close app|OK', a one-second settle - so the library is the
# same steps plus the 'Welcome' panel accepted as ready and a clock bound instead of thirty dumps. The ANR pattern is
# unchanged, so no row's verdict should differ; the wait is clock-bounded, so runtimes either side of this commit are not
# comparable, and a row that changes is a finding.
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
# The harness rows: a leg that cannot reach the device measures the host, not the build, and a starved host that
# reports its missing rows as a shortfall reads like a product failure. ENV-KVM and ENV-ADB are the same check in
# every leg. ENV-APP needs that script's own status line, so it is wired in restore_enc_rows.sh only for now;
# ENV-SSHD belongs to the legs that drive a host sshd (run_f01_f22.sh, restore_enc_rows.sh).
. "$(cd "$(dirname "$0")" && pwd)/lib/env_precondition.inc.sh"
env_precondition kvm adb || { kill $LCPID 2>/dev/null; exit 2; }
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# ONE dump helper for the whole tree, sourced and not redefined. The local one that stood here threw away uiautomator's
# output and exit status and then read /sdcard/u.xml, which keeps the PREVIOUS screen when a dump fails - so a failed
# dump silently certified an image of the past (QA measured it: run 47727565939, r16r.xml byte-identical to r16pre.xml
# after a restart). The helper deletes the device file first, requires the file to be non-empty, a hierarchy, and no
# older than the request, retries DUMP_ATTEMPTS times, and on failure prints nothing, leaves $OUT/NAME.xml empty, and
# names why in dump_reason. A caller that ignores its exit status gets an empty file, never a stale one.
. "$(dirname "${BASH_SOURCE[0]}")/lib/dump.inc.sh"
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null || { sleep 2; adb shell pidof $PKG >/dev/null; }; }   # one failed pidof is not a death certificate: adb can drop a call under load, and resn turns a false death into FAIL
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  # A row that could not read its screen has no reading of the feature: dump.inc.sh records the last dump's outcome, and
  # counting zero nodes off an empty file is not the product's answer (run 48167159951: the dumper died walking a 2 MB
  # text node and rows reported "app not running" over a live app).
  local dn why; dn=$(dump_last_name); why=$(dump_last_reason)
  if ! dump_last_ok; then
    resn "$1" "$2" "the dump this row judges with ($dn) failed: $why; the screen was never read, so this row has no reading of the feature"
    dump_last_consume; return
  fi
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. Same rule as res() above: a MANUAL row citing a file this run never
  # wrote is a promise about an artifact nothing opened, so it abstains instead and keeps its own measurement in the cell.
  if ! row_evidence_missing "$4"; then
    local measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
resn() { # id feature evidence : PRECONDITION. The row ran and could not reach the feature; never a PASS, never a FAIL on the feature.
  # The app's state goes into the evidence: a NO-SIGNAL that ends with the app gone is a different finding from one that
  # ends with it running, and without the reading nobody can tell which one they are looking at.
  local r=MANUAL a=yes; if adb get-state >/dev/null 2>&1; then if ! alive; then a=no; if dump_last_ok; then r=FAIL; else a="unknown (pidof failed while the dump was failing)"; fi; fi; crashed "${ROWLOG:-}" && r=FAIL; fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "${3:+$3; }picker $(picker_cell)"
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why (app alive at row end: $a) |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  # rc 2 means the dump could not be certified, and that is a PRECONDITION rather than a tap that missed: reporting
  # "the command did not take" when the screen was never read sends the next reader to the palette for nothing.
  dump_to "$1" || return 2
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import html,re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    # The dump is XML, so a label the screen shows as "Edit: Line Endings -> CRLF" arrives as "-&gt;". Match against
    # the UNESCAPED text: a pattern written the way the screen shows it is the only kind a reader can check by looking,
    # and a pattern written against the escaping fails silently - the tap does not happen and the row reports NO-SIGNAL.
    tt = html.unescape(t.group(1)) if t else None
    dd = html.unescape(d.group(1)) if d else None
    if b and ((tt and pat.search(tt)) or (dd and pat.search(dd))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# The package list comes from the shared dump helper, not from a bare uiautomator call: this one used its own device path
# (/sdcard/fg.xml), so it never read another row's screen, but it threw the exit status away like every other bare call and
# a failed dump would report the packages of a screen that was already gone. fg_wait treats an empty list as "not seen
# yet", so a failed dump still just retries; it no longer pretends to have measured anything.
tapt() { local xy; xy=$(tap_text "$1" "$2") || return $?; adb shell input tap $xy; sleep 1.5; return 0; }
# A cleared start shows the welcome overlay ABOVE a live editor, so the status line behind it can read true while a
# modal covers the screen the user is looking at - the assertion is right and the observation is of a screen nobody can
# use. Every row that asserts on a dump takes this precondition first. It duplicates the shared helper's modal guard
# until that helper is in this branch; when it lands, delete this function and its calls.
# Returns 0 when no overlay is in the dump, 1 when one is - and 1 is a PRECONDITION, not a property result: an overlay
# that will not close and a broken property are different findings, and a row that reports the second when the first is
# true sends the next reader to the wrong file. Callers gate their assertion on the return code and paste
# OVERLAY_UP into the evidence column, so a failure names the overlay instead of the feature.
OVERLAY_UP="PRECONDITION NOT ESTABLISHED: the welcome overlay did not close after 3 taps, nothing below was measured"
dismiss_welcome() { # $1 = dump name; prints nothing on stdout (the exit code is the answer)
  local n=0
  texts "$1" >/dev/null
  while grep -q "Don.t show this again" "$OUT/$1.xml"; do
    [ $n -ge 3 ] && { echo "  $OVERLAY_UP (dump $1)" >&2; return 1; }
    tapt "${1}_w$n" "Don.t show this again" || { echo "  overlay tap failed (dump $1)" >&2; return 1; }
    sleep 2; n=$((n+1)); texts "$1" >/dev/null
  done
  return 0
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return $?; adb shell input tap $xy; sleep 1.5; return 0; }
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/safpick.inc.sh"   # the picker scroll: the list's own bounds and movement, not a coordinate and a count
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
SAF_WHY=
saf_open() { # name  (file must already be in /sdcard/Download); v4.6: kills a stale picker, scrolls the picker to find the file
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  adb shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
# THE SCROLL IS THE LIST'S OWN BOUNDS AND THE LIST'S OWN MOVEMENT, NOT A COORDINATE AND A COUNT.
# `input swipe 400 1300 400 500` up to five times is a point in a 1080x2400 screen and an assumed depth: on a shorter
# screen the list was still showing rows when the loop gave up, and on any other width the swipe started outside the
# list. lib/safpick.inc.sh swipes a distance across the list's own bounds, stops when the row appears or when two
# successive dumps carry the same labels (a list that ended), and keeps the two failures apart: a list that ENDED is a
# NO-SIGNAL naming the rows it last showed, a list still moving when the bound ran out says it was still moving.
# The fallback below is KEPT, and it is why this was not converted blind: the picker can open on Recents or on another
# root, and scrolling that listing to its end never shows a Download file. The taps go back to Downloads and the same
# bounded scroll runs again from the top of that listing.
  SAF_WHY=
  if ! picker_scroll_to "$1"; then
    SAF_WHY="$PICKER_WHY"
    tapt "saf_$1_b" 'Show roots|Open drawer|Navigate up'; tapt "saf_$1_c" '^Download$'; sleep 2
    if picker_scroll_to "$1"; then SAF_WHY=; else SAF_WHY="$SAF_WHY; after switching to Downloads: $PICKER_WHY"; fi
  fi
  [ -n "$SAF_WHY" ] && echo "  SAF-PICKER NO-SIGNAL: $SAF_WHY" >&2
  sleep ${2:-4}
}
CE() { adb shell input keycombination $CTRL 123; sleep 1; }   # Ctrl+End
# The F19 pair is NOT repeated here: it is sourced from f19_pair.inc.sh, the same file run_f01_f22.sh sources,
# so a control build runs the shipped row and not a copy of it.
. "$(dirname "$0")/f19_pair.inc.sh"
f19_pair

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
# The dump helper's own count goes in the results, next to the rows it served: a run that needed retries, or one where a
# dump never succeeded, says so here rather than in a log nobody reads.
printf '\nDump helper: %s\n' "$(dump_stats)" >> "$OUT/results.md"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# NO EXIT GATE ON A FAIL ROW, and that is deliberate. This script used to exit 1 whenever any row was FAIL, which made
every red:N mutation leg impossible to pass: the mutation leg's whole point is that one row reds, so the script failed
the job at the run step before control_assert.py could rule on the rows, and the leg was decided by a second judge
that did not know what the matrix entry expected. Run 47738809788's eol-force-lf and eol-force-crlf legs failed at
exactly that step with rows that were right. One judge: the script writes the rows, control_assert.py decides them
against the entry. The FAIL rows are still printed here so the job log carries them.
grep "| FAIL |" "$OUT/results.md" || true
exit 0

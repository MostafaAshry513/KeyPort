#!/usr/bin/env bash
# One row, one claim: fold.py can be opened through the app's own Ctrl+P palette, and the status bar then reads
# "Python Ln n, Col m". Usage: fold_open_probe.sh app-debug.apk outdir
#
# WHY THIS EXISTS. The fold gate has measured nothing on main: run 47929790962's four shards all failed the SAF
# picker chain (Ctrl+O, Documents, kpproj, USE THIS FOLDER, ALLOW, fold.py) and every shard's 200-fixture.png was
# the Welcome tab, so eighteen FOLD rows honestly said NO-SIGNAL. The all-files grant read 1 in every shard, which
# means the harness does not need a document picker to reach the file at all: the Welcome tab advertises
# `Ctrl+P  Open file by name`, the palette keeps the app in front, and it is the path a user would take.
#
# It is deliberately ONE attempt and ONE row. Three attempts of a deterministic failure per shard was three
# minutes of every shard spent proving the same thing, and the probe's job is to answer one question so the
# 4-shard run is not spent again on an unproven open. The frame is written either way: 300-open-probe.png.
#
# A row here is PASS only when the status bar itself says the fixture is open. NO-SIGNAL when the palette never
# took the query (the app is not in a state where Ctrl+P reaches it); FAIL when the palette opened and the file
# did not, because that is a product answer and not a harness one.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
ST()    { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature evidence : NO-SIGNAL. The row's subject was not in this run, so it measured nothing.
  local r=NO-SIGNAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule and this local writer
  # never called it, so a cell naming a dump the run did not produce was written as a row all the same. The names
  # it could not stand on are added to the cell, and the row says why.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES. This script's evidence cell is read by the same person for the same
  # reason, and a cell naming an artifact the run never wrote is a promise about a file nothing opened. Where this
  # instrument's cells cite nothing the guard is inert; where they do, it is the whole of the rule.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}

# THE APK IS INSTALLED HERE. The probe's first run (47941512813) forgot this and reported FAIL: logcat shows
# "Invalid packageName: app.keyport.ide" and START with result code=-92, the launcher was in front when Ctrl+P was
# sent, and the all-files grant read 0 because there was no package to grant it to. Every row script installs its
# own APK (fold_rows.sh:108); a probe that assumes one is already there measures the emulator, not the app.
adb install -r -t "$APK" >/dev/null || { echo "| FOLD-OPEN-PROBE | APK install | NO-SIGNAL | adb install failed: nothing on the device to open fold.py with |" >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0; row_window_close; }

# the fixture, the same bytes fold_rows.sh uses: method one is lines 4-7, method two lines 9-11
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3  # zz_hidden\n        return item\n\ndef tail():\n    return item\n' > /tmp/fold.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/fold.py /sdcard/Documents/kpproj/fold.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/fold.py >/dev/null 2>&1
adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 0.3
adb shell am start -n $PKG/.MainActivity >/dev/null
sleep 4
# the grant `pm clear` revoked, read back before anything is typed
adb shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
AFG=$(storage_grant | grep -c 'allow')   # put the grant and read it back in one call
ST0=$(ST)

# THE OPEN, through the palette the Welcome tab advertises. palcmd in fold_rows.sh is the same shape: the chord,
# the query, then Enter. No picker, no Settings page, nothing that can leave the app in front.
ctrl p; sleep 1
texts pal0 >/dev/null 2>&1
PAL=0; grep -q 'text="&gt; ' "$OUT/pal0.xml" 2>/dev/null && PAL=1
if [ "$PAL" = 0 ]; then
  resn FOLD-OPEN-PROBE "Ctrl+P did not open the palette, so the fixture could not be reached this way (foreground before: $(grep -o 'package="[^"]*"' "$OUT/pal0.xml" 2>/dev/null | sort -u | tr '\n' ' '); status before: '${ST0}'; all-files grant reads ${AFG:-0}, expect 1)" "pal0.xml"
else
  txt "fold.py"; sleep 1; shot 300-open-probe-palette; key enter; sleep 3
  shot 300-open-probe
  ST1=$(ST)
  case "$ST1" in
    "Python Ln "*) res FOLD-OPEN-PROBE "fold.py opens through Ctrl+P and the status bar reads it: '${ST1}' (status before the open: '${ST0}'; all-files grant reads ${AFG:-0}, expect 1); frame 300-open-probe.png" 1 ;;
    *) res FOLD-OPEN-PROBE "the palette took the query and the file did not open: status reads '${ST1}', expect 'Python Ln n, Col m' (status before the open: '${ST0}'; all-files grant reads ${AFG:-0}, expect 1); frames 300-open-probe.png and 300-open-probe-palette.png" 0 ;;
  esac
fi

printf '\n' >> "$OUT/results.md"
# The script does not judge its own row: exit_gate_lint forbids a FAIL row used as the script's verdict, and it is
# right - the ledger is the verdict and this exit is only "the probe ran to the end". A FAIL here means the palette
# opened and the file did not, which is a product answer; a NO-SIGNAL means the palette never opened, which is not
# an answer about the product at all. Read the row, not the job's colour.
kill $LCPID 2>/dev/null
grep -E '^\| FOLD-OPEN-PROBE \|' "$OUT/results.md"
exit 0

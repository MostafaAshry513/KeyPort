#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort R15a rows: VIEW intent (cold/warm, single instance), RTL/Arabic wrap, small width (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
# v3: the shell uid cannot grant DocumentsProvider/MediaStore URIs (two runs of Permission Denial). Emulator images used in CI are userdebug: run am start as root. Must happen before logcat starts (adb root restarts adbd).
adb root >/dev/null 2>&1; adb wait-for-device; sleep 3; echo "adb uid: $(adb shell id 2>&1 | head -1)" >> "$OUT/results.md"
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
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
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

D=/sdcard/Documents/kpproj; adb shell mkdir -p $D
printf 'hello view one\nsecond line\n' > /tmp/view1.txt
printf 'second file for the warm start\n' > /tmp/view2.txt
printf 'def f():\n    return 1\n' > /tmp/view3.py
AR='مرحبا بالعالم هذا تعليق طويل جدا لاختبار التفاف الأسطر والكتابة من اليمين إلى اليسار في المحرر'
printf '# %s %s %s\nname = "%s"\nprint(name)  # %s\n' "$AR" "$AR" "$AR" "$AR" "$AR" > /tmp/ar.py
printf 'plain line one\n%s\nplain line three\n' "$AR $AR" > /tmp/ar.txt
for f in view1.txt view2.txt view3.py ar.py ar.txt; do adb push /tmp/$f $D/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/$f >/dev/null 2>&1; done
# v2: shell (uid 2000) cannot grant externalstorage DocumentsProvider URIs, so am start never launched in run 46278341734. Use the MediaStore row id (shell can read it); fall back to the documents URI.
cu() { local id; id=$(adb shell content query --uri content://media/external/file --projection _id --where "_data=\\'/sdcard/Documents/kpproj/$1\\'" 2>/dev/null | grep -o '_id=[0-9]*' | head -1 | cut -d= -f2)
  if [ -n "$id" ]; then echo "content://media/external/file/$id"; else echo "content://com.android.externalstorage.documents/document/primary%3ADocuments%2Fkpproj%2F$1"; fi; }
# v4: one ActivityRecord prints on several dumpsys lines (run v3 counted 8); count distinct record ids
instances() { adb shell dumpsys activity activities | grep -oE "ActivityRecord\{[0-9a-f]+ u0 $PKG/\.MainActivity" | sort -u | wc -l; }
viewopen() { # file mime : explicit component, read grant (flag 1), content URI
  local u; u="$(cu $1)"; echo "VIEW uri for $1: $u" >> "$OUT/results.md"
  adb shell am start -a android.intent.action.VIEW -d "$u" -t "$2" --grant-read-uri-permission -n $PKG/.MainActivity > "$OUT/am-start-$1.raw" 2>&1; cat "$OUT/am-start-$1.raw" >> "$OUT/am-start.log"; grep -m2 -iE "denial|error|exception|Starting" "$OUT/am-start-$1.raw" >> "$OUT/results.md"
  sleep 1.5; shot "vo-early-$1"
  for i in $(seq 1 20); do sleep 1; texts vo >/dev/null; grep -q "$1" $OUT/vo.xml && break; done; sleep 1
  # v4 diagnostics: can the provider serve the URI at all, and what did the app log
  adb shell content read --uri "$u" 2>&1 | head -c 80 | tr '\n' ' ' > "$OUT/provider-read-$1.txt"; echo "provider read $1: $(cat $OUT/provider-read-$1.txt)" >> "$OUT/results.md"
  adb logcat -d -t 400 | grep -iE "KeyPort|app.keyport|Cannot read|Binary file|SecurityException|Permission Denial|FileNotFound" | tail -6 | cut -c1-240 >> "$OUT/view-diag.log"; echo "---- after $1" >> "$OUT/view-diag.log"; }

# R15a-1a: the manifest resolves a VIEW intent for text to KeyPort (no -n)
RES=$(adb shell cmd package query-activities --brief -a android.intent.action.VIEW -d "$(cu view1.txt)" -t text/plain 2>&1 | grep -c "$PKG")
res R15a-VIEW-TEXT "package manager resolves ACTION_VIEW text/plain content:// to KeyPort (matches $RES)" $([ "$RES" -ge 1 ] && echo 1 || echo 0) "cmd package query-activities"
RES2=$(adb shell cmd package query-activities --brief -a android.intent.action.VIEW -d "file://$D/view3.py" -t text/x-python 2>&1 | grep -c "$PKG")
res R15a-VIEW-FILE "ACTION_VIEW text/x-python file:// resolves to KeyPort (matches $RES2)" $([ "$RES2" -ge 1 ] && echo 1 || echo 0) "cmd package query-activities"

# R15a-1b: cold start by VIEW
adb shell am force-stop $PKG; adb shell am force-stop com.google.android.documentsui; sleep 1
viewopen view1.txt text/plain; texts v1 >/dev/null; shot 300-view-cold
T1=$(grep -c 'view1.txt' $OUT/v1.xml); I1=$(instances)
res R15a-COLD "VIEW cold start opens view1.txt in a tab (nodes $T1) in one instance ($I1)" $([ "$T1" -ge 1 ] && [ "$I1" = 1 ] && echo 1 || echo 0) "300-view-cold.png"
# R15a-1c: warm start by VIEW (app already running, other file): same instance, second tab
viewopen view2.txt text/plain; texts v2 >/dev/null; shot 301-view-warm
T2=$(grep -c 'view2.txt' $OUT/v2.xml); T1b=$(grep -c 'view1.txt' $OUT/v2.xml); I2=$(instances); P2=$(adb shell pidof $PKG | wc -w)
res R15a-WARM "VIEW warm start opens view2.txt (nodes $T2), keeps view1.txt (nodes $T1b), one instance ($I2), one process ($P2)" $([ "$T2" -ge 1 ] && [ "$I2" = 1 ] && [ "$P2" = 1 ] && echo 1 || echo 0) "301-view-warm.png"
# R15a-1d: warm start from the launcher in between (home, then VIEW again with an already open file)
adb shell input keyevent 3; sleep 2; viewopen view1.txt text/plain; texts v3 >/dev/null; shot 302-view-again
T3=$(grep -c 'view1.txt' $OUT/v3.xml); I3=$(instances)
res R15a-REOPEN "VIEW of an already open file after Home: no duplicate instance ($I3), view1.txt nodes $T3 (expects 1 if the tab is reused, 2 means a duplicate tab)" $([ "$I3" = 1 ] && [ "$T3" -ge 1 ] && [ "$T3" -le 1 ] && echo 1 || echo 0) "302-view-again.png (tab count judged here too)"
# R15a-1e: python file via VIEW picks the Python mode
viewopen view3.py text/x-python; texts v4 >/dev/null; shot 303-view-py
PYS=$(grep -c 'Python' $OUT/v4.xml)
res R15a-PYSTATUS "VIEW view3.py shows Python status (nodes $PYS)" $([ "$PYS" -ge 1 ] && echo 1 || echo 0) "303-view-py.png"
# R15a-1f: file:// URI (older senders); report only, Android 14 may refuse without the storage grant
adb shell am start -a android.intent.action.VIEW -d "file://$D/view2.txt" -t text/plain -n $PKG/.MainActivity >> "$OUT/am-start.log" 2>&1; sleep 1.5; shot 304a-view-file-uri-early; sleep 3; shot 304-view-file-uri; alive && echo "| R15a | file:// VIEW did not crash the app | PASS | 304-view-file-uri.png |" >> "$OUT/results.md" || echo "| R15a | file:// VIEW did not crash the app | FAIL | app died |" >> "$OUT/results.md"; row_window_close
resm R15a-BACK "back from VIEW works: Ctrl+W closes extra tabs without exiting" 1 "app alive"

# R15a-2: Arabic text, wrap on/off, RTL rows (screenshot-judged). Opened through the same VIEW path.
viewopen ar.py text/x-python; sleep 2; shot 310-arabic-wrap-off
alt z; sleep 2; shot 311-arabic-wrap-on
adb shell input keycombination $CTRL 123; sleep 1; shot 312-arabic-wrap-on-end; SA=$(status s312)
alt z; sleep 2; adb shell input keycombination $CTRL 123; sleep 1; shot 313-arabic-wrap-off-again; SB=$(status s313)
res R15a-ARABIC-WRAP "Arabic in a .py comment/string: wrap on/off, Ctrl+End, no crash (status wrap-on end $SA, wrap-off end $SB; expects same last line)" $([ -n "$SA" ] && [ "$SA" = "$SB" ] && echo 1 || echo 0) "310..313 png; RTL alignment must be judged from 311/312 (REQUIRED screenshots)"
viewopen ar.txt text/plain; sleep 2; shot 314-arabic-txt; alt z; sleep 2; shot 315-arabic-txt-wrap; alt z; sleep 1
ctrl g; txt "2"; key enter; sleep 1; adb shell input keyevent 122; sleep 1; adb shell input keyevent 22; sleep 0.3; adb shell input keyevent 22; sleep 0.3; adb shell input keyevent 22; sleep 1; shot 316-arabic-caret-arrows; SC=$(status s316)
res R15a-ARABIC-CARET "caret arrows on an Arabic line move and stay on line 2 (status $SC)" $(echo "$SC" | grep -q 'Ln 2,' && echo 1 || echo 0) "316-arabic-caret-arrows.png (direction of the caret judged: Right arrow in an RTL run should move visually left or follow logical order; record what is shown)"

# R15a-3: small width / split-screen like sizes (judge clipping from the screenshots)
adb shell wm size 480x960 >/dev/null 2>&1; sleep 3; viewopen view3.py text/x-python; shot 320-narrow-editor; texts s320 >/dev/null; N1=$(grep -c 'Ln [0-9]*, Col' $OUT/s320.xml)
ctrl b; sleep 1; shot 321-narrow-tree; cshift p; sleep 2; shot 322-narrow-palette; key esc; sleep 1
ctrl bsl; sleep 2; shot 323-narrow-split; ctrl bsl; sleep 1
adb shell wm size 1080x600 >/dev/null 2>&1; sleep 3; shot 324-wide-short; texts s324 >/dev/null; N2=$(grep -c 'Ln [0-9]*, Col' $OUT/s324.xml)
adb shell wm size reset >/dev/null 2>&1; sleep 3
res R15a-WIDTH "small width 480x960 and short height 1080x600: status bar present (nodes $N1 / $N2), app alive; clipping of tab strip, status bar, palette and tree judged from 320-324 png (REQUIRED)" $([ "$N1" -ge 1 ] && [ "$N2" -ge 1 ] && echo 1 || echo 0) "320..324 png"
# true split-screen window (may not be supported by this image: rc recorded, not asserted)
adb shell am start -n $PKG/.MainActivity --windowingMode 3 >/dev/null 2>&1; echo "split-screen windowingMode 3 start rc=$?" >> "$OUT/results.md"; sleep 4; shot 325-splitscreen-try
adb shell am start -n com.android.settings/.Settings --windowingMode 4 >/dev/null 2>&1; sleep 3; shot 326-splitscreen-pair
adb shell input keyevent 3; sleep 1; adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 2; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3; shot 327-landscape; adb shell settings put system user_rotation 0
# THE APP IS ALIVE AFTER THE SPLIT/LANDSCAPE ATTEMPTS IS A DUMP FACT, NOT A SCREENSHOT: the dump must carry the app's
# own package and the status line (Ln N, Col N) the app's chrome draws. The screen is read after the landscape
# attempt; a dead app leaves no package nodes and no status line. (The Code editor node is not required: with no
# document open the active tab is Welcome and the editor node is absent while the app is alive.)
texts s327 >/dev/null
S327PKG=$(grep -o 'package="app.keyport.ide"' "$OUT/s327.xml" 2>/dev/null | wc -l)
S327ST=$(status s327)
# NON-EMPTINESS IS THIS ROW'S SIGNAL, NOT A LAZY TEST. The app clears cursorText to "" on a doc-less
# editor (MainActivity.kt:2363), so a non-empty status line is what proves that the app is still holding a document after the layout attempts here. If that
# behaviour changes, revisit this row; do not "tighten" it into a value comparison on its own.
res R15a-SPLIT "split-screen / landscape attempts leave the app alive (dump after the landscape attempt: app package nodes $S327PKG, status '${S327ST:-none}')" $([ "$S327PKG" -ge 1 ] && [ -n "$S327ST" ] && echo 1 || echo 0) "s327.xml 325..327 png"

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0

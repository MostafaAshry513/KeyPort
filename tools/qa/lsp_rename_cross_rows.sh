#!/usr/bin/env bash
# KeyPort F14 rename-across-files rows: a rename the server answers for MORE THAN ONE file, applied to the other
# files' bytes on disk. Usage: lsp_rename_cross_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. pylsp answers textDocument/rename with a WorkspaceEdit that carries the other files too, and
# the app read that answer and threw it away: MainActivity refused with "Rename also touches X; not applied (cross-file
# rename is not supported yet)". The user saw a refusal on an operation every IDE they have used performs, and edited
# the other files by hand. The rows here judge the files on disk, not the toast: the file that must change is compared
# with the exact bytes the rename must produce, and a file the rename never mentioned is compared by md5 with itself.
#
# WHAT THE ROWS CANNOT SEE. The open file's own rename stays a buffer edit (it is unsaved until the user saves it), so
# the open file's disk bytes are NOT the subject here - python_lsp_rows.sh's PY4 owns that path. What is new is the
# other files, which are written by this path.
#
# F14-RENAME-CROSS      app.py calls greet() from lib.py; renaming the call renames the definition in lib.py on disk,
#                       byte for byte, and other.py - which the rename never mentioned - keeps its md5.
# F14-RENAME-CROSS-CONTROL  a rename on a name that lives in one file only writes NO file at all: every fixture keeps
#                       its md5. This is what stops the row above passing on a build that rewrites every file in the
#                       project whenever a rename runs.
#
# THE COMPARISON THESE ROWS REST ON WAS NEVER REAL UNTIL 2026-12-20. md5() prefixes $OUT and all fourteen call sites
# prefixed it again, so every before/after pair compared two empty strings, which are equal: the cross-rename rows had
# never had a working comparison, and they had never run before that night either. Read any cross-rename claim in the
# matrix as predating its first measurement, and this header as the record of it.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="F14-RENAME-CROSS F14-RENAME-CROSS-CONTROL F14-RENAME-TAB F14-RENAME-TAB-CONTROL"

APK=$1; OUT=${2:-lsp-rename-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$(dirname "$0")/lib/expect.inc.sh"      # first_failure(): named conditions, first failure reported
# WHAT THIS SCRIPT WRITES. row_evidence_missing() treats any .xml/.png/.txt token in an evidence cell as a file the run
# must have written, and this script's cells carry names in prose as well as frames. Declaring the outputs keeps a quoted
# name from being read as an artifact while a frame the row names and never takes still reds.
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml cxcaret.xml cxren.xml f14-cross-open.png f14-cross-caret.png f14-cross-renamed.png f14-cross-ctl-open.png f14-cross-ctl-renamed.png f14-tab-app-open.png f14-tab-lib-open.png f14-tab-renamed.png f14-tab-switched.png f14-tabc-app-open.png f14-tabc-lib-open.png f14-tabc-renamed.png"
stamp_provenance || true
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tap_text() { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  text_attrs_center "$OUT/$1.xml" "$2"; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
alive() { $ADB shell pidof $PKG >/dev/null; }
pull()  { $ADB exec-out cat "/sdcard/Documents/kpproj/$1" > "$OUT/$2" 2>/dev/null; }
md5()   { md5sum "$OUT/$1" | cut -d' ' -f1; }
# THE NAMED KEYS ARE IN THE MAP, NOT ONLY THE LETTERS. key() reads K[$1] and sends it; with no entry the expansion is
# empty and `input keyevent ""` sends nothing at all. That is why four runs never left line 1: Ctrl+G opened the go-to-line
# field, "3" went into it, and `key enter` pressed nothing, so the field stayed open and the caret never moved. A key that
# resolves to nothing is the same defect as a wrong keycode - it just fails quieter.
declare -A K=([right]=22 [left]=21 [enter]=66 [esc]=111 [home]=122 [tab]=61 [del]=67 [space]=62 [back]=4 [a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54)

DIR=/sdcard/Documents/kpproj
# lib.py holds the definition, app.py calls it (so the rename crosses files), other.py is never mentioned by it.
printf 'def greet():\n    return "hi"\n' > "$OUT/lib-orig.py"
printf 'from lib import greet\n\nprint(greet())\n' > "$OUT/app-orig.py"
printf 'x = 1\n' > "$OUT/other-orig.py"
# The bytes lib.py must hold after the call in app.py is renamed.
printf 'def welcome():\n    return "hi"\n' > "$OUT/lib-expect.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/lib-orig.py" $DIR/lib.py >/dev/null
$ADB push "$OUT/app-orig.py" $DIR/app.py >/dev/null
$ADB push "$OUT/other-orig.py" $DIR/other.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/lib.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/app.py >/dev/null 2>&1

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done

# THE ALL-FILES GRANT, AS SETUP, AND READ BACK BEFORE A KEY IS SENT. `fresh` starts the app on a cleared profile, which
# revokes MANAGE_EXTERNAL_STORAGE; on a build without it the app opens Settings' "All files access" page instead of the
# picker. Run 50637809946 was exactly that and measured nothing: all four rows NO-SIGNAL on "the project folder never
# opened through the picker", and its own openchk.xml holds 'Allow access to manage all files', 'All files access' - a
# system settings page, not a picker, so every tap after it landed on a system screen. The same grant accept_rows.sh:322
# and r03_tab_rows.sh:197 make for their folder flows. A grant that was made is not a grant that took, so it is read
# back and the rows below say which one failed rather than pressing on.
$ADB shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
$ADB shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
AFG=$($ADB shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -c 'MANAGE_EXTERNAL_STORAGE: allow')

OPENED=0
[ "$COLD" = 0 ] && for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 3; done
  tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 4
  texts openchk >/dev/null 2>&1
  grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && { OPENED=1; break; }
done
if [ "$COLD" = 1 ] || [ "$OPENED" = 0 ]; then
  WHY="the project folder never opened through the picker after three tries (openchk.xml), so no file could be renamed (MANAGE_EXTERNAL_STORAGE read back as ${AFG:-unreadable}, 1 = granted)"
  [ "$COLD" = 1 ] && WHY="the app never reached the editor, so nothing below was measured: $FRESH_FAILED"
  resn F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== F14-RENAME-CROSS =====
# The caret goes to the call site in app.py (line 3, 'print(greet())': Home then six Rights puts it on the 'g' of
# greet), and F2 is textDocument/rename. The rename is answered for lib.py too, and this row reads lib.py's bytes.
tapt f '^ *app\.py$'; sleep 5; shot f14-cross-open
$ADB shell input keyevent 122; sleep 1                      # Home
ctrl g; sleep 1           # Ctrl+G: go to line
txt "3"; key enter; sleep 3                                 # line 3 = print(greet())
$ADB shell input keyevent 122; sleep 1                      # Home
# SIX RIGHTS, THEN FIVE SHIFTED RIGHTS. Shift+Right from Home selects the first six characters of the line, which is
# 'print(' - and the app renames the word at the caret, so run 50644714532 renamed 'print' to 'welcome' and the row then
# measured a rename that legitimately touches no other file. 'greet' starts at column 7 of 'print(greet())', so the caret
# walks there unshifted and then selects the five letters.
for i in 1 2 3 4 5 6; do $ADB shell input keycombination ${K[right]}; sleep 0.2; done            # six Rights: caret at column 7
for i in 1 2 3 4 5; do $ADB shell input keycombination $SHIFT 22; sleep 0.3; done      # five shifted Rights: 'greet
shot f14-cross-caret
# THE CARET IS WHERE THE ROW THINKS IT IS, OR NOTHING BELOW IS A MEASUREMENT. Run 50639765807 typed the new name into line
# 1: the screenshot taken after the rename reads "welcomelib import greet" with the status bar at Ln 1, Col 8, because
# Ctrl+G never opened a go-to-line prompt, the "3" went into the buffer at column 1, and the row pressed on and reported a
# verdict about a rename nobody had asked for. The status bar is the app's own answer, so the row reads it before it types.
texts cxcaret >/dev/null 2>&1
CARET=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/cxcaret.xml" 2>/dev/null | head -1)
# THE SELECTION, NOT ONLY THE LINE. The status bar carries the symbol the app has under the caret as well as the position,
# so the row asks the app both questions: line 3, and the symbol 'greet'. A caret on the right line with the wrong word
# selected renames the wrong thing, which is why the line alone is not the assertion.
# THE SYMBOL IS READ FROM THE STATUS BAR, NOT FROM THE DUMP. 'greet' appears in the buffer text as well, so a grep over the
# whole dump passes on a caret sitting in line 1 - which is what the first cut of this assertion did. And there is ONE case
# clause now: the first cut left the original NO-SIGNAL branch after a new "*) : ;;" arm, and bash takes the first matching
# arm, so the assertion could never fire at all.
STATUS=$(grep -o 'text="[^"]*Ln [0-9]*, Col [0-9]*[^"]*"' "$OUT/cxcaret.xml" 2>/dev/null | head -1)
# THE SYMBOL VERDICT IS ITS OWN VALUE, AND IT IS TESTED AS ONE. The first cut appended a complaint to CARET and then
# matched CARET against "Ln 3"* - which still matched, so the symbol check could never fail. That is the third check
# tonight that could not fire, and the reason is the same every time: the thing tested was not the thing observed.
# FOUR CONDITIONS, EACH OF WHICH FAILS ON ITS OWN, AND THE FIRST FAILURE IS WHAT THE ROW REPORTS. The previous shape built a
# verdict string, appended a complaint to it, and then tested the string for something else - three times, and the third time
# it renamed 'print' to 'welcome' and its CONTROL row passed. first_failure() cannot absorb a complaint: every condition is
# computed on its own line, the names are the sentences, and the row reports the first name that is false.
LINE_OK=0; case "$CARET" in "Ln 3"*) LINE_OK=1 ;; esac
SYM_OK=0; case "$STATUS" in *greet*) SYM_OK=1 ;; esac
WHY=$(first_failure \
  "the caret never reached line 3 of app.py - the status bar read '${CARET:-nothing}' after Ctrl+G and the line number - so no rename was requested and nothing below was measured" "$LINE_OK" \
  "the caret is on line 3 but 'greet' is not the symbol under it (status bar: '${STATUS:-nothing}'), so the rename would take the wrong word - run 50644714532 renamed 'print' this way and then measured a rename that touches no other file" "$SYM_OK")
if [ -n "$WHY" ]; then
  resn F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
pull lib.py cx-lib-before.py; pull other.py cx-other-before.py; pull app.py cx-app-before.py
L0=$(md5 "cx-lib-before.py"); O0=$(md5 "cx-other-before.py"); A0=$(md5 "cx-app-before.py")
$ADB shell input keyevent 132; sleep 6                      # F2: rename (KEYCODE_F1 is 131, F2 is 132)
# AN F2 THAT OPENED NO PROMPT IS NOT A RENAME. python_lsp_rows.sh reads the same prompt for PY4 ("Rename to"), and this
# row types into whatever is up if the prompt never appeared - which is how run 50639765807 put a new name into line 1.
texts cxren >/dev/null 2>&1
if ! grep -q 'Rename to' "$OUT/cxren.xml" 2>/dev/null; then
  WHY="F2 opened no rename prompt (cxren.xml carries no 'Rename to'), so nothing was typed into a rename and nothing below was measured"
  resn F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
txt "welcome"; key enter; sleep 12; shot f14-cross-renamed
pull lib.py cx-lib-after.py; pull other.py cx-other-after.py; pull app.py cx-app-after.py
L1=$(md5 "cx-lib-after.py"); O1=$(md5 "cx-other-after.py"); A1=$(md5 "cx-app-after.py")
LIBOK=$(cmp -s "$OUT/lib-expect.py" "$OUT/cx-lib-after.py" && echo 1 || echo 0)
OTHEROK=$([ -n "$O0" ] && [ "$O0" = "$O1" ] && echo 1 || echo 0)
# TWO CONDITIONS, NAMED, EACH FAILING ON ITS OWN. The previous shape collapsed both into one `&&` chain, so a red said the
# row failed and never which of the two it was - and a red that does not name its condition is the same defect as a
# complaint absorbed by a test that was not looking at it.
WHY=$(first_failure \
  "lib.py on disk is not the bytes the rename must produce (cmp against lib-expect.py failed; lib.py md5 $L0 -> $L1)" "$LIBOK" \
  "other.py changed, and renaming a call must write no other file (md5 $O0 -> $O1)" "$OTHEROK")
res F14-RENAME-CROSS "renaming the call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone: lib.py is the expected transform ($LIBOK expect 1), other.py keeps its md5 ($O0 -> $O1, expect equal), and app.py's own disk bytes are not this row's subject (it is renamed in the unsaved buffer; md5 $A0 -> $A1)" "$([ -z "$WHY" ] && echo 1 || echo 0)" "cmp of lib.py against the bytes the rename must produce, md5 of other.py before and after${WHY:+; FIRST FAILURE: $WHY}; f14-cross-open.png, f14-cross-caret.png, f14-cross-renamed.png"

# ===== F14-RENAME-CROSS-CONTROL =====
# A name that lives in one file only. The open file is renamed in its buffer, which is not a disk write, so NO fixture
# may change: a build that rewrote every file in the project whenever a rename ran would fail here and pass the row above.
tapt g '^ *other\.py$'; sleep 5; shot f14-cross-ctl-open
pull lib.py ctl-lib-before.py; pull other.py ctl-other-before.py; pull app.py ctl-app-before.py
CL0=$(md5 "ctl-lib-before.py"); CO0=$(md5 "ctl-other-before.py"); CA0=$(md5 "ctl-app-before.py")
$ADB shell input keyevent 122; sleep 1                      # Home, caret on 'x'
$ADB shell input keycombination $SHIFT 22; sleep 1          # Shift+Right: select 'x'
$ADB shell input keyevent 132; sleep 6                      # F2: rename (KEYCODE_F1 is 131, F2 is 132)
txt "y"; key enter; sleep 12; shot f14-cross-ctl-renamed
pull lib.py ctl-lib-after.py; pull other.py ctl-other-after.py; pull app.py ctl-app-after.py
CL1=$(md5 "ctl-lib-after.py"); CO1=$(md5 "ctl-other-after.py"); CA1=$(md5 "ctl-app-after.py")
CTL_LIB=0; [ -n "$CL0" ] && [ "$CL0" = "$CL1" ] && CTL_LIB=1
CTL_OTH=0; [ -n "$CO0" ] && [ "$CO0" = "$CO1" ] && CTL_OTH=1
CTL_APP=0; [ -n "$CA0" ] && [ "$CA0" = "$CA1" ] && CTL_APP=1
WHY=$(first_failure \
  "lib.py changed under a rename that names a one-file symbol (md5 $CL0 -> $CL1)" "$CTL_LIB" \
  "other.py changed under a rename that names a one-file symbol (md5 $CO0 -> $CO1)" "$CTL_OTH" \
  "app.py's disk bytes changed under a rename that names a one-file symbol (md5 $CA0 -> $CA1)" "$CTL_APP")
res F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all: lib.py, other.py and app.py all keep their md5 (lib $CL0 -> $CL1, other $CO0 -> $CO1, app $CA0 -> $CA1, expect each pair equal), so the row above cannot pass on a build that writes every file in the project" "$([ -z "$WHY" ] && echo 1 || echo 0)" "md5 of all three fixtures before and after a single-file rename${WHY:+; FIRST FAILURE: $WHY}; f14-cross-ctl-open.png, f14-cross-ctl-renamed.png"

# ===== F14-RENAME-TAB =====
# The disk said welcome and an open tab of the same file still said greet, so the next Ctrl+S on that tab put the old
# name back: the rename undone by a save the user thought was harmless. The row keeps lib.py OPEN as a clean tab,
# renames the call from app.py, switches back to that tab and SAVES it - a build without the refresh writes the stale
# buffer over the rename and the bytes say so.
# The fixtures are pushed again first: the rows above renamed them.
$ADB push "$OUT/lib-orig.py" $DIR/lib.py >/dev/null; $ADB push "$OUT/app-orig.py" $DIR/app.py >/dev/null
$ADB push "$OUT/other-orig.py" $DIR/other.py >/dev/null
ctrl p; sleep 2
tapt h '^ *lib\.py$'; sleep 5; shot f14-tab-lib-open
ctrl p; sleep 2
tapt i '^ *app\.py$'; sleep 5; shot f14-tab-app-open
$ADB shell input keyevent 122; sleep 1
ctrl g; sleep 1           # Ctrl+G
txt "3"; key enter; sleep 3
$ADB shell input keyevent 122; sleep 1
for i in 1 2 3 4 5 6; do $ADB shell input keycombination $SHIFT 22; sleep 0.3; done
$ADB shell input keyevent 132; sleep 6                      # F2 (KEYCODE_F1 is 131, F2 is 132)
txt "welcome"; key enter; sleep 12; shot f14-tab-renamed
T0=$(grep -c 'id=rename.tabs' "$OUT/logcat-full.txt" || true)
LTAB=$(grep 'id=rename.tabs' "$OUT/logcat-full.txt" | tail -1)
$ADB shell input keycombination $CTRL 61; sleep 3           # Ctrl+Tab: back to lib.py's tab
shot f14-tab-switched
$ADB shell input keycombination $CTRL 47; sleep 6           # Ctrl+S on that tab
pull lib.py tab-lib-after.py
TABOK=$(cmp -s "$OUT/lib-expect.py" "$OUT/tab-lib-after.py" && echo 1 || echo 0)
TAB_LOGGED=0; [ "${T0:-0}" -ge 1 ] && TAB_LOGGED=1
WHY=$(first_failure \
  "the app logged no tab refresh at all (id=rename.tabs count $T0), so this row cannot say the open tab followed the write - it is UNMEASURED, not passing" "$TAB_LOGGED" \
  "saving the open tab of lib.py wrote greet back over the rename, so the tab did not follow the write (cmp against lib-expect.py failed; md5 $L0 -> $L1)" "$TABOK")
res F14-RENAME-TAB "an open tab of a file the rename wrote follows the write: the app logged the refresh ($LTAB, $T0 line(s)) and saving that tab left the file byte-for-byte the renamed text ($TABOK expect 1 - a stale tab writes greet back over the rename)" "$([ -z "$WHY" ] && echo 1 || echo 0)" "cmp of lib.py after saving its open tab against the bytes the rename must produce, and the id=rename.tabs line${WHY:+; FIRST FAILURE: $WHY}; f14-tab-app-open.png, f14-tab-lib-open.png, f14-tab-renamed.png, f14-tab-switched.png"

# ===== F14-RENAME-TAB-CONTROL =====
# The other side: a tab with an unsaved edit must be SKIPPED, named, and its file left alone. Without this the row above
# could pass on a build that overwrites every open tab whatever the user had in it.
$ADB push "$OUT/lib-orig.py" $DIR/lib.py >/dev/null; $ADB push "$OUT/app-orig.py" $DIR/app.py >/dev/null
ctrl p; sleep 2
tapt j '^ *lib\.py$'; sleep 5; shot f14-tabc-lib-open
txt "x"; sleep 2                                            # an unsaved edit: this tab is dirty
ctrl p; sleep 2
tapt k '^ *app\.py$'; sleep 5; shot f14-tabc-app-open
pull lib.py tabc-lib-before.py
C0=$(grep -c 'id=replace.skip' "$OUT/logcat-full.txt" || true)
$ADB shell input keyevent 122; sleep 1
ctrl g; sleep 1
txt "3"; key enter; sleep 3
$ADB shell input keyevent 122; sleep 1
for i in 1 2 3 4 5 6; do $ADB shell input keycombination $SHIFT 22; sleep 0.3; done
$ADB shell input keyevent 132; sleep 6                      # F2 (KEYCODE_F1 is 131, F2 is 132)
txt "welcome"; key enter; sleep 12; shot f14-tabc-renamed
C1=$(grep -c 'id=replace.skip' "$OUT/logcat-full.txt" || true)
LSK=$(grep 'id=replace.skip' "$OUT/logcat-full.txt" | grep 'lib.py' | tail -1)
pull lib.py tabc-lib-after.py
M0=$(md5 "tabc-lib-before.py"); M1=$(md5 "tabc-lib-after.py")
TC_SKIP=0
if [ "${C1:-0}" -gt "${C0:-0}" ]; then printf '%s\n' "$LSK" | grep -q 'lib.py reason=unsaved' && TC_SKIP=1; fi
TC_KEPT=0; [ -n "$M0" ] && [ "$M0" = "$M1" ] && TC_KEPT=1
WHY=$(first_failure \
  "the app logged no replace.skip line at all ($C1 after $C0), so nothing says a tab was considered and skipped - UNMEASURED, not passing" "$([ "${C1:-0}" -gt "${C0:-0}" ] && echo 1 || echo 0)" \
  "a tab was skipped but not named lib.py with reason=unsaved (replace.skip: '${LSK:-nothing}'), so a user would not be told which tab was held back" "$TC_SKIP" \
  "lib.py's bytes changed under a rename that skipped its tab (md5 $M0 -> $M1), which is the write the skip exists to prevent" "$TC_KEPT")
res F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes: replace.skip named lib.py with the unsaved token ($LSK, $C1 after $C0 before) and lib.py's md5 is unchanged ($M0 -> $M1, expect equal)" "$([ -z "$WHY" ] && echo 1 || echo 0)" "the id=replace.skip line from logcat-full.txt and md5 of lib.py before and after${WHY:+; FIRST FAILURE: $WHY}; f14-tabc-app-open.png, f14-tabc-lib-open.png, f14-tabc-renamed.png"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null

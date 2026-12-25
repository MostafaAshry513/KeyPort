#!/usr/bin/env bash
# KeyPort R13 breadcrumb QA rows BC0-BC5 (adb on an emulator). Usage: breadcrumb_rows.sh app-debug.apk outdir
#
# What this proves. The breadcrumb is the symbol path in the status line (MainActivity:1319 ->
# StatusLine.text), built by SymbolOutline.extract + Breadcrumb.label for the caret's line. BC1-BC4 assert
# it names the heading the caret sits under, read from the accessibility tree, on a markdown file with
# nested headings.
#
# The control, BC0: the same assertion against a file whose outline is empty (notes.txt -> SymbolOutline
# returns nothing, so crumbs is ""). The assertion MUST fail there. BC0 is PASS only when it did fail, and
# FAIL with "control did not go red" when the string appears anyway, because then BC1 could pass without a
# breadcrumb existing at all. BC5 checks the crumb after switching tabs away and back (the stale path at
# MainActivity:107).
#
# Signal: the status line text node, "Markdown   Ln 7, Col 1   Alpha > Beta   ...". Every read waits for the
# line to settle (two agreeing dumps >= 0.6 s apart) because the outline is rebuilt 400 ms after a change.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
# THE COLD START IS THE LIBRARY'S NOW (kp-185), AND TWO THINGS ABOUT THIS FILE CHANGED WITH IT. Its clear pause was 0.3s
# and is now one second, and its wait was sixty dumps at 0.5s - returning 0 even when the editor never arrived - and is
# now bounded by the clock, returning 1 when the editor never arrived so the rows after it read NO-SIGNAL. Its ANR
# dismissal was tap_text '^Wait$' and is now tapt 'Wait|Close app|OK': a dialog offering only Close app or OK is
# dismissed where this file used to leave it on screen. THAT IS THE ONE WAY A VERDICT COULD MOVE, and if a row below
# changes across this commit the question is whether the old verdict was the dialog and not the app - which this comment
# cannot answer and a run can. Runtimes either side of this commit are not comparable: the clear pause and the wait bound
# both changed.
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the one cold start (kp-185)
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
OPENFILE_RECORD_TREE=1   # DOPEN: record whether the app received a tree, read from its own welcome.close line
. "$(dirname "$0")/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> ALLOW -> the file in the app sidebar
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
# THE STATUS LINE IS READ THROUGH lib/text_attrs.inc.sh, NOT WITH A GREP OVER text="...". uiautomator writes the dump as
# XML, so a crumb the screen shows as "Alpha > Beta" arrives as "Alpha &gt; Beta" - and the grep this file carried printed
# the escaped form, so BC1/BC2/BC3/BC5 compared 'Alpha > Beta' against 'Alpha &gt; Beta' and redded on a build whose
# breadcrumb was right. BC4, the one expected crumb with no arrow in it, passed on the same runs, which is what says the
# difference is the escaping and not the product. Two readers in this tree had already written the finding down
# (bar_clipboard_rows.sh:125, caret_rows.sh:320); this one read the same dump without it. The library unescapes, keeps
# content-desc, and writes a sidecar saying which attribute each line came from.
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # text_attrs_read(): the one reader of a dump's text, unescaped
# AND resn, BECAUSE THE LIBRARY REACHES FOR IT. lib/text_attrs.inc.sh's text_attrs_row() writes a NO-SIGNAL row through
# resn(), and lib_closure_check read that as a call this driver cannot satisfy - one new finding the moment the source line
# above existed. The baseline is a ratchet that may not grow ("never add a line to make a new failure quiet - fix the
# driver"), so the driver brings the emitter its library reaches for. Nothing here calls text_attrs_row(); this is the
# closure, not a row.
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the emitter lib/text_attrs.inc.sh's row helper calls
texts() { dump "$1" >/dev/null; text_attrs_read "$OUT/$1.xml" "$OUT/$1.textsrc.txt" text; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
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
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
tap_text() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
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
tapt() { local xy i w; for i in $(seq 1 20); do xy=$(tap_text "$1" "$2")
    if grep -q "isn't responding\|has stopped" "$OUT/$1.xml" 2>/dev/null; then w=$(tap_text "$1w" '^Wait$') && adb shell input tap $w; sleep 1; continue; fi
    [ -n "$xy" ] && { adb shell input tap $xy; return 0; }; sleep 0.3; done; return 1; }
# the whole status line (language, caret, crumbs, problems, encoding, theme, hint) as one string
stline() { texts "$1" | python3 -c '
import re,sys
for t in sys.stdin.read().splitlines():
    if re.search(r"Ln \d+, Col \d+", t):
        print(t); break
'; }
has() { case "$1" in *"$2"*) return 0;; *) return 1;; esac; }
# THE DUMP A ROW READ IS THE ROW'S EVIDENCE, SO ITS NAME IS THE ROW'S NAME. These three readers took "$RANDOM" as their
# dump name, which left every row unable to cite the file it actually read - and the evidence cell then carried the status
# line instead, which is how ".txt" (from "Plain text, no grammar for .txt" on an app that had opened nothing) reached an
# evidence cell and was read as a file the run never wrote. The caller now passes the name; the row cites it.
goto() { local d="$1" n="$2" i; for i in 1 2 3; do ctrl g; txt "$n"; key enter
    local v; for j in 1 2 3 4 5 6 7 8 9 10; do v=$(stline "$d"); has "$v" "Ln $n," && return 0; sleep 0.4; done
    key esc; done; return 1; }
crumb_wait() { # $1 dump name, $2 substring: echo the status line once it carries it (timeout echoes the last read)
  local i t; for i in $(seq 1 16); do t=$(stline "$1"); has "$t" "$2" && { echo "$t"; return 0; }; sleep 0.6; done; echo "$t"; return 1; }
crumb_absent() { # $1 dump name, $2 substring: echo the status line once it is stable and does NOT carry it
  local i t prev=""; for i in $(seq 1 16); do t=$(stline "$1")
    if [ -n "$t" ] && [ "$t" = "$prev" ]; then if has "$t" "$2"; then echo "$t"; return 1; else echo "$t"; return 0; fi; fi
    prev="$t"; sleep 0.6; done; echo "$t"; return 1; }
want() { [ -z "${SHARD_ROWS:-}" ] && return 0; case " $SHARD_ROWS " in *" $1 "*) return 0;; *) return 1;; esac; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 0
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# fixtures: nested headings, and a file whose outline is empty (the control)
printf '# Alpha\n\nintro text\n\n## Beta\n\nbeta body\n\n### Gamma\n\ngamma body\n\n## Delta\n\ndelta body\n' > /tmp/bc_nested.md
printf 'alpha line\nbeta line\ngamma line\n' > /tmp/bc_notes.txt
adb shell mkdir -p /sdcard/Documents/kpproj
adb push /tmp/bc_nested.md /sdcard/Documents/kpproj/nested.md >/dev/null
adb push /tmp/bc_notes.txt /sdcard/Documents/kpproj/notes.txt >/dev/null
adb shell am force-stop com.google.android.documentsui
fresh clear; fresh

# openfile: picker -> USE THIS FOLDER -> ALLOW if present -> the file in the app's own sidebar.
# FILES ARE NOT SELECTABLE INSIDE AN OPEN_DOCUMENT_TREE PICKER. The tap is accepted, nothing is returned, no editor node
# appears, and the row then abstains saying "no editor node on screen" - the harness reporting its own mistake in the
# product's language (ART107). The verified order on the device is the picker, USE THIS FOLDER, ALLOW when the dialog
# appears, and only then the file, tapped in the app's own sidebar. USE THIS FOLDER's bar sits at y 891-1017 and overlays
# the file rows, so any bounds tap on that screen hits it; the tap here is by node text, never a coordinate.
# THE OPEN IS THE FIXTURE, SO ITS FAILURE IS EVERY ROW'S PRECONDITION. This line used to drop openfile's answer on the
# floor: on 4854dd38 the picker returned the tree (DOPEN PASS), the file tap did not land, and every row below then read
# the untitled document the cleared app had started on - "Plain text, no grammar for .txt" - and reported it against the
# product. openfile says which step failed in OPENFILE_WHY, and that sentence is what the rows below now carry.
OPEN_WHY=""
openfile 'nested\.md' || OPEN_WHY=${OPENFILE_WHY:-"the open of nested.md returned non-zero and gave no reason"}
S0=$(crumb_wait bcpre 'Markdown')
echo "fixture status: $S0" >> "$OUT/results.md"
shot 300-fixture
# THE CLAIM AND THE EVIDENCE ARE TWO DIFFERENT CELLS. The reading belongs in the claim, where a status line carrying
# "no grammar for .txt" is a sentence; in the evidence cell it was read as a file this run never wrote, which turned a
# measured FAIL into a NO-SIGNAL with the harness's bracket around it. The evidence cell names the dump the row read.
C_BCPRE="fixture opened and the status line is readable from the accessibility tree (the signal every row below uses)"
C_BC1="breadcrumb names the heading the caret is under (line 7 under ## Beta expects 'Alpha > Beta')"
C_BC2="nested heading path is outermost-first (line 11 under ### Gamma expects 'Alpha > Beta > Gamma')"
C_BC3="the breadcrumb follows the caret, not the file (line 15 under ## Delta expects 'Alpha > Delta')"
C_BC4="a caret under only the first heading shows one crumb and not the later one (line 3 expects 'Alpha' without 'Beta')"
C_BC0="CONTROL: with an empty outline (notes.txt, no headings) the breadcrumb assertion must fail; PASS means it did"
C_BC5="after switching tabs away and back the crumb is rebuilt for this file, not left empty or stale (line 7 expects 'Alpha > Beta')"
# ONE PLACE WHERE A ROW IS WRITTEN, AND ONE PLACE WHERE THE OPEN'S FAILURE IS ANSWERED FOR. With no fixture open there is
# no crumb to judge, so the row is a NO-SIGNAL naming the step openfile reached, not a red against a document nobody asked
# for.
bc_row() { # id claim dump verdict
  if [ -n "$OPEN_WHY" ]; then
    resn "$1" "$2" 0 "nested.md was never opened, so this row had no subject: $OPEN_WHY; the status line at the end of the attempt read '${S0:-nothing}'; evidence: $3"
  else
    res "$1" "$2" "$4" "$3"
  fi; }

if want BCPRE; then
bc_row BCPRE "$C_BCPRE [read: $S0]" bcpre.xml $(has "$S0" 'Markdown' && has "$S0" 'Ln ' && echo 1 || echo 0)
fi

if want BC1; then
goto bc1 7; T=$(crumb_wait bc1 'Alpha > Beta'); shot 301-bc1
bc_row BC1 "$C_BC1 [read: $T]" bc1.xml $(has "$T" 'Alpha > Beta' && echo 1 || echo 0)
fi

if want BC2; then
goto bc2 11; T=$(crumb_wait bc2 'Alpha > Beta > Gamma'); shot 302-bc2
bc_row BC2 "$C_BC2 [read: $T]" bc2.xml $(has "$T" 'Alpha > Beta > Gamma' && echo 1 || echo 0)
fi

if want BC3; then
goto bc3 15; T=$(crumb_wait bc3 'Alpha > Delta'); shot 303-bc3
bc_row BC3 "$C_BC3 [read: $T]" bc3.xml $(has "$T" 'Alpha > Delta' && echo 1 || echo 0)
fi

if want BC4; then
goto bc4 3; T=$(crumb_wait bc4 'Alpha'); shot 304-bc4
bc_row BC4 "$C_BC4 [read: $T]" bc4.xml $(has "$T" 'Alpha' && ! has "$T" 'Beta' && echo 1 || echo 0)
fi

if want BC0; then
# THE CONTROL: no outline at all. The same assertion must fail here, or BC1 proves nothing. It opens its own file, so its
# open has its own failure sentence rather than the fixture's.
CTL_WHY=""
openfile 'notes\.txt' || CTL_WHY=${OPENFILE_WHY:-"the open of notes.txt returned non-zero and gave no reason"}
if [ -n "$CTL_WHY" ]; then
  crumb_wait bc0 'Plain text' >/dev/null
  resn BC0 "$C_BC0" 0 "notes.txt was never opened, so the control had no subject: $CTL_WHY; evidence: bc0.xml"
else
  # THE OPEN BEING PROVED IS NOT THE SAME FACT AS THE CONTROL FILE BEING ON SCREEN, AND THIS BLOCK USED TO TREAT IT AS ONE.
  # openfile returns 0 only after the app wrote its own 'file.open name=notes.txt' (lib/openfile.inc.sh), so the app did take
  # the document. What was read next was not checked at all: `crumb_wait bc0 'Plain text' >/dev/null` threw the wait's verdict
  # away, and `goto bc0 2` then proved only that SOME document reads "Ln 2," - nested.md reads it too, so a control whose
  # subject never reached the screen walked on and the caret moved in the fixture. The row below now requires the control
  # file's own language before it moves anything, and when the app has taken the open and the language still is not there it
  # says exactly that instead of judging a screen it cannot name. This is the only place in the file that opens a second
  # document in one run, and the only place where the wrong document on screen was invisible to every check above it.
  PW=$(crumb_wait bc0 'Plain text')
  if ! has "$PW" 'Plain text'; then
    res BC0 "$C_BC0 [the app logged file.open name=notes.txt, and the status line still read '$PW' 16 dumps later: that is not the control file's language, so no caret was moved and no crumb was judged. A document that opens and does not reach the editor is the app's to answer for, which is why this is a verdict and not an abstention]" 0 bc0.xml
  else
  goto bc0 2
  T=$(crumb_absent bc0 'Alpha'); shot 305-bc0-control
  SIG=$(has "$T" 'Plain text' && echo 1 || echo 0)          # the control file is the one on screen, and its own language is what says so
  ABS=$(! has "$T" 'Alpha' && echo 1 || echo 0)             # and the crumb assertion really did fail there
  res BC0 "$C_BC0 [on-screen=$SIG crumb-absent=$ABS; read: $T; the open was proved by the app's file.open line, so on-screen=0 here means the control file is not the document being read and not that the signal is wrong]" $([ "$SIG" = 1 ] && [ "$ABS" = 1 ] && echo 1 || echo 0) bc0.xml
  fi
fi
fi

if want BC5; then
ctrl tab; goto bc5 7; T=$(crumb_wait bc5 'Alpha > Beta'); shot 306-bc5
bc_row BC5 "$C_BC5 [read: $T]" bc5.xml $(has "$T" 'Alpha > Beta' && echo 1 || echo 0)
fi

shot 307-final
kill $LCPID 2>/dev/null
grep -q '| FAIL |' "$OUT/results.md" && exit 1
exit 0

#!/usr/bin/env bash
# KeyPort landing rows: the four features that shipped after 3219e0ad, measured as what the user sees.
# Usage: landing_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. Four landings (88383228, c4cd0201, 44d59bac, 37a565fd) were measured by unit tests and by
# a build report, and no row in this tree ever asked the device what a reader sees after running the command. These
# rows do: the clipboard carries what the app says it carries, the selection is the whole line, the array becomes
# one item per line, and a refusal says so in the app own words.
#
# EVERY ROW READS THE SCREEN FIRST. The first condition in each is whether the pasted tab or the editor could be
# read at all, so an unreadable dump abstains (resn) instead of blaming the product; the rest are named through
# first_failure(), so a red says which condition failed in the words of what was seen.
#
# THE TEST PACKAGE IS INSTALLED BESIDE THE APP. Every probe names app.keyport.ide exactly; a prefix match or a
# pm list | grep would find app.keyport.ide.test as well.
# THE PRECONDITION IS THE APP'S OWN WORDS, AND IT HAS THREE STATES, NOT TWO. The app logs 'symbols index start
# files=<candidates>' when the indexer is asked and 'symbols index=<defs> files=<read>' when it finishes, so:
#   no start line within 20 s     - the key reached no command or the palette never asked for the index: NO-SIGNAL,
#                                   because the row cannot see the feature it is about;
#   start but no finish in 90 s   - the setup is PROVEN and the finding is the timing: a real FAIL, since a project his
#                                   size is exactly what the feature has to work on;
#   both                          - the row proceeds and its assertions mean what they say.
# Both counts come from the app and are reported as evidence; nothing here asserts how many files or symbols there are.
#
# THE CONTROL IS A NAME THE PROJECT DOES NOT DEFINE, AND IT MAY NOT PASS ON A BROKEN PALETTE. 'of 0 row=<none>' is also
# what an unopened or empty palette writes, so before the commit is read the row requires the palette's own screen to
# carry the typed query with its symbols header or its empty hint, and it requires the positive leg's commit line in the
# same log to name a list larger than zero - derived from that line, not typed here. Then no 'symbols open' line may
# appear and the caret may not move. The two legs are emitted by this one script and are never dispatched apart.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="COPY-FILE-FOLDER COPY-FILE-STEM COPY-FILE-STEM-CTL SELECT-WHOLE-LINES JSON-UNWRAP JSON-UNWRAP-CTL SEARCH-PATTERN"

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-symbol-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture: a count that can say the read failed
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$(dirname "$0")/lib/expect.inc.sh"      # first_failure(): named conditions, first failure reported
. "$(dirname "$0")/lib/palette.inc.sh"      # palrows(): the palette's own row count for a query, so a missing command abstains
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml sym-open.png sym-palette.png sym-jumped.png symctl-palette.png symctl-after.png sp-palette.png cff-palette.png cstem-palette.png cstemctl-palette.png wlines-palette.png junwrap-palette.png junctl-palette.png"
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
. "$(dirname "$0")/lib/keycodes.inc.sh"  # keycode_checked(): the checked keycode resolver ctrl() and cshift() send with
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59; ALT=57
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
# A DUMP THAT IS PROVEN TO BE THIS ATTEMPT'S. uiautomator writes /sdcard/u.xml and fails without saying so when it cannot
# get an idle state; the file from the previous dump then survives, so a reader that simply cats it re-reads the same stale
# screen for every poll of a wait loop. That is how the highlight guard failed on 01937d56 while later dumps in the same run
# carried the text it was looking for. The device file is removed first, the copy is kept only when it is a real hierarchy,
# and a failed dump therefore yields nothing rather than the last screen that worked.
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
# THE NAME IS NOT status(), AND THAT IS THE FIX. This is the lib's one-line formula over THIS script's own texts(),
# which reads text nodes out of the dump itself instead of through screen() - the same variant r03_tab_rows.sh declares.
# Calling it status() made it a shadow of lib/screen.inc.sh's status(), a name that lib defines and this script does not
# source: the two bodies happened to be identical today, so the drift was invisible until the lib's changed. A local
# reader under a name no lib defines cannot drift from a lib, and the body is unchanged.
caretpos() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tap_text() { dump "$1" >/dev/null 2>&1 || return 1
  text_attrs_center "$OUT/$1.xml" "$2"; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
line()   { txt "$1"; key enter; }                     # type and submit, for the rows that type their own fixture
hasc()   { texts "$2" | grep -cF -- "$1"; }        # text nodes containing a literal string
hasex()  { texts "$2" | grep -cxF -- "$1"; }       # text nodes exactly equal to a literal string
park()   { $ADB shell input keycombination $CTRL $(keycode_of end); sleep 0.8; key enter; sleep 0.8; }

# tab_is TAG NAME MARK [SECONDS] [FO0] [switch]: the file this row is about to measure is the file on screen. Prints a
# sentence and returns 1 when it is not, and writes the signal that answered - and how many dumps it took - to
# $OUT/tab-signal.txt and $OUT/tab-dumps.txt for the row's cell.
#
# WHY A TAP IS NOT PROOF. A restored tab keeps its own name in the strip and its own text in the editor, so the caret would
# move inside the wrong file and every answer below would be about that file.
#
# TWO SIGNALS, AND THE STRONGER ONE WINS WHEREVER IT EXISTS. The editor's own text, with a mark only that fixture carries,
# is the proof that the fixture's bytes are on screen: the tab strip naming the file cannot satisfy it. The fallback is the
# app's own open line, `file.open name=<file>`, written in openUri() as "the app's own answer to 'open this'", and it can
# still go red because a wrong file never logs its name. The fallback exists because a dump can be wrong in two ways that
# have both been measured: the file it is read from survives a failed uiautomator run, so a poll can read the previous
# screen, and the buffer itself can be dirty from a stray keystroke - on 01937d56 a single 'x' typed into the app turned
# `only_once` into `oxnly_` and every dump carried that, across installs, while the file on disk was clean. A mark that is
# not found therefore cannot, on its own, say "the wrong file": it says "not this text". FO0 is the count of open lines
# taken BEFORE the tap, so a line that was already in the capture cannot satisfy the guard.
#
# IT WAITS, AND EACH POLL IS A FRESH CAPTURE. The first version sampled once, five seconds after the tap, and on f17aee25 it
# read a dump carrying every .py name in the tree and not app.py's own line while the same run renamed at uri=.../app.py.
# The second version polled but read whatever dump() left behind, so a failed capture re-read the same screen for 15 s. The
# count of dumps it took, and which one answered, is printed in the cell.
#
# The mark is grepped out of the raw dump, so it must carry no character the XML escapes: a quote arrives as &quot;.
tabsig() { cat "$OUT/tab-signal.txt" 2>/dev/null || true; }
tabdumps() { cat "$OUT/tab-dumps.txt" 2>/dev/null || true; }
tab_is() {
  local tag=$1 want=$2 mark=$3 secs=${4:-15} fo0=${5:-0} sw=${6:-0} end node nodetext names shown fcount last n=0
  : > "$OUT/tab-signal.txt"; : > "$OUT/tab-dumps.txt"
  end=$(( $(date +%s) + secs ))
  while :; do
    n=$((n + 1))
    texts "$tag" >/dev/null 2>&1
    node=$(grep -o '<node[^>]*CodeEditor[^>]*>' "$OUT/$tag.xml" 2>/dev/null | head -1)
    nodetext=$(printf '%s' "$node" | grep -o 'text="[^"]*"' | head -1 | sed 's/^text="//;s/"$//')
    if [ -n "$nodetext" ]; then
      grep -qF -- "$mark" "$OUT/$tag.xml" 2>/dev/null && { printf 'text' > "$OUT/tab-signal.txt"; printf '%s' "$n" > "$OUT/tab-dumps.txt"; return 0; }
    elif [ "$sw" = 0 ]; then
      # THE POLL COUNTS NOTHING IT COULD NOT READ: a failed read here used to look like "no new file.open line yet" and
      # the wait went on to time out against an instrument that was never listening.
      if ! logcount_capture 'file.open name=' -; then
        printf 'the logcat capture could not be read while waiting for the open, so the wait was measuring nothing: %s' "$LC_WHY"
        return 1
      fi
      fcount=$LC_N
      if [ "$fcount" -gt "$fo0" ]; then
        last=$(grep 'file.open name=' "$OUT/logcat-full.txt" | tail -1)
        case "$last" in *"file.open name=$want"*) printf 'file.open' > "$OUT/tab-signal.txt"; printf '%s' "$n" > "$OUT/tab-dumps.txt"; return 0 ;; esac
      fi
    fi
    [ "$(date +%s)" -ge "$end" ] && break
    sleep 1.5
  done
  printf '%s' "$n" > "$OUT/tab-dumps.txt"
  names=$(texts "$tag" 2>/dev/null | grep -oE '[A-Za-z0-9_.-]+\.py' | sort -u | paste -sd, -)
  shown=$(python3 - "$OUT/$tag.xml" <<'PYX'
import html, re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    print(''); raise SystemExit
m = re.search(r'<node[^>]*CodeEditor[^>]*>', x)
t = re.search(r' text="([^"]*)"', m.group(0)) if m else None
print(html.unescape(t.group(1)).replace('\n', '\u23ce')[:120] if t else '')
PYX
)
  if [ -n "$shown" ]; then
    printf 'the editor text after %s dumps in %ss reads "%s" and does not carry %s, which only %s has (the .py names the dump carries: %s)' "$n" "$secs" "$shown" "'$mark'" "$want" "${names:-none}"
    return 1
  fi
  if [ "$sw" = 1 ]; then
    printf 'no identity signal after %s dumps in %ss: the dump carries no editor text node and a tab switch logs no file.open line, so this row cannot say which tab is in front (the .py names the dump carries: %s)' "$n" "$secs" "${names:-none}"
    return 1
  fi
  # A COUNT IS A READING ONLY WHEN THE READ SUCCEEDED. `grep -c ... || true` with ${fcount:-0} on top turns "the capture
  # could not be read" into "the app logged no file.open line", which is a product fact this row never observed - and it is
  # the difference between a NO-SIGNAL and a green. logcount_capture tells a successful zero from a failed read, and the
  # failed read leaves this function with a sentence instead of a verdict.
  if ! logcount_capture 'file.open name=' -; then
    printf 'the logcat capture could not be read, so whether this window holds a file.open line was never observed: %s' "$LC_WHY"
    return 1
  fi
  fcount=$LC_N
  if [ "$fcount" -eq 0 ]; then
    printf 'neither signal names a file after %s dumps in %ss: the dump carries no editor text node and the capture holds no file.open line at all in this window, so the app open was never logged (the .py names the dump carries: %s)' "$n" "$secs" "${names:-none}"
    return 1
  fi
  last=$(grep 'file.open name=' "$OUT/logcat-full.txt" | tail -1)
  printf 'the tap did not open %s after %s dumps in %ss: the editor text node is empty and the capture has no new file.open line for it - the last one reads "%s" (the .py names the dump carries: %s)' "$want" "$n" "$secs" "$last" "${names:-none}"
  return 1
}
alive() { $ADB shell pidof $PKG >/dev/null; }
wait_log() { local pat=$1 secs=${2:-25} end
  # THE DEADLINE IS COMPUTED ON ITS OWN LINE, AND THAT IS THE WHOLE FIX. Written as
  # `local pat=$1 secs=${2:-N} end=$(( $(date +%s) + secs ))` the arithmetic is expanded before `local` assigns
  # anything, so `secs` is still unset and counts as 0: end becomes now, the loop never runs, and the wait returns
  # "not found" in the same second it was asked. Every wait in this script then reported the app as silent while
  # the app had answered - seen on the device as an op=typedef result=ok line in the capture beside a cell saying
  # "no type definition at all", and reproduced on a desk box in one second.
  end=$(( $(date +%s) + secs ))
  while [ "$(date +%s)" -lt "$end" ]; do
    if grep -q -- "$pat" "$OUT/logcat-full.txt" 2>/dev/null; then grep -- "$pat" "$OUT/logcat-full.txt" | tail -1; return 0; fi
    sleep 1
  done
  return 1; }
opens() { grep -c 'symbols open ' "$OUT/logcat-full.txt" 2>/dev/null || true; }
last_open() { grep -o 'symbols open .*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
# palette_shows TAG QUERY: the palette's own screen carries the query and either its symbols header or its empty hint.
# An unopened palette shows neither, which is why the control asserts this before it reads the commit line.
palette_shows() { local tag=$1 q=$2
  texts "$tag" >/dev/null 2>&1
  grep -q -- "$q" "$OUT/$tag.xml" 2>/dev/null || { printf 'the query "%s" is not on screen' "$q"; return 1; }
  grep -q 'No symbols match' "$OUT/$tag.xml" 2>/dev/null && return 0
  grep -q 'text="@ ' "$OUT/$tag.xml" 2>/dev/null && return 0
  printf 'the query is on screen but neither the symbols header nor the empty hint is'
  return 1
}
caret_is() { local tag=$1 caret
  texts "$tag" >/dev/null 2>&1
  caret=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/$tag.xml" 2>/dev/null | head -1)
  [ "$caret" = "$2" ] && return 0
  printf 'status bar read %s' "${caret:-nothing}"; return 1
}
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# ksend <sleep> <input-kind> <codes and names...>: the inline sender. A numeric argument is a keycode and
# passes through; anything else is resolved through keycode_checked, which exits 2 naming a key it cannot
# resolve instead of letting the word vanish and pressing a different chord.
ksend() { local slp=$1 kind=$2; shift 2; local out=() a c; for a in "$@"; do case "$a" in [0-9]*) out+=("$a");; *) c=$(keycode_checked "$a") || exit 2; out+=("$c");; esac; done; $ADB shell input "$kind" "${out[@]}"; sleep "$slp"; }

DIR=/sdcard/Documents/kpproj
# Two files, so the symbol the row opens is in a file the editor is not already showing: a picker that only searched
# the open document would fail. 'beta_helper' is defined once, on line 1 of sym_b.py, and appears nowhere else.
printf 'class Alpha:\n    def alpha_method(self):\n        return 1\n' > "$OUT/sym_a-orig.py"
printf 'def beta_helper(x):\n    return x\n\n\nclass BetaBox:\n    pass\n' > "$OUT/sym_b-orig.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/sym_a-orig.py" $DIR/sym_a.py >/dev/null
$ADB push "$OUT/sym_b-orig.py" $DIR/sym_b.py >/dev/null
# A TOKEN IN TWO FILE TYPES. The search-pattern row needs a hit the glob keeps and a hit it drops; one file cannot show
# both, and the QA project carries neither.
printf 'PATPAT = 1\n' > "$OUT/pat_a-orig.py"
printf 'the PATPAT line\n' > "$OUT/pat_b-orig.md"
$ADB push "$OUT/pat_a-orig.py" $DIR/pat_a.py >/dev/null
$ADB push "$OUT/pat_b-orig.md" $DIR/pat_b.md >/dev/null
# THE OPEN FILE AND THE EXPLORER SELECTION MUST BE IN DIFFERENT FOLDERS, or the row cannot tell "this file's folder" from
# "the folder the tree has selected": both would answer /kpproj and a build with only Copy Folder Path would pass. One
# file in a subfolder makes the two answers different strings, which is what the row reads.
$ADB shell mkdir -p $DIR/sub
printf 'def sub_marker():\n    return 2\n' > "$OUT/sym_sub-orig.py"
$ADB push "$OUT/sym_sub-orig.py" $DIR/sub/sym_sub.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/sub/sym_sub.py >/dev/null 2>&1
# A JSON array on disk, so the two unwrap rows read a fixture instead of a typing they cannot see.
printf '["alpha","beta"]\n[1,2]\n' > "$OUT/json_src-orig.txt"
$ADB push "$OUT/json_src-orig.txt" $DIR/json_src.txt >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/json_src.txt >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/pat_a.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/pat_b.md >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/sym_a.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/sym_b.py >/dev/null 2>&1

install_or_stop "$APK"
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1

# A SCRATCH TAB IS WHERE A CLIPBOARD IS READ. Ctrl+N gives an untitled buffer; Ctrl+V pastes into it; the dump then
# carries the text nodes of what the clipboard held. Nothing is written to the fixture this way.
scratch() { ctrl n; sleep 2; }
paste_read() { ctrl v; sleep 2; texts "$1" >/dev/null 2>&1; }

# COPY-FILE-FOLDER: File: Copy This File's Folder puts the folder the OPEN file sits in on the clipboard. It is not
# Copy Path (the whole path) and not Copy Folder Path (the explorer's selection): the row proves the first by the text
# it reads, which has to end at the folder and carry no file name.
# opened by quick open, not from the tree: the tree is left where it is, so its selection is NOT this file's folder.
ctrl p; sleep 2; txt "sym_sub.py"; sleep 2; key enter; sleep 4; park
CFFROWS=$(palrows "File: Copy This File's Folder" cff-palette)
if [ -z "$CFFROWS" ]; then
  resn COPY-FILE-FOLDER "sym_sub.py open by quick open, palette File: Copy This File's Folder, pasted into a new tab: the clipboard holds the folder the open file sits in" "the palette wrote no line for the query 'File: Copy This File': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about what landed on the clipboard was measured"
elif [ "$CFFROWS" = 0 ]; then
  resn COPY-FILE-FOLDER "sym_sub.py open by quick open, palette File: Copy This File's Folder, pasted into a new tab: the clipboard holds the folder the open file sits in" "this build carries no palette command 'File: Copy This File's Folder': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about what landed on the clipboard was measured"
else
palcmd "File: Copy This File's Folder"; sleep 2
FTO=$(texts cfolder-toast); FTO1=$(printf '%s' "$FTO" | tr '\n' '|')
scratch; paste_read cfolder
FOLDT=$(texts cfolder | head -1)
FF_R=0; [ -n "$(texts cfolder)" ] && FF_R=1
FF_A=0; [ -n "$FOLDT" ] && case "$FOLDT" in */kpproj/sub) FF_A=1;; esac
FF_B=0; case "$FOLDT" in *sym_sub.py*) : ;; *) FF_B=1;; esac
FFWHY=$(first_failure \
  "the pasted tab could not be read, so what landed on the clipboard is unknown" "$FF_R" \
  "the clipboard does not hold the open file's folder: '${FOLDT:-nothing}' does not end at /kpproj/sub - a build that answers the tree's selected folder gives /kpproj and lands here" "$FF_A" \
  "the clipboard holds a file name, so this is Copy Path and not the folder: '${FOLDT:-nothing}'" "$FF_B")
if [ -z "$FFWHY" ]; then
  res COPY-FILE-FOLDER "sym_a.py open, palette File: Copy This File's Folder, pasted into a new tab: the clipboard holds the folder the open file sits in ('$FOLDT', no file name in it) and the toast repeats it" 1 "toast nodes '$FTO1'; the pasted tab's text nodes are in cfolder.xml"
else
  resn COPY-FILE-FOLDER "sym_a.py open, palette File: Copy This File's Folder, pasted into a new tab" "$FFWHY"
fi
fi

# COPY-FILE-STEM: File: Copy This File's Name Without Extension is the name with the extension removed, exactly.
tree_pick sym_a.py 8 >/dev/null 2>&1; sleep 3; park
CSROWS=$(palrows "File: Copy This File's Name Without Extension" cstem-palette)
if [ -z "$CSROWS" ]; then
  resn COPY-FILE-STEM "sym_a.py open, palette File: Copy This File's Name Without Extension, pasted into a new tab: the clipboard holds exactly 'sym_a'" "the palette wrote no line for the query 'File: Copy This File': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about what landed on the clipboard was measured"
elif [ "$CSROWS" = 0 ]; then
  resn COPY-FILE-STEM "sym_a.py open, palette File: Copy This File's Name Without Extension, pasted into a new tab: the clipboard holds exactly 'sym_a'" "this build carries no palette command 'File: Copy This File's Name Without Extension': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about what landed on the clipboard was measured"
else
palcmd "File: Copy This File's Name Without Extension"; sleep 2
STO=$(texts cstem-toast); STO1=$(printf '%s' "$STO" | tr '\n' '|')
scratch; paste_read cstem
STEM=$(texts cstem | head -1)
FS_R=0; [ -n "$(texts cstem)" ] && FS_R=1
FS_A=0; [ "$STEM" = sym_a ] && FS_A=1
FSWHY=$(first_failure \
  "the pasted tab could not be read, so what landed on the clipboard is unknown" "$FS_R" \
  "the clipboard holds '${STEM:-nothing}' and not sym_a - the extension was not removed or the name is not the file's" "$FS_A")
if [ -z "$FSWHY" ]; then
  res COPY-FILE-STEM "sym_a.py open, palette File: Copy This File's Name Without Extension, pasted into a new tab: the clipboard holds exactly 'sym_a'" 1 "toast nodes '$STO1'; the pasted tab's text nodes are in cstem.xml"
else
  resn COPY-FILE-STEM "sym_a.py open, palette File: Copy This File's Name Without Extension, pasted into a new tab" "$FSWHY"
fi
fi

# COPY-FILE-STEM-CTL: an untitled tab has no name, so the command refuses and the clipboard keeps what the row above
# put there. The control is that leftover value: a refusal that also cleared the clipboard fails here.
scratch
CSCTLROWS=$(palrows "File: Copy This File's Name Without Extension" cstemctl-palette)
if [ -z "$CSCTLROWS" ]; then
  resn COPY-FILE-STEM-CTL "untitled tab, same command: it refuses and the clipboard keeps the value the row above put there" "the palette wrote no line for the query 'File: Copy This File': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the refusal was measured"
elif [ "$CSCTLROWS" = 0 ]; then
  resn COPY-FILE-STEM-CTL "untitled tab, same command: it refuses and the clipboard keeps the value the row above put there" "this build carries no palette command 'File: Copy This File's Name Without Extension': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the refusal was measured"
else
palcmd "File: Copy This File's Name Without Extension"; sleep 2
STC=$(texts cstemctl-toast); STC1=$(printf '%s' "$STC" | tr '\n' '|')
REF=$(printf '%s\n' "$STC" | grep -c 'This tab has no name')
scratch; paste_read cstemctl
KEPT=$(texts cstemctl | head -1)
FC_R=0; [ -n "$(texts cstemctl)" ] && FC_R=1
FC_A=0; [ "$REF" -ge 1 ] && FC_A=1
FC_B=0; [ "$KEPT" = sym_a ] && FC_B=1
FCWHY=$(first_failure \
  "the pasted tab could not be read, so whether the clipboard changed is unknown" "$FC_R" \
  "the command did not refuse on an untitled tab: no toast saying This tab has no name (toast nodes '$STC1')" "$FC_A" \
  "the clipboard holds '${KEPT:-nothing}': either the refusal changed it, or the row above left nothing on it and this control measured nothing" "$FC_B")
if [ -z "$FCWHY" ]; then
  res COPY-FILE-STEM-CTL "untitled tab, same command: it refuses with This tab has no name and the clipboard still holds 'sym_a' from the row above" 1 "toast nodes '$STC1'; the pasted tab's text nodes are in cstemctl.xml"
else
  resn COPY-FILE-STEM-CTL "untitled tab, same command" "$FCWHY"
fi
fi

# SELECT-WHOLE-LINES: Edit: Select Whole Lines grows a caret or a partial selection to whole lines. Read through the
# clipboard: the caret is put three characters into the first line of sym_a.py, the command runs, and the copy has to
# carry the WHOLE line - 'class Alpha:' - not the fragment after the caret.
tree_pick sym_a.py 8 >/dev/null 2>&1; sleep 3; park
$ADB shell input keycombination $CTRL $(keycode_of home); sleep 1                 # Ctrl+Home: line 1, column 0
key dpad_right; key dpad_right; key dpad_right; sleep 1            # three characters in
S0=$(caretpos wl0)
WLROWS=$(palrows "Edit: Select Whole Lines" wlines-palette)
if [ -z "$WLROWS" ]; then
  resn SELECT-WHOLE-LINES "caret three characters into the first line of sym_a.py, palette Edit: Select Whole Lines, then Ctrl+C and paste: the clipboard holds the whole line 'class Alpha:'" "the palette wrote no line for the query 'Edit: Select Whole Lines': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about what the selection covered was measured"
elif [ "$WLROWS" = 0 ]; then
  resn SELECT-WHOLE-LINES "caret three characters into the first line of sym_a.py, palette Edit: Select Whole Lines, then Ctrl+C and paste: the clipboard holds the whole line 'class Alpha:'" "this build carries no palette command 'Edit: Select Whole Lines': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about what the selection covered was measured"
else
palcmd "Edit: Select Whole Lines"; sleep 2
ctrl c; sleep 1
scratch; paste_read wlines
WLINE=$(texts wlines | head -1)
WL_R=0; [ -n "$(texts wlines)" ] && WL_R=1
WL_A=0; [ "$WLINE" = 'class Alpha:' ] && WL_A=1
WLWHY=$(first_failure \
  "the pasted tab could not be read, so what was selected is unknown" "$WL_R" \
  "the copy holds '${WLINE:-nothing}' and not the whole first line 'class Alpha:' - the selection did not grow to the line" "$WL_A")
if [ -z "$WLWHY" ]; then
  res SELECT-WHOLE-LINES "caret three characters into the first line of sym_a.py, palette Edit: Select Whole Lines, then Ctrl+C and paste: the clipboard holds the whole line 'class Alpha:'" 1 "status before the command '$S0'; the pasted tab's text nodes are in wlines.xml"
else
  resn SELECT-WHOLE-LINES "caret three characters into the first line of sym_a.py, palette Edit: Select Whole Lines, then Ctrl+C and paste" "$WLWHY"
fi
fi

# JSON-UNWRAP: Edit: Unwrap a JSON Array into Lines turns a selected array of strings into one item per line. Typed into
# a scratch tab, so the row owns the text it reads.
# THE FIXTURE IS ON DISK, NOT TYPED. `input text` rewrites spaces to %s and drops apostrophes, so a typed array is a
# reading of the typer as much as of the command; json_src.txt line 1 carries the array of strings.
ctrl p; sleep 2; txt "json_src.txt"; sleep 2; key enter; sleep 4; park
$ADB shell input keycombination $CTRL $(keycode_of home); sleep 1                  # Ctrl+Home: line 1
$ADB shell input keycombination $SHIFT $(keycode_of end); sleep 1                 # Shift+End: the array of strings
JUROWS=$(palrows "Edit: Unwrap a JSON Array into Lines" junwrap-palette)
if [ -z "$JUROWS" ]; then
  resn JSON-UNWRAP "an array of two strings in a scratch tab and selected, palette Edit: Unwrap a JSON Array into Lines: the editor holds one item per line and no brackets" "the palette wrote no line for the query 'Edit: Unwrap a JSON Array into Lines': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the unwrap was measured"
elif [ "$JUROWS" = 0 ]; then
  resn JSON-UNWRAP "an array of two strings in a scratch tab and selected, palette Edit: Unwrap a JSON Array into Lines: the editor holds one item per line and no brackets" "this build carries no palette command 'Edit: Unwrap a JSON Array into Lines': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the unwrap was measured"
else
palcmd "Edit: Unwrap a JSON Array into Lines"; sleep 2
JTO=$(texts jtoast); JTO1=$(printf '%s' "$JTO" | tr '\n' '|')
texts junwrap >/dev/null 2>&1
J1=$(texts junwrap | grep -cxF -- 'alpha'); J2=$(texts junwrap | grep -cxF -- 'beta')
JB=$(texts junwrap | grep -c '\[')
JU_R=0; [ -n "$(texts junwrap)" ] && JU_R=1
JU_A=0; [ "$J1" -eq 1 ] && [ "$J2" -eq 1 ] && JU_A=1
JU_B=0; [ "$JB" -eq 0 ] && JU_B=1
JUWHY=$(first_failure \
  "the editor could not be read, so what the command did is unknown" "$JU_R" \
  "the two items are not on lines of their own (alpha=$J1, beta=$J2, each expected 1)" "$JU_A" \
  "the array's brackets are still there ($JB node(s) carrying one), so the text was not unwrapped" "$JU_B")
if [ -z "$JUWHY" ]; then
  res JSON-UNWRAP "an array of two strings typed into a scratch tab and selected, palette Edit: Unwrap a JSON Array into Lines: the editor holds one item per line and no brackets" 1 "toast nodes '$JTO1'; the editor's text nodes are in junwrap.xml"
else
  resn JSON-UNWRAP "an array of two strings typed into a scratch tab and selected, palette Edit: Unwrap a JSON Array into Lines" "$JUWHY"
fi
fi

# JSON-UNWRAP-CTL: an array of NUMBERS is refused rather than half-converted, and the text is left alone. The command is
# strict on purpose: it is the other direction of Wrap the Selected Lines, which only ever writes strings.
ctrl p; sleep 2; txt "json_src.txt"; sleep 2; key enter; sleep 4; park
$ADB shell input keycombination $CTRL $(keycode_of home); sleep 1                  # Ctrl+Home: line 1
key dpad_down; sleep 1                                              # line 2: the array of numbers
$ADB shell input keycombination $SHIFT $(keycode_of end); sleep 1
JUCTLROWS=$(palrows "Edit: Unwrap a JSON Array into Lines" junctl-palette)
if [ -z "$JUCTLROWS" ]; then
  resn JSON-UNWRAP-CTL "an array of two numbers selected, same command: it refuses and the line is left as it was" "the palette wrote no line for the query 'Edit: Unwrap a JSON Array into Lines': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the refusal was measured"
elif [ "$JUCTLROWS" = 0 ]; then
  resn JSON-UNWRAP-CTL "an array of two numbers selected, same command: it refuses and the line is left as it was" "this build carries no palette command 'Edit: Unwrap a JSON Array into Lines': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the refusal was measured"
else
palcmd "Edit: Unwrap a JSON Array into Lines"; sleep 2
JCT=$(texts jctoast); JCT1=$(printf '%s' "$JCT" | tr '\n' '|')
JCREF=$(printf '%s\n' "$JCT" | grep -c 'Not a JSON array of strings')
texts jctl >/dev/null 2>&1
JLEFT=$(texts jctl | grep -c '\[1,2\]')
JC_R=0; [ -n "$(texts jctl)" ] && JC_R=1
JC_A=0; [ "$JCREF" -ge 1 ] && JC_A=1
JC_B=0; [ "$JLEFT" -ge 1 ] && JC_B=1
JCWHY=$(first_failure \
  "the editor could not be read, so whether the text changed is unknown" "$JC_R" \
  "the command did not refuse an array of numbers: no toast saying Not a JSON array of strings (toast nodes '$JCT1')" "$JC_A" \
  "the refusal changed the text anyway: the line [1,2] is gone" "$JC_B")
if [ -z "$JCWHY" ]; then
  res JSON-UNWRAP-CTL "an array of two numbers selected, same command: it refuses with Not a JSON array of strings and the line is left as it was" 1 "toast nodes '$JCT1'; the editor's text nodes are in jctl.xml"
else
  resn JSON-UNWRAP-CTL "an array of two numbers selected, same command" "$JCWHY"
fi
fi

# SEARCH-PATTERN: Search: Find in Files Matching a Pattern... runs the project search narrowed to files whose NAME
# matches a glob. The query comes from the find bar and the glob is asked for. The fixture is two files carrying the same
# token - pat_a.py and pat_b.md - so the row can tell a filter that worked from a search that simply found one file: the
# filtered run must list pat_a.py and NOT pat_b.md. The plain Find in Files afterwards clears the filter, so both must
# appear, which is what proves the first reading came from the filter rather than from a missing file.
tree_pick sym_a.py 8 >/dev/null 2>&1; sleep 3; park
ctrl f; sleep 2; txt "PATPAT"; sleep 1
$ADB shell input keyevent 111; sleep 1                              # Esc: the find bar closes, the query stays
SPROWS=$(palrows "Search: Find in Files Matching a Pattern..." sp-palette)
if [ -z "$SPROWS" ]; then
  resn SEARCH-PATTERN "PATPAT in the find bar, palette Search: Find in Files Matching a Pattern with the glob *.py: the list carries pat_a.py and no pat_b.md, and plain Find in Files afterwards lists both" "the palette wrote no line for the query 'Search: Find in Files Matching a Pattern': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the filter was measured"
elif [ "$SPROWS" = 0 ]; then
  resn SEARCH-PATTERN "PATPAT in the find bar, palette Search: Find in Files Matching a Pattern with the glob *.py: the list carries pat_a.py and no pat_b.md, and plain Find in Files afterwards lists both" "this build carries no palette command 'Search: Find in Files Matching a Pattern': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the filter was measured"
else
palcmd "Search: Find in Files Matching a Pattern..."; sleep 2
texts sprompt >/dev/null 2>&1
SPHEAD=$(texts sprompt | grep -ci 'file name pattern')
txt "*.py"; sleep 1; key enter; sleep 6
texts sfiltered >/dev/null 2>&1
SPY=$(texts sfiltered | grep -c 'pat_a.py'); SMD=$(texts sfiltered | grep -c 'pat_b.md')
palcmd "Search: Find in Files"; sleep 6
texts sunfiltered >/dev/null 2>&1
APY=$(texts sunfiltered | grep -c 'pat_a.py'); AMD=$(texts sunfiltered | grep -c 'pat_b.md')
SP_R=0; [ -n "$(texts sfiltered)" ] && SP_R=1
# THE LIST TOTAL, NOT ONLY THE NAMES. "pat_b.md is not on screen" and "pat_b.md is on the next page" are different
# facts, and a filtered run that carried fewer results in total is the reading that tells them apart. If the palette
# does not say how many it carries, the row abstains rather than reading a page as the whole list.
TOTF=$(texts sfiltered | grep -o -m1 -E '[0-9]+ result' | grep -o -E '[0-9]+' | head -1)
TOTU=$(texts sunfiltered | grep -o -m1 -E '[0-9]+ result' | grep -o -E '[0-9]+' | head -1)
SP_T=0; [ -n "$TOTF" ] && SP_T=1
SP_A=0; [ "$SPHEAD" -ge 1 ] && SP_A=1
SP_B=0; [ "$SPY" -ge 1 ] && { [ "$SMD" -eq 0 ] || { [ -n "$TOTF" ] && [ -n "$TOTU" ] && [ "$TOTF" -lt "$TOTU" ]; }; } && SP_B=1
SP_C=0; [ "$APY" -ge 1 ] && [ "$AMD" -ge 1 ] && SP_C=1
SPWHY=$(first_failure \
  "the search palette could not be read, so what the filter listed is unknown" "$SP_R" \
  "the palette did not say how many results it carries, so a file that is off the page cannot be told from a file the filter dropped" "$SP_T" \
  "the command never asked for a file name pattern: no prompt heading carrying those words" "$SP_A" \
  "with the glob *.py the list shows pat_a.py=$SPY and pat_b.md=$SMD: a .md file that carries the token is still listed" "$SP_B" \
  "plain Find in Files lists pat_a.py=$APY and pat_b.md=$AMD: the second file is missing from the project, so the filtered reading proves nothing" "$SP_C")
if [ -z "$SPWHY" ]; then
  res SEARCH-PATTERN "PATPAT in the find bar, Search: Find in Files Matching a Pattern with the glob *.py: the list carries pat_a.py and no pat_b.md, and plain Find in Files afterwards lists both" 1 "filtered: pat_a.py=$SPY pat_b.md=$SMD total=${TOTF:-unread}; unfiltered: pat_a.py=$APY pat_b.md=$AMD total=${TOTU:-unread}; the two palettes' text nodes are in sfiltered.xml and sunfiltered.xml"
else
  resn SEARCH-PATTERN "PATPAT in the find bar, Search: Find in Files Matching a Pattern with the glob *.py" "$SPWHY"
fi
fi

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null

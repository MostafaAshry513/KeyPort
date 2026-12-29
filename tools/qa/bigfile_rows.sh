#!/usr/bin/env bash
# LARGE FILES AND ENCODING, MEASURED FROM WHAT THE APP RENDERS RATHER THAN FROM WHAT IT LOGS.
#
# WHY THE SHAPE CHANGED. Run 49102343422's dump showed the app already publishes the cap, the size and the refusal on the status
# line ("read-only, first 1 of 14 MB") and the tab strip already names the file it put back. A row that waits for a log id measures
# the product's logging; a row that reads what the app renders measures the product. So the five ids are hardening - recorded when
# present, never a gate - and every row below stands on evidence the product emits today and that changes when the product breaks.
#
# THE PRICE, ON THE RECORD: a rendered string is wording-dependent where an id is not. Every row records the exact string it parsed
# and the values it took from it in paths.txt, and a wording change REDS the row - it is never NO-SIGNAL, because a changed string
# is a change in what the app says.
#
# Six rows:
#   BIG-CAP        a file over the cap opens as a capped preview, the status line states how much it loaded against the file's size
#                  and that the view is read-only, and the file's bytes are untouched
#   BIG-SCROLL     a line far past the first screen of an UNDER-CAP document is reached by keyboard, is drawn, and the status line
#                  reports the caret at that line - the old row asked for a line the capped view cannot hold
#   BIG-NO-EDIT    the capped preview refuses an edit after the keystroke is proven to have reached the editor, while the same
#                  keystroke modifies an editable document (the control that separates "refused" from "keys never work")
#   ENC-ROUNDTRIP  a CRLF+BOM file edited by one character and saved is byte-exact except for that character: BOM still first,
#                  every CRLF still there - "save unchanged, hash unchanged" could not fail, so the edit makes the save visible
#   EXTERNAL-CHANGE  a save notices the file changed outside the app and names the two readings it compared
#   BIG-CAP-GOTO   a go-to-line past the loaded prefix of a capped preview states that the line is past what it loaded,
#                  or it is a red - the coercion at MainActivity.kt:3029-3031 lands on the last loaded line in silence
#
# Usage: bigfile_rows.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/skipaf.inc.sh"   # skipaf(): the app's all-files prompt, dismissed and read back
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-bigfile-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"    # the ledger file exists before the provenance stamp appends to it
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
. "$HERE/lib/provenance.inc.sh"

# resn IS NOT IN THIS LIST: it is defined below in this script (see the note in persist_rows.sh, same failure at 12:41).
for _fn in dump row_flatten res stamp_provenance; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so a lib was not sourced" >&2; exit 3; }
done
stamp_provenance
# THE HEADER GOES AFTER THE STAMP. Written first, the stamp landed between the separator row and the first data row, which ends
# the markdown table and orphans every row below it (the merge's line parser still found them, which is why nothing went red).
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

CTRL=113; SHIFT=59; ENTER=66; DOWN=20
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$HERE/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; back) set -- 4 ;; esac; adb shell input keyevent "$1"; }
# THE CHORD'S FINAL KEY IS A NAME, NOT A CODE. This file used to pass its argument straight to keycombination, so
# `ctrl p` sent Ctrl+P and `ctrl p` pressed NOTHING - the same helper speaking two contracts, one of them silent, which
# is what lib/screen.inc.sh's ctrl speaks instead: a name, resolved through the one map in lib/keycodes.inc.sh. The 40
# call sites in the thirteen files that did this were converted with a table showing each old code and its new name
# resolving to the same number. A name this map cannot resolve is a refusal that says so, never a no-op.
ctrl() {
  local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$k"
}
cshift() {
  local k; k=$(keycode_of "$1") || { echo "harness: cshift() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$SHIFT" "$k"
}
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
dev_now() { adb shell date +%s 2>/dev/null | tr -d '\r'; }
dev_sha() { adb shell "sha256sum '$1' 2>/dev/null" | tr -d '\r' | awk '{print $1}'; }
dev_size() { adb shell "stat -c %s '$1' 2>/dev/null" | tr -d '\r'; }
# THE FILE'S OWN STAMP, for the one claim a log line cannot make: that the write happened. -c %Y is seconds, and a save inside
# the same second would read as no movement, which is why the sentence drops to the log-only claim rather than failing.
dev_mtime() { adb shell "stat -c %Y '$1' 2>/dev/null" | tr -d '\r'; }
# THE CAPTURE IS CUMULATIVE AND adb logcat -c DOES NOT TRUNCATE IT. The file is opened once and every row appends to it, so a bare
# `grep -m1 id=X` reads the FIRST match in the whole run. Every read below is scoped to a mark taken immediately before the action
# it judges.
mark_log() { wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '; }
ev_since() { # mark, id : the first line after the mark carrying id=<id>
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 "id=$2" | tr -d '\r'; }
ev_last_since() { # mark, id : the LAST line after the mark carrying id=<id>
  # FOR AN EVENT THAT FIRES REPEATEDLY AND WHOSE EARLIER LINES ARE STILL CORRECT-BUT-STALE.
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep "id=$2" | tail -1 | tr -d '\r'; }
count_since() { # mark, id : how many lines after the mark carry id=<id>
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c "id=$2"; }
grep_since() { # mark, regex : the first line after the mark matching the regex
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 -E "$2" | tr -d '\r'; }
ev_field() { # line, field : the value of key=value in that line
  printf '%s' "$1" | tr ' ' '\n' | sed -n "s/^$2=//p" | head -1; }
id_note() { # mark, id : hardening - the event, recorded when present and never a gate
  local l; l=$(ev_since "$1" "$2"); [ -z "$l" ] || printf '; id=%s %s' "$2" "$(printf '%s' "$l" | cut -c1-120)"; }

ROWS=(BIG-CAP BIG-SCROLL BIG-NO-EDIT ENC-ROUNDTRIP EXTERNAL-CHANGE BIG-CAP-GOTO SAVE-OWN-WRITE)
COVERAGE=green
# KEYED BY ROW ID, NOT BY POSITION: a caption addressed by index is a caption that can describe another row's feature after a
# reordering, which is how run 49090027599's TERM-NEWROOT green came to print TERM-CONTINUES's sentence.
declare -A FEAT=(
 ['BIG-CAP']='a file larger than the cap opens as a capped preview, the app states how much it loaded against the file size and that the view is read-only, and the file on disk is not rewritten by opening it'
 ['BIG-SCROLL']='a line far past the first screen of a document under the cap can be reached by keyboard, is drawn, and the app status line reports the caret at that line'
 ['BIG-NO-EDIT']='a capped preview refuses an edit after the keystroke is proven to have reached the editor, the tab gains no modified marker and the bytes are unchanged, while the same keystroke modifies an editable document'
 ['ENC-ROUNDTRIP']='a CRLF+BOM file edited by one character and saved is byte-exact except for that character - the BOM is still first and every CRLF is still there'
 ['EXTERNAL-CHANGE']='a save notices that the file changed outside the app and names the two readings it compared - the length it recorded against the length it found when the file grew, the window hash it held against the one it read when the file changed in place - allows the save when nothing changed at all, and writes an edit that was made in the buffer'
 ['BIG-CAP-GOTO']='a go-to-line request past the loaded prefix of a capped preview states that the line is past what the app loaded, rather than moving the caret to the last loaded line in silence'
 ['SAVE-OWN-WRITE']='a second save of a file the app itself wrote is allowed rather than refused as changed on disk, and the record the save compares carries the length the file actually has on disk'
)
caption_selftest() {
  local r k bad=0
  for r in "${ROWS[@]}"; do [ -n "${FEAT[$r]:-}" ] || { printf 'FATAL: row %s has no caption of its own\n' "$r" >&2; bad=1; }; done
  for k in "${!FEAT[@]}"; do case " ${ROWS[*]} " in *" $k "*) ;; *) printf 'FATAL: caption %s belongs to no row\n' "$k" >&2; bad=1 ;; esac; done
  [ "$bad" = 0 ] || exit 3
}
caption_audit() {
  local r bad=0; : > "$OUT/caption-audit.txt"
  for r in "${ROWS[@]}"; do
    grep -F -- "| $r | ${FEAT[$r]} |" "$OUT/results.md" >/dev/null 2>&1 || { printf 'caption audit: row %s was not emitted with its own caption\n' "$r" >> "$OUT/caption-audit.txt"; bad=1; }
  done
  [ "$bad" = 0 ] && printf 'caption audit: every row was emitted with its own sentence\n' >> "$OUT/caption-audit.txt"
  return 0
}
caption_selftest
# THE FILES THIS SCRIPT WRITES. row_evidence_missing checks these and only these, so a cell may name a device path or a prose file
# without claiming this run wrote it, while a declared dump that is missing still reds the row.
# THE SET A CELL MAY STAND ON, which is every dump this script can name in evidence - not every file it writes (the stopped-*.png and
# waiting-*.png frames are diagnostics nothing cites). A cell that names a file outside this list is prose and is not checked.
ROW_OUTPUTS="results.md paths.txt stop.txt caption-audit.txt opened-big.xml opened-scroll.xml scrolled.xml scrolled1.xml scrolled2.xml scrolled3.xml preenter.xml postenter.xml afterime.xml goline2.xml preime.xml postime.xml opened-noedit.xml afterkey.xml afn.xml opened-ctrl.xml ctrl-key.xml opened-crlf.xml typed-crlf.xml saved-crlf.xml before.bin after.bin gotoline.xml pal-opened-big.xml pal-opened-scroll.xml pal-opened-noedit.xml pal-opened-crlf.xml af.xml af2.xml picker-open.xml picker-doc.xml picker-folder.xml picker-use.xml picker-confirm.xml picker-allow.xml opened-big-goto.xml capgoto-bar.xml capgoto-pre.xml capgoto-post.xml capgoto-afterime.xml"
STAGE=0
# A ROW ID IS WRITTEN ONCE: the same guard persist_rows.sh carries, so a row recorded out of order can never be emitted twice.
WROTE=" "
mark_written() { WROTE="$WROTE$1 "; }
written() { case "$WROTE" in *" $1 "*) return 0 ;; esac; return 1; }
# A BLOCKED ROW WRITES ITS ROW AND THE SCRIPT CARRIES ON. Run 49112533874 wrote 2 rows of 4 because a NO-SIGNAL row ended the
# script: BIG-NO-EDIT and ENC-ROUNDTRIP never ran, and the coverage they would have measured was lost to one row's missing dump.
# Every row establishes its own precondition from nothing (own alive check, own open with its own proof, own mark), so a block in
# one row is not a reason to lose the rows behind it.
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal}
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee -a "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why"; fi
  CONTINUED_FROM="$1"
  return 0; }
# ONLY A HARD ABORT ENDS THE SCRIPT: the device is gone, or nothing on it can be read at all. It says so in paths.txt and stop.txt,
# and it writes every row it never reached, so a hard abort can never look like a short ledger with no explanation.
aborted() { local row=$1 why=$2 i
  ABORTED=$row
  printf 'Aborted at %s: %s\n' "$row" "$why" | tee -a "$OUT/stop.txt"
  { printf 'aborted=%s %s\n' "$row" "$why"; } >> "$OUT/paths.txt"
  resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "hard abort at $row: $why"
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do
    written "${ROWS[$i]}" && continue
    resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the script aborted at $row: $why"
  done
  return 1; }
# ROWS REACHED IS COUNTED AT THE ROW'S ENTRY, BEFORE IT MEASURES ANYTHING, so a row that is entered and never writes is visible as
# reached > written instead of disappearing into the population check.
ROWS_REACHED=0
ABORTED=""
enter_row() { STAGE=$1; ROWS_REACHED=$((ROWS_REACHED + 1)); printf 'row_entered=%s\n' "${ROWS[$1]}" >> "$OUT/paths.txt"
  # THE DEVICE GOING AWAY IS THE ONE HARD ABORT A ROW ENTRY CAN SEE, and it is the only thing here that stops the script.
  adb get-state >/dev/null 2>&1 && return 0
  aborted "${ROWS[$1]}" "adb get-state failed at this row's entry: the device is gone"
  return 1; }
# A ROW THAT CANNOT MEASURE BECAUSE THE PRODUCT HAS NOT SPOKEN YET IS NOT A SESSION THAT ENDED. blocked() still ends the session:
# a missing dump, a dead device, an open that did not happen or a picker that did not land is every row's problem, not one row's.
# waiting() records the row as NO-SIGNAL with its reason and returns 0, so the next row runs - and the next row establishes its own
# precondition from nothing (own alive check, own open with its own proof, own mark).
CONTINUED_FROM=""
waiting() { frame "waiting-${1}"; local why="$2"
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Waiting at %s (nosignal): %s\n' "$1" "$why" | tee -a "$OUT/stop.txt"
  # A ROW THAT WAITS AFTER AN EARLIER WAIT SAYS SO TOO: only the res emitters appended the note, so in run 49102343422 every row
  # in both ledgers waited and no cell could carry it. CONTINUED_FROM still holds the earlier stage here - it is replaced below.
  resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why$(cont_note)"
  CONTINUED_FROM="$1"
  return 0; }
# A ROW THAT RUNS AFTER A WAITED ONE SAYS SO: without the note a later PASS reads as if the session ran straight through.
cont_note() { [ -z "$CONTINUED_FROM" ] || printf ' (continued past the block at %s)' "$CONTINUED_FROM"; }
blocked_all() { local why=$1 i
  ABORTED=pre-rows
  frame "stopped-pre"; printf 'Stopped before the rows (nosignal): %s\n' "$why" | tee -a "$OUT/stop.txt"
  { printf 'aborted=pre-rows %s\n' "$why"; } >> "$OUT/paths.txt"
  for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: $why"; done
  return 1; }
resn() { local r=MANUAL
  if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; mark_written "$1"; row_window_close; }

PROBE_WHY=""
probe() { local name=$1 i=0
  PROBE_WHY=""
  while [ "$i" -lt 3 ]; do i=$((i+1)); if _fresh_dump "$name"; then return 0; fi; PROBE_WHY="${_FRESH_DUMP_WHY:-no reason recorded}"; sleep 1; done
  return 1; }
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
control_tap() { local name=$1 label=$2 xy
  probe "$name" || return 2
  xy=$(python3 - "$OUT/$name.xml" "$label" <<'PYC'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = (re.search(' text="([^"]*)"', n) or [None, ''])[1]
    d = (re.search('content-desc="([^"]*)"', n) or [None, ''])[1]
    if sys.argv[2] not in (t, d):
        continue
    b = (re.search('bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n) or None)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    print('%d %d' % ((x1 + x2) // 2, (y1 + y2) // 2)); raise SystemExit(0)
raise SystemExit(1)
PYC
)
  [ -n "$xy" ] || return 1
  adb shell input tap $xy; sleep 1.5; return 0
}

# ---- WHAT THE APP RENDERS, READ FROM THE DUMP -----------------------------------------------------------------------------
# THE STATUS LINE IS THE WITNESS, AND IT IS A STRING. status_line() returns the TextView that carries " Ln <n>, Col <n>"; the
# fields are parsed from that exact string and recorded verbatim, so a wording change reds the row instead of passing silently.
# The app composes the encoding field as charset + (" BOM" if bom) + two spaces + the line ending (EncodingTools.kt:164-166), so a
# CRLF+BOM file reads "UTF-8 BOM  CRLF" and a plain one "UTF-8  LF".
status_line() { # dump name : the status line text, unescaped
  python3 - "$OUT/$1.xml" <<'PYT'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(' text="([^"]*)"', n)
    t = html.unescape(t.group(1)) if t else ''
    if ' Ln ' in t and 'Col ' in t:
        print(t); raise SystemExit(0)
PYT
}
status_fields() { # status line : key=value lines for the fields a row judges
  python3 -c '
import sys, re
s = sys.argv[1]
def g(p):
    m = re.search(p, s); return m.group(1) if m else ""
print("readonly=" + ("yes" if "read-only" in s else "no"))
print("loaded=" + g(r"read-only, first (\d+) of"))
print("size=" + g(r"of (\d+) MB"))
print("ln=" + g(r"Ln (\d+),"))
print("col=" + g(r"Col (\d+)"))
print("eol=" + g(r"\b(CRLF|LF)\b"))
print("bom=" + ("yes" if re.search(r"UTF-8 BOM", s) else "no"))
print("mixed=" + ("yes" if "(mixed)" in s else "no"))
' "$1"
}
sfield() { # status fields, key : the value
  printf '%s\n' "$1" | sed -n "s/^$2=//p" | head -1
}
# WHICH FILE IS OPEN IS THE TAB, AND THE TAB'S NAME LIVES IN ITS CONTENT-DESC: "Close tab <name>".
# IS THE GOTO PROMPT UP? Its field is labelled "Go to line: " and its affordance "(Enter go)", so a dump says which state the screen
# was in - a prompt that is still up means the Enter never submitted, and a prompt that is gone with no status line means something
# else closed it. The two readings decide whether a missing jump is the harness or the app.
goto_prompt_present() { grep -q -e 'Go to line' -e '(Enter go)' "$OUT/$1.xml" 2>/dev/null; }
# THE FIELD'S OWN TEXT AND FOCUS: the goto input draws its caret as a block and its hint as "(Enter go)", so the node that carries
# either is the field, and its text says whether the typed number landed there.
# THE TYPED NUMBER IS ITS OWN NODE. Run 49112533874's pre-submit dump carried text="400" beside the caret-and-hint node
# text="█   (Enter go)", and a reader that only knew the hint node reported an empty field for a field that held the number.
# THE TYPED NUMBER IS ITS OWN NODE, ON THE HINT'S ROW. Run 49112533874's pre-submit dump carried text="400" beside the
# caret-and-hint node text="█   (Enter go)". A first-match over the whole dump would take a gutter number or a counter before it
# ever reached the field, so the value node is the digit-only node whose row matches the hint's and which sits to its left.
field_node() { # dump : the goto field's value, its focused state, and the hint node
  python3 - "$OUT/$1.xml" <<'PYF'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
def bounds(n):
    m = re.search('bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    return tuple(int(g) for g in m.groups()) if m else None
nodes = []
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(' text="([^"]*)"', n)
    f = re.search(' focused="([^"]*)"', n)
    nodes.append((html.unescape(t.group(1)) if t else '', f.group(1) if f else '?', bounds(n)))
hint = [n for n in nodes if ('\u2588' in n[0]) or ('Enter go' in n[0])]
val, foc = ('', '?')
if hint:
    ht, hf, hb = hint[0]
    foc = hf
    if hb:
        row = [n for n in nodes if n[0].strip().isdigit() and n[2]
               and abs(n[2][1] - hb[1]) <= 8 and n[2][2] <= hb[0]]
        if row:
            val = row[-1][0].strip()
print('\t'.join([val, foc, hint[0][0] if hint else '']))
PYF
}
field_text() { field_node "$1" | cut -f1; }
field_focused() { field_node "$1" | cut -f2; }
field_hint() { field_node "$1" | cut -f3; }
# WAS THE SOFT KEYBOARD UP? A keyboard over the bottom of the app is the most likely reason a status line that was there before is
# missing at dump time, so both dumps record it and the row can say which.
ime_state() { local o; o=$(adb shell dumpsys input_method 2>/dev/null | tr -d '\r'); printf 'shown=%s served=%s' \
  "$(printf '%s' "$o" | grep -o 'mInputShown=[a-z]*' | head -1 | cut -d= -f2)" \
  "$(printf '%s' "$o" | grep -o 'mServedView=[^ ]*' | head -1 | cut -d= -f2 | sed 's/.*\///')"; }
# WHAT THE APP ITSELF SAW OF THE KEYSTROKES. The digits arrive by the unicodeChar arm, not by the ENTER arm, and barKey's ENTER arm
# closes the prompt and calls goFocus(FOCUS.EDITOR) before it looks at the number - so a closed prompt with no jump says nothing about
# where the digits went. dispatchKeyEvent logs every key it receives with its focus (MainActivity.kt:1960); the window after this
# row's own mark is the only honest place to read it, and the row writes which of QA's three cases it saw.
key_window() { # mark : code:action:focus for every key the app logged after the mark
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'dpad-key code=' | tr -d '\r' \
    | sed -E 's/.*dpad-key code=([0-9-]+) action=([0-9]+) focus=([A-Za-z]+).*/\1:\2:\3/' | paste -sd, -; }
key_digits() { # mark : how many digit key-downs (0..9 = codes 7..16) the app logged
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'dpad-key code=' | tr -d '\r' \
    | grep -cE 'dpad-key code=(7|8|9|10|11|12|13|14|15|16) action=0'; }
key_digit_goto() { # mark : digit key-downs the app logged while focus was on the go-to bar
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'dpad-key code=' | tr -d '\r' \
    | grep -E 'dpad-key code=(7|8|9|10|11|12|13|14|15|16) action=0' | grep -c 'focus=GOTO'; }
# THE DOCUMENT'S LINE COUNT, FROM THE APP'S OWN DRAW: KpEditor logs perf: drawmarks lines=<text.lineCount> on every draw, so the last
# one before the submit is the editor's lineCount at that moment. Recorded beside Ln so a clamped target can be told from a lost one
# without a reader having to assume the range.
last_line_count() { grep -o 'perf: drawmarks lines=[0-9]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | cut -d= -f2; }
ime_shown() { adb shell dumpsys input_method 2>/dev/null | grep -o 'mInputShown=[a-z]*' | head -1 | cut -d= -f2; }
key_enter() { # mark : how many ENTER key-downs (code 66) the app logged
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'dpad-key code=' | tr -d '\r' \
    | grep -c 'dpad-key code=66 action=0'; }
# THE VERDICT IS THE KEYS', NOT THE KEYBOARD'S. QA's three cases, in the row's own words.
goto_cause_cell() {
  case "$KCAUSE" in
    jumped)   printf 'the caret moved to the target with the number in the app own goto field (keys seen: %s)' "${KEYW:-none}" ;;
    ours)     printf 'the app logged no digit key line in this window and its goto field did not hold the number (keys seen: %s, field %s), so the keystrokes never reached it - the harness, not the app' "${KEYW:-none}" "'${PRE_FIELD:-}'" ;;
    notfocus) printf 'the app logged the digits but not at the go-to bar (keys seen: %s), so this row never got its field focused - the harness, not the app' "${KEYW:-none}" ;;
    noenter)  printf 'the app logged the digits (keys seen: %s) but no ENTER key line, so the submit never reached it - the harness, not the app' "${KEYW:-none}" ;;
    dropped)  printf 'the app logged the digits at the go-to bar (keys seen: %s) and its goto field was empty at the dump, so the digits reached the bar and did not stay in it - a product finding' "${KEYW:-none}" ;;
    lostjump) printf 'the number was in the app own goto field (%s) and the caret never moved: the barKey ENTER arm closes the prompt and loses it - a product finding (keys seen: %s; the IME bridge writes gotoText with no dpad-key line, so a key-less field that holds the number is the bridge path working, not a gap in the log)' "'$PRE_FIELD'" "${KEYW:-none}" ;;
  esac; }
goto_cause_product() { case "$KCAUSE" in dropped|lostjump) return 0 ;; *) return 1 ;; esac; }
goto_stop() { # $1 = the measurement that failed; writes the row and returns 1
  local WHY; WHY=$(goto_cause_cell)
  if goto_cause_product; then blocked scroll "$1: $WHY (paths.txt, logcat-full.txt)" fail
  else waiting scroll "$1: $WHY (paths.txt, logcat-full.txt)"; fi
  return 1; }
# THE MODIFIED MARKER IS A PREFIX ON THE TAB'S TEXT NODE, NOT IN THE CONTENT-DESC. Prints yes, no, or absent when the strip does not
# expose a text node for that tab at all - and an absent node drops the witness rather than failing on it.
tab_modified() {
  python3 - "$OUT/$1.xml" "$2" <<'PYM'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
name = sys.argv[2]
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
seen = False
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(' text="([^"]*)"', n); d = re.search('content-desc="([^"]*)"', n)
    t = html.unescape(t.group(1)) if t else ''
    d = html.unescape(d.group(1)) if d else ''
    # THE MARKED NODE IS NOT NECESSARILY THE FIRST ONE: the tree panel lists a file before the
    # tab strip does, unmarked, so answering at the first match said "no" about a document the
    # app itself was showing as modified. Every node is read, and the marker wins wherever it is.
    if t == '\u25cf ' + name:
        print('yes'); raise SystemExit(0)
    if d == 'Close tab ' + name or t == name:
        seen = True
print('no' if seen else 'absent')
PYM
}
# THE EDITOR'S TEXT IS EXPOSED FOR A NORMAL DOCUMENT AND NOT FOR A CAPPED PREVIEW (verified: the capped dump has no editor node at
# all). A row that needs the buffer of a capped file has to read the status line instead.
editor_text() { # dump name : the CodeEditor node's text, unescaped
  python3 - "$OUT/$1.xml" <<'PYE'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    if 'CodeEditor' not in n:
        continue
    t = re.search(' text="([^"]*)"', n)
    print(html.unescape(t.group(1)) if t else ''); raise SystemExit(0)
PYE
}
buffer_has() { # dump name, string : 0 when some node's text or content-desc holds the string
  python3 - "$OUT/$1.xml" "$2" <<'PYC'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer('<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    for attr in (' text="', 'content-desc="'):
        i = n.find(attr)
        if i < 0:
            continue
        j = n.find('"', i + len(attr))
        if j > i and sys.argv[2] in n[i + len(attr):j]:
            raise SystemExit(0)
raise SystemExit(1)
PYC
}
open_by_name() { # file name, dump name : the app's own local quick open (Ctrl+P), 0 when a dump came back
  # Ctrl+P IS THE QUICK OPEN (Go: Quick Open File, PalMode.FILES - MainActivity.kt:363, :2079). The remote open is Alt+P
  # (PalMode.RFILES, :381, :2103) and is not used here.
  ctrl p; sleep 2
  probe "pal-$2" || return 1
  type_text "$1"; sleep 1.5
  key enter; sleep 4
  probe "$2"
}

run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; exit_trap_add 'kill "$LOGPID" 2>/dev/null || true; caption_audit'   # appended: a plain trap here would take the exit chain out of the path
  anr_suppress "$OUT" setup || true
  local dir=/sdcard/Documents/KpFlow
  local TAG; TAG=$(date -u +%H%M%S)
  local BIG=$dir/big-$TAG.txt
  local SCROLL=$dir/scroll-$TAG.txt
  local CTRLFILE=$dir/ctrl-$TAG.txt
  local CRLF=$dir/crlf-$TAG.txt
  # THE SAVE GUARD'S TWO BASELINES: one copy for the arms that must not change the file's length, one for the arm that must.
  # A tab's baseline is the file as it was when the tab read it, so each arm gets a document whose baseline is its own.
  local EXT1=$dir/ext1-$TAG.txt
  local EXT2=$dir/ext2-$TAG.txt
  # THE ARM THAT PROVES A SAVE WRITES needs a document whose buffer can be edited, so it gets its own copy too.
  local EXT3=$dir/ext3-$TAG.txt
  # SAVE-OWN-WRITE GETS ITS OWN COPY for the same reason: it saves twice, and a document another arm has already rewritten
  # would carry that arm's baseline into this row's first save.
  local EXT4=$dir/ext4-$TAG.txt
  { printf 'tag=%s\nbig=%s\nscroll=%s\nctrl=%s\ncrlf=%s\next1=%s\next2=%s\next3=%s\n' "$TAG" "$BIG" "$SCROLL" "$CTRLFILE" "$CRLF" "$EXT1" "$EXT2" "$EXT3"; } > "$OUT/paths.txt"
  adb shell mkdir -p "$dir" >/dev/null
  # A 14 MB file of numbered lines, with the run's tag on the LAST line: over the 1 MiB cap (LargeFileStrategy.NORMAL_MAX_BYTES,
  # 1L shl 20) so the app must open it as a capped preview.
  adb shell "awk 'BEGIN{for(i=1;i<400000;i++) printf \"line %d %s\\n\", i, \"xxxxxxxxxxxxxxxxxxxxxxxx\"; printf \"SCROLL-$TAG\\n\"}' > '$BIG'" >/dev/null 2>&1
  # THE UNDER-CAP DOCUMENT, AND ITS EDITABLE TWIN, SIZED TO THE DUMP RATHER THAN TO THE CAP. The editor publishes its whole text as ONE
  # accessibility node, and LargeOpen.kt:11-13 says what that costs: "a 2 MB single node is not something the dump tool can walk (it
  # dies in AccessibilityNodeInfoDumper.childNafCheck)". Run 49107999817's 708894-byte fixture opened in NORMAL mode - its status line
  # read "Ln 1, Col 1  UTF-8  LF" with no read-only field - and still published no editor node, so the row's witness never existed.
  # 500 lines of "line <n> " + 24 x's is 16892 bytes, 33.8 bytes a line, and line 400 begins at byte 13458: at 2400x1080/420dpi the
  # first screen holds about 45 lines, so 400 is nine screens down - far past the first window and small enough to be dumped.
  adb shell "awk 'BEGIN{for(i=1;i<=500;i++) printf \"line %d %s\\n\", i, \"xxxxxxxxxxxxxxxxxxxxxxxx\"}' > '$SCROLL'" >/dev/null 2>&1
  adb shell "cp '$SCROLL' '$CTRLFILE'" >/dev/null 2>&1
  adb shell "cp '$SCROLL' '$EXT1'; cp '$SCROLL' '$EXT2'; cp '$SCROLL' '$EXT3'; cp '$SCROLL' '$EXT4'" >/dev/null 2>&1
  printf 'ext4=%s\n' "$EXT4" >> "$OUT/paths.txt"
  # A CRLF file with a BOM: the round trip that keeps the text but not the bytes is exactly what a screen-based row cannot see.
  printf '\xef\xbb\xbfalpha-%s\r\nbeta\r\ngamma\r\n' "$TAG" > "$OUT/crlf.txt"
  adb push "$OUT/crlf.txt" "$CRLF" >/dev/null
  local BIG_SIZE SCROLL_SIZE; BIG_SIZE=$(dev_size "$BIG"); SCROLL_SIZE=$(dev_size "$SCROLL")
  { printf 'big_size=%s\nscroll_size=%s\ncrlf_sha=%s\n' "${BIG_SIZE:-unreadable}" "${SCROLL_SIZE:-unreadable}" "$(dev_sha "$CRLF")"; } >> "$OUT/paths.txt"
  # PRE-ROWS FAILURES ARE THE WHOLE SESSION'S, NOT ONE ROW'S: blocked() here would write ROWS[STAGE] with STAGE still 0, so BIG-CAP
  # would carry a row that measured nothing while rows_reached stayed 0, and the gate would name the wrong population.
  fresh clear || { blocked_all "cold start failed: ${FRESH_FAILED:-cold start did not report a reason}"; return 1; }
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4
  skipaf || { blocked_all "the all-files dialog could not be dismissed: ${SKIPAF_WHY:-no reason recorded}"; return 1; }
  cshift o; sleep 3
  probe picker-open || { blocked_all "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { _ct=$?; blocked_all "the tap on Documents did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { _ct=$?; blocked_all "the tap on KpFlow did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked_all "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked_all "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  # THE GRANT DIALOG IS DOCUMENTSUI'S, SO THE NEEDLE NAMES IT. 'ALLOW' is a bare word that exists in other windows too; a
  # guard that asserts what is on screen names whose UI it means. The tap still matches the button's own text.
  if xml_has picker-confirm 'package="com.google.android.documentsui"'; then
    control_tap picker-allow 'ALLOW' || { _ct=$?; blocked_all "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3
  fi

  # ---- BIG-CAP -------------------------------------------------------------------------------------------
  # EVERY ROW IS ITS OWN FUNCTION, SO A BLOCKED ROW ENDS ITSELF AND NOT THE SCRIPT: a `return` inside a row returns
  # from that row. blocked() writes the row; only aborted() sets ABORTED, and the rows behind an abort are written as
  # not run and the script stops there.
  row_cap;      [ -z "$ABORTED" ] && row_scroll
  [ -z "$ABORTED" ] && row_noedit
  [ -z "$ABORTED" ] && row_roundtrip
  [ -z "$ABORTED" ] && row_external
  [ -z "$ABORTED" ] && row_capgoto
  return 0
}

# THE SAVE GUARD, IN THE THREE WAYS IT CAN ANSWER, ON DOCUMENTS IT CAN ACTUALLY REACH.
#
# WHAT IS NOT TESTED HERE, and why that is right rather than an omission: a TRUNCATED tab never reaches the guard. A file
# over the cap opens read-only (LargeOpen.prepare sets editable=false for a cut file, LargeOpen.apply copies it to
# doc.readOnly), and save() returns with "Read-only: ..." before the guard is asked anything - deliberately, because saving a
# window would truncate the rest of the file. The guard therefore protects the case below: a tab opened while the file FIT,
# whose file then changes outside the app. If a future change makes a truncated window editable, this row's third arm is the
# one that will notice the guard is now on a path it was never measured on.
row_external() {
  enter_row 4 || return 1
  alive && ! crashed "${ROWLOG:-}" || { blocked external "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  local L0 S0; L0=$(dev_size "$EXT1"); S0=$(dev_sha "$EXT1")
  case "${L0:-}" in ''|*[!0-9]*) blocked external "the fixture's length could not be read from the device ('${L0:-none}'), so there is no baseline to compare a save against (paths.txt)"; return 1 ;; esac
  open_by_name "ext1-$TAG.txt" opened-ext1 || { blocked external "no readable hierarchy after opening ext1-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-ext1 "ext1-$TAG.txt" || { blocked external "no tab names ext1-$TAG.txt, so the file did not open and the guard is not measured (opened-ext1.xml)"; return 1; }
  buffer_has opened-ext1 "line 1 " || { blocked external "the dump holds no text from the file, so the editor did not take it (opened-ext1.xml)"; return 1; }

  # ARM 3 FIRST: NOTHING CHANGED OUTSIDE, SO THE SAVE MUST LAND. This is the arm that catches a guard that cannot allow - a
  # length baseline read at the wrong moment, or compared after the write, refuses every save while both refusing arms below
  # still pass. A wall is a worse failure than a hole: a hole loses one edit silently, a wall loses the habit of trusting the app.
  local MK3 OK3 REF3 A3=no M_BEFORE M_AFTER S3X
  # THE LOG LINE IS THE GUARD'S WORD, NOT THE WRITE. A guard that logged ok and wrote nothing passes on the log alone, so the
  # file's own mtime from the device is read before and after: a content check would not settle it, because arm 3 saves with no
  # edits and the bytes may legitimately be identical. When the device cannot report a stamp the sentence drops to what the log
  # alone can defend - "the guard allowed the save" - rather than claiming the file moved.
  M_BEFORE=$(dev_mtime "$EXT1")
  MK3=$(mark_log)
  ctrl s; sleep 3                       # Ctrl+S
  OK3=$(grep_since "$MK3" 'op=save result=ok'); REF3=$(grep_since "$MK3" 'why=changed-on-disk')
  M_AFTER=$(dev_mtime "$EXT1")
  S3X=$(dev_sha "$EXT1")
  # THE BYTES, NOT ONLY THE STAMP, AND IT IS ARM 2'S FACT AS WELL AS THIS ARM'S. Arms 2 and 3 share EXT1, and arm 2's
  # baseline L0/S0 is taken BEFORE this save - so if the app ever normalised the file on a no-op save (line endings, a
  # trailing newline), S0 would be stale and arm 2 would read a refusal that is not about its own in-place byte. Requiring
  # the sha to be unchanged here turns this arm from "the guard allowed the save" into "the guard allowed the save and the
  # bytes did not change", which is exactly the fact the next arm stands on.
  [ -n "$OK3" ] && [ -z "$REF3" ] && [ -n "$S3X" ] && [ "$S3X" = "$S0" ] && A3=yes

  # ARM 2: THE FILE CHANGED IN PLACE WITH ITS LENGTH UNCHANGED, so only the hash can see it. The refusal has to name both
  # hashes and show the lengths equal, which is what tells a hash refusal from a length refusal.
  adb shell "printf 'Q' | dd of='$EXT1' bs=1 seek=10 conv=notrunc" >/dev/null 2>&1
  local L2 S2; L2=$(dev_size "$EXT1"); S2=$(dev_sha "$EXT1")
  local MK2 REF2 R2L R2D R2H R2DH A2=no
  MK2=$(mark_log)
  ctrl s; sleep 3
  REF2=$(grep_since "$MK2" 'why=changed-on-disk')
  # THE NAMES ARE THE APP'S, AND THE ROW HAD THEM WRONG. The refusal line is
  #   ... recordedSize=<n> diskSize=<n> recordedFileLength=<n> diskFileLength=<n> verdict=refuse why=changed-on-disk
  # (MainActivity.kt:8491-8496) and this row read recordedFileLength/diskFileLength for the size pair - the wrong two of the
  # four keys on the line - so R2L and R2D were empty on every run and A2 could not be yes whatever the guard did. Same for
  # arm 1 below. recordedSize/diskSize are the byte-window pair the guard compares under the cap, and they are the pair
  # these two arms want; recordedFileLength/diskFileLength are the descriptor lengths and they exist too, on the refusal
  # line and on the ok line (MainActivity.kt:8572-8573). A row about a file OVER the cap is the one that needs the
  # descriptor pair, because the window pair is blind past it - and the earlier version of this comment said those two keys
  # had never existed in any log line, which is false and would have sent that row to the wrong pair.
  R2L=$(ev_field "$REF2" recordedSize); R2D=$(ev_field "$REF2" diskSize)
  R2H=$(ev_field "$REF2" recordedHash); R2DH=$(ev_field "$REF2" diskHash)
  # THE NUMBERS MUST BE THE ROW'S OWN READINGS, not two arbitrary values: the length it recorded has to be the length this row
  # measured before the rewrite, the length it found has to be the length it measured after, and the disk hash has to be the hash
  # of the bytes it wrote. Without these ties a guard printing any two different hashes with equal lengths would pass.
  [ -n "$REF2" ] && [ "$R2L" = "$L0" ] && [ "$R2L" = "$R2D" ] && [ "$R2D" = "$L2" ] && [ -n "$R2H" ] && [ "$R2H" != "$R2DH" ] \
    && [ "$R2DH" = "$S2" ] && [ "$S2" != "$S0" ] && A2=yes

  # ARM 1: THE FILE GREW PAST THE CAP WHILE ITS TAB WAS OPEN - the case a window-shaped hash cannot see, on a second fixture so
  # this arm's baseline is its own. The refusal must name the length it recorded and the longer length it found.
  open_by_name "ext2-$TAG.txt" opened-ext2 || { blocked external "no readable hierarchy after opening ext2-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-ext2 "ext2-$TAG.txt" || { blocked external "no tab names ext2-$TAG.txt, so the second fixture did not open (opened-ext2.xml)"; return 1; }
  local L1BEFORE; L1BEFORE=$(dev_size "$EXT2")
  adb shell "dd if=/dev/zero bs=1024 count=1100 2>/dev/null | tr '\\0' 'y' >> '$EXT2'" >/dev/null 2>&1
  local L1AFTER; L1AFTER=$(dev_size "$EXT2")
  local MK1 REF1 R1L R1D A1=no
  MK1=$(mark_log)
  ctrl s; sleep 3
  REF1=$(grep_since "$MK1" 'why=changed-on-disk')
  R1L=$(ev_field "$REF1" recordedSize); R1D=$(ev_field "$REF1" diskSize)
  case "${R1L:-}:${R1D:-}" in *[!0-9:]*) : ;; *) [ -n "$REF1" ] && [ "$R1D" -gt "$R1L" ] && [ "$R1L" = "$L1BEFORE" ] \
    && [ "$R1D" = "$L1AFTER" ] && A1=yes ;; esac
  # ARM 4: THE BUFFER IS DIRTY, SO A SAVE THAT DOES NOT WRITE IS WRONG. Type one character, Ctrl+S, and require the file's
  # CONTENT on the device to change - not merely its stamp. This is the arm that separates "the guard allowed the save" from
  # "the save happened", and it cannot false-red on a no-op because there is an edit to write.
  open_by_name "ext3-$TAG.txt" opened-ext3 || { blocked external "no readable hierarchy after opening ext3-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-ext3 "ext3-$TAG.txt" || { blocked external "no tab names ext3-$TAG.txt, so the third fixture did not open (opened-ext3.xml)"; return 1; }
  buffer_has opened-ext3 "line 1 " || { blocked external "the dump holds no text from the third fixture, so the editor did not take it (opened-ext3.xml)"; return 1; }
  local S3A S3B MK4 OK4 REF4 A4=no
  S3A=$(dev_sha "$EXT3")
  type_text "z"; sleep 1
  MK4=$(mark_log)
  ctrl s; sleep 3
  OK4=$(grep_since "$MK4" 'op=save result=ok'); REF4=$(grep_since "$MK4" 'why=changed-on-disk')
  S3B=$(dev_sha "$EXT3")
  [ -n "$OK4" ] && [ -z "$REF4" ] && [ -n "$S3A" ] && [ -n "$S3B" ] && [ "$S3A" != "$S3B" ] && A4=yes

  { printf 'ext_arm_allow=%s\next_arm_hash=%s\next_arm_length=%s\next_arm_writes=%s\next_len_before=%s\next_len_after=%s\next_refused_len=%s\next_refused_disklen=%s\next_refused_hash=%s\next_refused_diskhash=%s\next_mtime_before=%s\next_mtime_after=%s\next_written_sha_before=%s\next_written_sha_after=%s\n' \
      "$A3" "$A2" "$A1" "$A4" "${L1BEFORE:-none}" "${L1AFTER:-none}" "${R1L:-none}" "${R1D:-none}" "${R2H:-none}" "${R2DH:-none}" "${M_BEFORE:-unknown}" "${M_AFTER:-unknown}" "${S3A:-none}" "${S3B:-none}" >> "$OUT/paths.txt"; }
  if [ "$A3$A2$A1$A4" = yesyesyesyes ]; then
    # THIS ARM'S CLAIM IS THE GUARD'S, NOT THE DISK'S: it presses Ctrl+S with no edits, and a legitimate no-op save may
    # write nothing, so requiring the stamp to move here would red a correct app (QA, review of 1159c430). The mtime is
    # reported beside it as what the arm saw; the arm that proves a save WRITES is the fourth one, where the buffer is dirty
    # and a save that does not write is unambiguously wrong.
    local ALLOW_CLAIM="the guard allowed the save and the bytes did not change: '$OK3' (sha ${S0:-unknown} before, ${S3X:-unknown} after; the file's mtime was ${M_BEFORE:-unknown} -> ${M_AFTER:-unknown})"

    res EXTERNAL-CHANGE "${FEAT['EXTERNAL-CHANGE']}" 1 "paths.txt saved-ext1.xml changed-ext1.xml grown-ext2.xml written-ext3.xml ($ALLOW_CLAIM; a typed character in a third fixture was written, the file's sha changing $S3A -> $S3B; a byte rewritten inside the window with the length unchanged refused and named both hashes '$R2H' -> '$R2DH' with both lengths $R2L; the second file grown from ${L1BEFORE:-?} to ${L1AFTER:-?} bytes refused and named the length it recorded $R1L against the length it found $R1D. What this row does not measure: a truncated tab, which never reaches the guard because it is read-only - saving a window would truncate the rest of the file)$(cont_note)"
  else
    # FOUR VALUES, FOUR EXPANSIONS. This sentence read "$A3/A2/A1/$A4", so $A3 expanded and "/A2/A1/" printed as literal
    # text with $A4 after it: the two refusal arms were never shown, and the red that run 49509593987 reported named the
    # arms only as "A2" and "A1" - which is how a row defect read as a product finding for a day.
    blocked external "the guard answered ${A3:-?}/${A2:-?}/${A1:-?}/${A4:-?} for allow/in-place/grown/writes (the write arm: sha ${S3A:-none} -> ${S3B:-none}, ok line '${OK4:-none}', refusal '${REF4:-none}'; the grown file: recorded '$R1L' found '$R1D' for ${L1BEFORE:-?} -> ${L1AFTER:-?}; the in-place change: hashes '$R2H' -> '$R2DH' with lengths '$R2L'/'$R2D'; the unchanged save: '$OK3' with the file's sha ${S0:-none} -> ${S3X:-none})" fail
  fi
  return 0
}

coverage_gate() {
  # A LEDGER THAT IS SHORTER THAN ITS ROWS IS A SILENT LOSS. Every branch above either writes its row or waits; if one falls through -
  # as BIG-SCROLL's did in run 49109478633, where an empty status line left nothing in the else - the row is written here as a FAIL
  # saying so, so the merge's no-FAIL check sees it and the population is never quietly short.
  local WRITTEN_N=0 r
  for r in "${ROWS[@]}"; do written "$r" && WRITTEN_N=$((WRITTEN_N+1)); done
  # A ROW THAT WAS ENTERED AND NEVER WROTE IS A CODE DEFECT, AND IT IS NAMED RATHER THAN MANUFACTURED INTO A VERDICT: the row keeps
  # no cell of its own (nothing was measured in it), and the coverage gate below reds the run by name.
  local FELL=""
  for r in "${ROWS[@]}"; do written "$r" || FELL="$FELL $r"; done
  { printf 'rows_declared=%s\nrows_reached=%s\nrows_written=%s\n' "${#ROWS[@]}" "$ROWS_REACHED" "$WRITTEN_N"; } >> "$OUT/paths.txt"
  # THE THREE COUNTERS, AND WHAT EACH MISMATCH MEANS. A coverage red is never a product FAIL: it sets the run's conclusion to not
  # certifiable and leaves the product rows exactly as they were measured.
  local DECL=${#ROWS[@]} COV=green WHY=""
  # AN ABORT WRITES THE ROWS IT NEVER REACHED, so written can equal declared while nothing was measured in them: the abort is its own
  # red, named by the row it stopped at, and it is never reported as green coverage.
  if [ -n "${ABORTED:-}" ]; then COV=red; WHY="the script aborted at ${ABORTED}: declared $DECL, reached $ROWS_REACHED, written $WRITTEN_N, and the rows written after the abort measured nothing"
  elif [ "$WRITTEN_N" -eq "$DECL" ]; then COV=green
  elif [ "$ROWS_REACHED" -eq "$WRITTEN_N" ]; then COV=red; WHY="the script stopped before entering the rest: declared $DECL, reached $ROWS_REACHED, written $WRITTEN_N; never entered:$FELL"
  else COV=red; WHY="a row was entered and never wrote a row: declared $DECL, reached $ROWS_REACHED, written $WRITTEN_N; entered and never written:$FELL"; fi
  { printf 'coverage=%s\n' "$COV"; } >> "$OUT/paths.txt"
  [ "$COV" = green ] || { printf 'coverage RED (not certifiable, no product finding): %s\n' "$WHY" | tee -a "$OUT/stop.txt"; printf 'not_certifiable=%s\n' "$WHY" >> "$OUT/paths.txt"; }
  COVERAGE=$COV
  return 0
}

# THE ROW FUNCTIONS READ run_flow's LOCALS - TAG, BIG, SCROLL, CTRLFILE, CRLF, BIG_SIZE, SCROLL_SIZE - and that works only by bash's
# dynamic scoping, i.e. only because run_flow calls them. A row called from anywhere else would read them empty and, with no set -u on
# them, silently measure the wrong paths; if a row ever needs to run outside run_flow, pass those in rather than let it inherit them.
row_cap() {
  enter_row 0 || return 1
  local SHA_BEFORE; SHA_BEFORE=$(dev_sha "$BIG")
  local MK; MK=$(mark_log)                 # the capture is cumulative; the window is taken before the open it judges
  open_by_name "big-$TAG.txt" opened-big || { blocked cap "no readable hierarchy after Ctrl+P: $PROBE_WHY"; return 1; }
  tab_open opened-big "big-$TAG.txt" || { blocked cap "no tab names big-$TAG.txt after the quick open, so the file did not open and the cap is not measured (opened-big.xml)"; return 1; }
  local S F RO_MODE LOADED SIZE_MB FIX_MB
  S=$(status_line opened-big); F=$(status_fields "$S")
  { printf 'big_status_line=%s\nbig_status_fields=%s\n' "$S" "$(printf '%s' "$F" | tr '\n' ' ')"; } >> "$OUT/paths.txt"
  # NO STATUS LINE AT ALL IS NO-SIGNAL, NOT A FAIL. A dump with no " Ln , Col " node is a rendering state - no document had focus -
  # not a claim by the app, and reading it as "the field's wording changed" names the wrong cause for the wrong verdict. A status
  # line that IS present and lacks the field stays a FAIL, because then the app did say something else.
  if [ -z "$S" ]; then
    waiting cap "the dump carries no status line at all, so this row cannot read the view's state (opened-big.xml)"
  else
  RO_MODE=$(sfield "$F" readonly); LOADED=$(sfield "$F" loaded); SIZE_MB=$(sfield "$F" size)
  # A CHANGED WORDING IS A CHANGE IN WHAT THE APP SAYS: this branch is a FAIL, not a NO-SIGNAL.
  [ "$RO_MODE" = yes ] && [ -n "$LOADED" ] && [ -n "$SIZE_MB" ] || { blocked cap "the status line does not carry the capped-open field 'read-only, first N of M MB': '$S' (opened-big.xml) - the app showed the whole file, or the field's wording changed" fail; return 1; }
  FIX_MB=$(python3 -c 'import sys; print("%.3f" % (int(sys.argv[1])/1048576))' "${BIG_SIZE:-0}")
  python3 -c 'import sys
loaded=int(sys.argv[1]); size=int(sys.argv[2]); fix=float(sys.argv[3])
sys.exit(0 if (loaded >= 1 and loaded < size and abs(size-fix) <= 1.0) else 1)' "$LOADED" "$SIZE_MB" "$FIX_MB" \
    || { blocked cap "the status line says first $LOADED of $SIZE_MB MB for a ${BIG_SIZE}-byte fixture (${FIX_MB} MB), so either the whole file loaded or the size does not match the file (paths.txt)" fail; return 1; }
  [ "$(dev_sha "$BIG")" = "${SHA_BEFORE:-x}" ] || { blocked cap "the file's bytes changed while it was only opened ($SHA_BEFORE -> $(dev_sha "$BIG")) (paths.txt)" fail; return 1; }
  res BIG-CAP "${FEAT['BIG-CAP']}" 1 "opened-big.xml paths.txt (the status line reads '$S' for a ${BIG_SIZE}-byte fixture, the tab names big-$TAG.txt, and the file's sha256 is unchanged at $SHA_BEFORE)$(cont_note)$(id_note "$MK" 'file.capped')"
  fi

  # ---- BIG-SCROLL ----------------------------------------------------------------------------------------
  return 0
}

row_scroll() {
  enter_row 1 || return 1
  # ITS OWN PRECONDITION FROM NOTHING: this row can run after another row waited or passed, so it does its own alive check, its own
  # open with its own proof, and takes its own mark.
  alive && ! crashed "${ROWLOG:-}" || { blocked scroll "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  open_by_name "scroll-$TAG.txt" opened-scroll || { blocked scroll "no readable hierarchy after opening scroll-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-scroll "scroll-$TAG.txt" || { blocked scroll "no tab names scroll-$TAG.txt, so the document did not open (opened-scroll.xml)"; return 1; }
  local S0 F0
  S0=$(status_line opened-scroll); F0=$(status_fields "$S0")
  { printf 'scroll_status_line=%s\nscroll_status_fields=%s\n' "$S0" "$(printf '%s' "$F0" | tr '\n' ' ')"; } >> "$OUT/paths.txt"
  # NO STATUS LINE IS NO-SIGNAL, NOT A FAIL (see the same split in BIG-CAP): a dump with no status line cannot say whether this
  # document is capped or editable, and that is the fixture's whole precondition.
  if [ -z "$S0" ]; then
    waiting scroll "the dump carries no status line at all, so this row cannot tell whether scroll-$TAG.txt opened under the cap (opened-scroll.xml)"
  else
  # THE FIXTURE MUST BE UNDER THE CAP, OR THE ROW IS TESTING THE CAP AND NOT THE SCROLL: a read-only status line here is a fixture
  # fault, not a product finding.
  case "$S0" in *read-only*) blocked scroll "the status line already says read-only for a ${SCROLL_SIZE}-byte fixture, so this document is over the cap and cannot test an editable scroll: '$S0' (paths.txt) - a fixture fault, not a product finding"; return 1 ;; esac
  local MKS; MKS=$(mark_log)            # this row's own mark, after its own open
  # KEYCODE_G IS 35, NOT 34 (34 is F). This row sent 34 for four runs with a comment that said Ctrl+G, and run 49104647581's dump
  # is the find bar with the number typed into it as a search term - no jump, and no status line because the bar was up.
  ctrl g; sleep 1                      # Ctrl+G: Go: Go to Line (MainActivity.kt:375, :2086)
  probe gotoline || { blocked scroll "no readable hierarchy after Ctrl+G: $PROBE_WHY"; return 1; }
  # AND THE CHORD MUST HAVE OPENED THE GOTO FIELD: a find bar here means the chord was wrong, which is a harness fault, not a jump
  # that missed - NO-SIGNAL with the label quoted.
  if xml_has gotoline 'Find: '; then
    waiting scroll "the Ctrl+G chord opened the find bar ('Find: ' in gotoline.xml), so the number below would have been a search term and no jump could happen - the chord, not the app"
  else
  # THE GOTO FIELD ACCEPTS DIGITS ONLY (barKey's GOTO arm filters unicodeChar to '0'..'9'), so a stray character cannot leak into
  # the buffer. ATTEMPT ONE IS THE PRODUCT QUESTION: hardware Enter in the app's own go-to field. A keyboard-first IDE that does not
  # take Enter there is a defect, and this attempt is what decides the row.
  local JUMPED="" PRE_PROMPT=no PRE_FIELD="" PRE_FOCUS="" PRE_LN="" PRE_IME="" POST_PROMPT=no POST_IME="" LN_AFTER=""
  local KCAUSE="" KEYW="" KDIG=0 KENTER=0 KDIGG=0 LINE_COUNT="" PRE_HINT=""
  local MK; MK=$(mark_log)             # this attempt's own mark: the keys read below are the ones this attempt sent
  type_text "400"; sleep 1
  probe preenter || { blocked scroll "no readable hierarchy after typing the line number: $PROBE_WHY"; return 1; }
  goto_prompt_present preenter && PRE_PROMPT=yes
  PRE_FIELD=$(field_text preenter); PRE_FOCUS=$(field_focused preenter); PRE_HINT=$(field_hint preenter)
  PRE_LN=$(sfield "$(status_fields "$(status_line preenter)")" ln)
  PRE_IME=$(ime_state); LINE_COUNT=$(last_line_count)
  key enter; sleep 3
  probe postenter || { blocked scroll "no readable hierarchy after the Enter: $PROBE_WHY"; return 1; }
  goto_prompt_present postenter && POST_PROMPT=yes
  POST_IME=$(ime_state)
  LN_AFTER=$(sfield "$(status_fields "$(status_line postenter)")" ln)
  # THE BRIDGE'S KEYBOARD COVERS THE STATUS LINE. Run 49112533874's dump after a jump that DID happen (the editor carried
  # 'line 400 ') held no status line at all, because the go-to bar's keyboard was still up over the bottom row. So the row
  # dismisses the keyboard - BACK, only when the IME is actually shown, so nothing else is pressed - and dumps again before it
  # is allowed to call the status line absent.
  # THE DISMISS NEVER SPEAKS FOR THE PROMPT. barKey's GOTO arm maps BACK and ESCAPE to goFocus(FOCUS.EDITOR) at :3025, so a BACK
  # sent while the bar is still up closes the bar itself - and goto_prompt_after is the one fact the verdict hangs on. So the prompt
  # state is read once, from the dump after the Enter, and the dismiss records its own fields. The BACK is skipped when that dump
  # still shows the bar, because there it cannot dismiss a keyboard without closing the bar too.
  local POSTDUMP=postenter IME_DISMISSED=no IME_AFTER_DISMISS="" TARGET_DRAWN=no PROMPT_AFTER_DISMISS=""
  grep -q 'line 400 ' "$OUT/postenter.xml" 2>/dev/null && TARGET_DRAWN=yes
  if [ -z "$(status_line postenter)" ] && [ "$POST_PROMPT" = no ] && [ "$(ime_shown)" = true ]; then
    key back; sleep 2; IME_DISMISSED=yes
    if probe afterime; then
      POSTDUMP=afterime; IME_AFTER_DISMISS=$(ime_shown)
      LN_AFTER=$(sfield "$(status_fields "$(status_line afterime)")" ln)
      PROMPT_AFTER_DISMISS=no; goto_prompt_present afterime && PROMPT_AFTER_DISMISS=yes
      grep -q 'line 400 ' "$OUT/afterime.xml" 2>/dev/null && TARGET_DRAWN=yes
    fi
  fi
  { printf 'goto_ime_dismissed=%s\ngoto_ime_shown_after_dismiss=%s\ngoto_prompt_after_dismiss=%s\ngoto_editor_has_target=%s\ngoto_ln_after=%s\n' \
      "$IME_DISMISSED" "${IME_AFTER_DISMISS:-}" "${PROMPT_AFTER_DISMISS:-}" "$TARGET_DRAWN" "${LN_AFTER:-}" >> "$OUT/paths.txt"; }
  KEYW=$(key_window "$MK"); KDIG=$(key_digits "$MK"); KENTER=$(key_enter "$MK"); KDIGG=$(key_digit_goto "$MK")
  { printf 'goto_attempt=enter\ngoto_field_text=%s\ngoto_field_hint=%s\ngoto_field_focused=%s\ngoto_line_count=%s\ngoto_ln_before=%s\ngoto_ime_before=%s\ngoto_prompt_after=%s\ngoto_ime_after=%s\ngoto_ln_after=%s\ngoto_keys=%s\ngoto_digit_keydowns=%s\ngoto_digit_keydowns_at_goto=%s\ngoto_enter_keydowns=%s\n' \
      "$PRE_FIELD" "$PRE_HINT" "$PRE_FOCUS" "${LINE_COUNT:-}" "${PRE_LN:-}" "$PRE_IME" "$POST_PROMPT" "$POST_IME" "${LN_AFTER:-}" "$KEYW" "$KDIG" "$KDIGG" "$KENTER" >> "$OUT/paths.txt"; }
  # TWO WITNESSES THAT THE CARET MOVED: the status line's Ln, and the drawn target line in the editor. A run whose keyboard keeps
  # the status line out of the hierarchy still saw the jump, and a row that called that a lost jump would red a true PASS.
  local JUMP_WITNESS="" STATUS_STALE=no
  if [ "${LN_AFTER:-}" = 400 ]; then JUMPED=enter; JUMP_WITNESS="the status line, Ln 400"
  elif [ "$TARGET_DRAWN" = yes ]; then JUMPED=enter; JUMP_WITNESS="the drawn target line, with the status line absent because the bar's keyboard covered it"; fi
  { printf 'goto_jump_witness=%s\n' "${JUMP_WITNESS:-none}" >> "$OUT/paths.txt"; }
  # WHICH OF QA'S CASES THIS IS, from the keys and the field, and written whether or not the jump landed.
  if [ -n "$JUMPED" ]; then KCAUSE=jumped
  elif [ "${KDIG:-0}" -eq 0 ]; then
    case "$PRE_FIELD" in 400) KCAUSE=lostjump ;; *) KCAUSE=ours ;; esac
  elif [ "${KENTER:-0}" -eq 0 ]; then KCAUSE=noenter
  else
    case "$PRE_FIELD" in
      400) KCAUSE=lostjump ;;
      "") if [ "${KDIGG:-0}" -gt 0 ]; then KCAUSE=dropped; else KCAUSE=notfocus; fi ;;
      *) KCAUSE=ours ;;
    esac
  fi
  # ATTEMPT TWO IS RECORDED, NOT SCORED. The "(Enter go)" label is a plain Text with no clickable modifier, so tapping it moves
  # nothing (QA read the handler); the path a person on a phone actually takes is the IME's own Enter key, which reaches barKey as a
  # synthesized event through ImeBridge.onEnter -> imeKey, with no dpad-key line. Recorded beside attempt one, never instead of it.
  local AT2=unmeasured AT2_WHY="attempt one moved the caret, so there was nothing left to ask" AT2_X="" AT2_Y="" F2A="" F2B="" LN2="" P2=no IME2=""
  if [ -z "$JUMPED" ]; then
    ctrl g; sleep 1
    if probe goline2; then
      type_text "400"; sleep 1
      if probe preime; then
        F2A=$(field_text preime); IME2=$(ime_shown)
        if [ "$IME2" = true ]; then
          AT2_X=$((2400*95/100)); AT2_Y=$((1080*94/100))   # the action key sits at the bottom-right of the soft keyboard
          adb shell input tap "$AT2_X" "$AT2_Y" >/dev/null 2>&1
          sleep 3
          if probe postime; then
            F2B=$(field_text postime); goto_prompt_present postime && P2=yes
            LN2=$(sfield "$(status_fields "$(status_line postime)")" ln)
            if [ "${F2B:-}" != "${F2A:-}" ]; then AT2_WHY="the tap typed into the field ('$F2A' -> '$F2B'), so it hit a key and not the action key"
            elif [ "$P2" = no ] && [ "${LN2:-}" = 400 ]; then AT2=measured; AT2_WHY="the IME Enter closed the bar and moved the caret to Ln 400"
            elif [ "$P2" = yes ]; then AT2_WHY="the prompt was still up after the tap, so the tap did not reach the action key"
            else AT2_WHY="the prompt closed but the status line reads '$(status_line postime)' (Ln=${LN2:-none}), so the tap neither typed nor jumped cleanly"; fi
          else AT2_WHY="no readable hierarchy after the tap: $PROBE_WHY"; fi
        else AT2_WHY="the soft keyboard was not up (mInputShown=$IME2), so there was no IME action key to tap - no blind tap was sent into the document"; fi
      else AT2_WHY="no readable hierarchy after typing the number again: $PROBE_WHY"; fi
    else AT2_WHY="no readable hierarchy after Ctrl+G: $PROBE_WHY"; fi
    key escape; sleep 1          # close the bar if it is still up, so the document stays where attempt one left the caret
  fi
  { printf 'goto_attempt2=%s\ngoto_attempt2_why=%s\ngoto_attempt2_tap=%s,%s\ngoto_attempt2_ime_shown=%s\ngoto_attempt2_field_before=%s\ngoto_attempt2_field_after=%s\ngoto_attempt2_prompt_after=%s\ngoto_attempt2_ln=%s\n' \
      "$AT2" "$AT2_WHY" "$AT2_X" "$AT2_Y" "$IME2" "$F2A" "$F2B" "$P2" "${LN2:-}" >> "$OUT/paths.txt"; }
  # THE DUMP MUST CARRY A SURFACE. Run 49106352784's scrolled dump held neither a status line nor an editor node because it was taken
  # while the IME was closing and the editor was resizing, so the row read a screen that was mid-transition. Three attempts, a second
  # apart, each dump required to carry an editor node or a status line; on exhaustion the row says what every dump lacked and quotes
  # the logcat line that explains it.
  local ATT=0 SURF=no SURF_WHY=""
  { printf 'goto_cause=%s\ngoto_cause_product=%s\n' "$KCAUSE" "$(goto_cause_product && echo yes || echo no)" >> "$OUT/paths.txt"; }
  if [ -n "$JUMPED" ]; then cp "$OUT/$POSTDUMP.xml" "$OUT/scrolled.xml" 2>/dev/null; SURF=yes; fi
  while [ "$SURF" != yes ] && [ "$ATT" -lt 3 ]; do
    ATT=$((ATT+1))
    if probe "scrolled$ATT"; then
      if [ -n "$(status_line "scrolled$ATT")" ] || grep -q 'CodeEditor' "$OUT/scrolled$ATT.xml" 2>/dev/null; then
        cp "$OUT/scrolled$ATT.xml" "$OUT/scrolled.xml"; SURF=yes; break
      fi
      SURF_WHY="${SURF_WHY}attempt$ATT carried neither a status line nor an editor node; "
    else
      SURF_WHY="${SURF_WHY}attempt$ATT had no readable hierarchy (${PROBE_WHY:-no reason}); "
    fi
    sleep 1
  done
  local POST_PROMPT=no
  goto_prompt_present scrolled && POST_PROMPT=yes
  { printf 'scroll_surface_attempts=%s\nscroll_surface_why=%s\ngoto_prompt_after_enter=%s\n' "$ATT" "${SURF_WHY:-none}" "$POST_PROMPT" >> "$OUT/paths.txt"; }
  if [ "$SURF" != yes ]; then
    goto_stop "three dumps after the jump carried no surface - $SURF_WHY the goto prompt was ${PRE_PROMPT} before the submit and ${POST_PROMPT} after it"
  else
  local S1 F1 LN
  S1=$(status_line scrolled); F1=$(status_fields "$S1"); LN=$(sfield "$F1" ln)
  { printf 'scroll_status_line_after=%s\nscroll_ln=%s\n' "$S1" "${LN:-}" >> "$OUT/paths.txt"; }
  # A SURFACE IS NOT ALWAYS BOTH SURFACES: run 49109478633's first attempt carried an editor node and no status line, and the row then
  # fell through its own if and wrote nothing at all. An absent status line here is NO-SIGNAL with that reason, never silence.
  if [ -z "$S1" ]; then
    # THE DRAWN TARGET IS A WITNESS ON ITS OWN (see goto_jump_witness): the row states the jump it saw and names the witness, and
    # every check below that needs a status line is skipped rather than read off an absent one.
    if [ -n "$JUMPED" ] && [ "$TARGET_DRAWN" = yes ]; then
      buffer_has scrolled "line 400 " || { goto_stop "the dump after go-to-line holds no editor text carrying 'line 400 '"; return 1; }
      tab_open scrolled "scroll-$TAG.txt" || { blocked scroll "the tab no longer names scroll-$TAG.txt after the jump (scrolled.xml)" fail; return 1; }
      res BIG-SCROLL "${FEAT['BIG-SCROLL']}" 1 "paths.txt scrolled.xml (the Enter reached the go-to bar and the app's ENTER arm ran - the key window reads 66:0:GOTO then 66:1:EDITOR, the focus flip that only that arm makes - the goto field held '$PRE_FIELD', the editor draws 'line 400 ' in a document the app draws as ${LINE_COUNT:-?} lines, the tab names scroll-$TAG.txt, and the status line is absent because the bar's keyboard covered it. The drawn target witnesses the viewport, not the caret: it stands in for the caret only in a row like this one where nothing else can scroll, and a row that flings or jumps by search must not accept it alone)$(cont_note)$(id_note "$MKS" 'file.window')"
    else
      goto_stop "no dump after the submit carries a status line, so this row cannot read the caret's line (field '$PRE_FIELD' focused=$PRE_FOCUS, prompt ${PRE_PROMPT} before and ${POST_PROMPT} after, keyboard '$PRE_IME' then '$POST_IME', keyboard dismissed=${IME_DISMISSED}, the editor ${TARGET_DRAWN} carries 'line 400 ')"; return 1
    fi
  else
  # jumpToLine CLAMPS TO THE LAST LINE (MainActivity.kt:3027-3030), so a miss reads Ln 500 rather than "no change" - name that case.
  if [ "${LN:-}" = 500 ]; then
    goto_stop "the status line reads Ln 500 and the app's own draw reports ${LINE_COUNT:-an unread number of} lines in this document, so the target was clamped to the last line rather than lost"; return 1
  fi
  buffer_has scrolled "line 400 " || { goto_stop "the dump after go-to-line holds no editor text carrying 'line 400 ' and the status line reads '${S1:-no status line}' (Ln=${LN:-none}), so the far line was not drawn"; return 1; }
  # PRECEDENCE: a readable status line wins; the drawn target is the fallback when it is absent or hidden; and a DISAGREEMENT is its
  # own case, not a tiebreak. Ln 500 stays the clamp, because a clamped target means the number in the field was not 400 at all.
  if [ "${LN:-}" != 400 ] && [ "$TARGET_DRAWN" = yes ] && [ "${LN:-}" != 500 ]; then
    STATUS_STALE=yes
    { printf 'goto_status_stale=yes\ngoto_status_line_ln=%s\ngoto_editor_has_target=yes\n' "${LN:-}" >> "$OUT/paths.txt"; }
  fi
  if [ "$STATUS_STALE" = yes ]; then
    res BIG-SCROLL "${FEAT['BIG-SCROLL']}" 1 "paths.txt scrolled.xml (the Enter reached the go-to bar and the app's ENTER arm ran - 66:0:GOTO then 66:1:EDITOR - the goto field held '$PRE_FIELD', the editor draws 'line 400 ' in a document the app draws as ${LINE_COUNT:-?} lines, and the status line reads '$S1' (Ln=${LN:-none}): the viewport is the proof that the caret moved and the status line did not follow it, which goes to QA as its own finding against syncCaretStatus rather than as a lost jump. The drawn target witnesses the viewport, not the caret)$(cont_note)$(id_note "$MKS" 'file.window')"
    return 0
  fi
  [ "${LN:-}" = 400 ] || { goto_stop "the editor text holds line 400 but the status line reads '${S1:-no status line}', not Ln 400"; return 1; }
  tab_open scrolled "scroll-$TAG.txt" || { blocked scroll "the tab no longer names scroll-$TAG.txt after the jump (scrolled.xml)" fail; return 1; }
  res BIG-SCROLL "${FEAT['BIG-SCROLL']}" 1 "paths.txt scrolled.xml (the editor holds 'line 400 ', the status line reads '$S1' in a document the app draws as ${LINE_COUNT:-?} lines, the goto field held '$PRE_FIELD', and the tab names scroll-$TAG.txt; the jump is witnessed by $JUMP_WITNESS)$(cont_note)$(id_note "$MKS" 'file.window')"
  fi
  fi
  fi
  fi

  # ---- BIG-NO-EDIT ---------------------------------------------------------------------------------------
  return 0
}

row_noedit() {
  enter_row 2 || return 1
  alive && ! crashed "${ROWLOG:-}" || { blocked noedit "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  open_by_name "big-$TAG.txt" opened-noedit || { blocked noedit "no readable hierarchy after opening big-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-noedit "big-$TAG.txt" || { blocked noedit "no tab names big-$TAG.txt, so this row has no capped preview to refuse an edit (opened-noedit.xml)"; return 1; }
  local SN0 SN0F SHA_NOW TAB0
  SN0=$(status_line opened-noedit); SN0F=$(status_fields "$SN0")
  { printf 'noedit_status_before=%s\n' "$SN0"; } >> "$OUT/paths.txt"
  # NO GATE ON AN ABSENT STATUS LINE HERE: the case below is a plain blocked() with no fail, so an absent line is already NO-SIGNAL
  # ("the status line does not say read-only") and the row does not red for a rendering state. The line AFTER the keystroke is gated,
  # because comparing an absent line to a present one would read as "the status line changed".
  case "$SN0" in *read-only*) : ;; *) blocked noedit "the status line does not say read-only for big-$TAG.txt: '$SN0' (opened-noedit.xml) - without a capped preview there is nothing to refuse"; return 1 ;; esac
  SHA_NOW=$(dev_sha "$BIG"); TAB0=$(tab_modified opened-noedit "big-$TAG.txt")
  local MKK; MKK=$(mark_log)             # the key proof is read only after the keystroke it judges, and matched by its own code
  type_text "z"; sleep 1
  probe afterkey || { blocked noedit "no readable hierarchy after the keystroke: $PROBE_WHY"; return 1; }
  # THE KEYSTROKE MUST BE PROVEN TO HAVE LANDED, AND TO HAVE LANDED ON THE EDITOR. The app logs every key inside dispatchKeyEvent
  # (MainActivity.kt:1950); the z is code=54 action=0. The focus fields on that line are the row's own gate: anything but
  # focus=EDITOR with edFocus=true and primary=true means the key never reached the document, and then a refusal and a dropped key
  # look identical - that is NO-SIGNAL, not PASS.
  local KEY_LINE; KEY_LINE=$(grep_since "$MKK" 'dpad-key code=54 action=0')
  { printf 'noedit_key_line=%s\nnoedit_sha_before=%s\nnoedit_tab_before=%s\n' "$(printf '%s' "$KEY_LINE" | cut -c1-160)" "${SHA_NOW:-unreadable}" "${TAB0:-unknown}"; } >> "$OUT/paths.txt"
  [ -n "$KEY_LINE" ] || { blocked noedit "the window after the keystroke holds no dpad-key code=54 action=0 line, so this run cannot prove the z reached the app (paths.txt)"; return 1; }
  # THE GATE SKIPS THIS ROW, NOT THE SESSION: returning from run_flow here would leave ENC-ROUNDTRIP unwritten and unlisted, and a
  # missing row is invisible to the merge's no-FAIL check - worse than a NO-SIGNAL.
  case "$KEY_LINE" in
    *focus=EDITOR*edFocus=true*primary=true*) local KEY_OK=1 ;;
    *) local KEY_OK=0 ;;
  esac
  if [ "$KEY_OK" = 0 ]; then
    waiting noedit "waiting on the keystroke reaching the editor - the z landed on '$KEY_LINE', whose focus fields are not focus=EDITOR edFocus=true primary=true, so a refusal and a dropped key look alike here (paths.txt)"
  else
  local SN1 TAB1
  SN1=$(status_line afterkey); TAB1=$(tab_modified afterkey "big-$TAG.txt")
  [ -n "$SN1" ] || { waiting noedit "the dump after the keystroke carries no status line at all, so this row cannot compare the view's state before and after (afterkey.xml)"; }
  if [ -n "$SN1" ]; then
  { printf 'noedit_status_after=%s\nnoedit_tab_after=%s\n' "$SN1" "${TAB1:-unknown}"; } >> "$OUT/paths.txt"
  [ "$SN1" = "$SN0" ] || { blocked noedit "the status line changed across a keystroke the app refused: '$SN0' -> '$SN1' (paths.txt)" fail; return 1; }
  case "$TAB1" in yes) blocked noedit "the capped file's tab gained the modified marker, so the app took an edit it did not write (afterkey.xml)" fail; return 1 ;; esac
  [ "$(dev_sha "$BIG")" = "${SHA_NOW:-x}" ] || { blocked noedit "the capped file's bytes changed after a keystroke ($SHA_NOW -> $(dev_sha "$BIG")) (paths.txt)" fail; return 1; }
  # THE CONTROL, AND THE ROW IS NOT PASS WITHOUT IT: the same keystroke must modify a document the app allows. Without it "refused"
  # and "keys never work in this app" are the same observation.
  open_by_name "ctrl-$TAG.txt" opened-ctrl || { blocked noedit "no readable hierarchy after opening the control document ctrl-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-ctrl "ctrl-$TAG.txt" || { blocked noedit "no tab names ctrl-$TAG.txt, so the control document did not open (opened-ctrl.xml)"; return 1; }
  local BUF0 CTRL_TAB0; BUF0=$(editor_text opened-ctrl); CTRL_TAB0=$(tab_modified opened-ctrl "ctrl-$TAG.txt")
  # A MARKER ALREADY THERE WOULD SATISFY THE OR VACUOUSLY, so the control's own before-state is asserted first.
  [ "$CTRL_TAB0" != yes ] || { blocked noedit "the control document's tab already carries the modified marker before the keystroke (opened-ctrl.xml), so the control could pass without the keystroke doing anything"; return 1; }
  type_text "z"; sleep 1
  probe ctrl-key || { blocked noedit "no readable hierarchy after the control keystroke: $PROBE_WHY"; return 1; }
  local BUF1 CTRL_MARK CTRL_OK=no BUF_STATE
  BUF1=$(editor_text ctrl-key); CTRL_MARK=$(tab_modified ctrl-key "ctrl-$TAG.txt")
  # AN ABSENT EDITOR NODE IS NOT A READING. In run 49106352784's ctrl-key.xml there is no CodeEditor node at all, so the comparison was
  # two empty strings and the row recorded "buffer changed: no" about a document the app was showing as modified. The marker reader
  # carries this control now; the buffer comparison is recorded as unreadable rather than as a negative.
  if [ -z "$BUF0" ] || [ -z "$BUF1" ]; then BUF_STATE=unreadable
  elif [ "$BUF1" != "$BUF0" ]; then BUF_STATE=yes
  else BUF_STATE=no; fi
  [ "$BUF_STATE" = yes ] && CTRL_OK=yes
  [ "$CTRL_MARK" = yes ] && CTRL_OK=yes
  { printf 'ctrl_tab_marker=%s\nctrl_buffer_changed=%s\n' "${CTRL_MARK:-unknown}" "$BUF_STATE"; } >> "$OUT/paths.txt"
  [ "$CTRL_OK" = yes ] || { blocked noedit "the control's keystroke did not modify the editable document ctrl-$TAG.txt (tab marker '${CTRL_MARK:-unknown}', buffer: $BUF_STATE), so the keystroke mechanism is broken and the refusal above was not what this run saw (ctrl-key.xml)" fail; return 1; }
  res BIG-NO-EDIT "${FEAT['BIG-NO-EDIT']}" 1 "paths.txt afterkey.xml ctrl-key.xml (the z is logged as dpad-key code=54 action=0 with focus=EDITOR edFocus=true primary=true, the status line is unchanged at '$SN0', the tab shows no modified marker, the file's sha256 is unchanged at $SHA_NOW, and the same keystroke modified ctrl-$TAG.txt)$(cont_note)$(id_note "$MKK" 'file.readonly')"
  fi
  fi

  # ---- ENC-ROUNDTRIP -------------------------------------------------------------------------------------
  return 0
}

row_roundtrip() {
  enter_row 3 || return 1
  alive && ! crashed "${ROWLOG:-}" || { blocked roundtrip "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  open_by_name "crlf-$TAG.txt" opened-crlf || { blocked roundtrip "no readable hierarchy after opening crlf-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-crlf "crlf-$TAG.txt" || { blocked roundtrip "no tab names crlf-$TAG.txt, so the file did not open (opened-crlf.xml)"; return 1; }
  buffer_has opened-crlf "alpha-$TAG" || { blocked roundtrip "the dump holds no text carrying alpha-$TAG, so the file did not open (opened-crlf.xml)"; return 1; }
  local SC SCF
  SC=$(status_line opened-crlf); SCF=$(status_fields "$SC")
  { printf 'crlf_status_line=%s\ncrlf_status_fields=%s\n' "$SC" "$(printf '%s' "$SCF" | tr '\n' ' ')"; } >> "$OUT/paths.txt"
  if [ -z "$SC" ]; then
    waiting roundtrip "the dump carries no status line at all, so this row cannot read the file's encoding or the caret it types at (opened-crlf.xml)"
  else
  # THE ENCODING IS THE LEAD, NOT A DETAIL: a CRLF+BOM file whose status line says LF or shows no BOM is a product finding, and the
  # row records the exact string so the finding is readable.
  case "$SC" in *CRLF*) : ;; *) blocked roundtrip "the status line for a CRLF+BOM file reads '$SC' and not CRLF, so the app did not decode the file's line endings as CRLF (paths.txt)" fail; return 1 ;; esac
  [ "$(sfield "$SCF" bom)" = yes ] || { blocked roundtrip "the status line for a BOM file reads '$SC' with no BOM field, so the app did not see the byte-order mark (paths.txt)" fail; return 1; }
  # THE CARET IS AT Ln 1, Col 1 ON OPEN, so the one-character edit lands immediately after the BOM with no navigation to go wrong.
  [ "$(sfield "$SCF" ln)" = 1 ] && [ "$(sfield "$SCF" col)" = 1 ] || { blocked roundtrip "the caret is not at Ln 1, Col 1 on open ('$SC'), so a typed character would not land where this row expects it (paths.txt)"; return 1; }
  adb exec-out cat "$CRLF" > "$OUT/before.bin" 2>/dev/null
  local B_BEFORE; B_BEFORE=$(sha256sum "$OUT/before.bin" | awk '{print $1}')
  local BUF_CRLF; BUF_CRLF=$(editor_text opened-crlf)
  local MKV; MKV=$(mark_log)
  type_text "z"; sleep 1
  probe typed-crlf || { blocked roundtrip "no readable hierarchy after the keystroke: $PROBE_WHY"; return 1; }
  local TM TM2
  TM=$(tab_modified typed-crlf "crlf-$TAG.txt")
  local BUF_T; BUF_T=$(editor_text typed-crlf)
  # DID THE EDIT LAND AT ALL? A dropped z leaves after == before and the byte verdict would red the row as "a CRLF was normalised" -
  # a false red for a harness reason, on the row whose whole point is byte exactness. So the edit is gated first.
  if [ "$TM" != yes ] && [ "$BUF_T" = "${BUF_CRLF:-}" ]; then
    waiting roundtrip "waiting on the edit landing - the tab shows marker '$TM' and the editor text did not change after typing z, so the save below would compare two identical files and read as a product fault (typed-crlf.xml paths.txt)"
  else
  ctrl s; sleep 3                       # Ctrl+S: save
  probe saved-crlf || { blocked roundtrip "no readable hierarchy after Ctrl+S: $PROBE_WHY"; return 1; }
  local SA
  TM2=$(tab_modified saved-crlf "crlf-$TAG.txt"); SA=$(status_line saved-crlf)
  adb exec-out cat "$CRLF" > "$OUT/after.bin" 2>/dev/null
  local B_AFTER; B_AFTER=$(sha256sum "$OUT/after.bin" | awk '{print $1}')
  { printf 'crlf_sha_before=%s\ncrlf_sha_after=%s\ntab_marker_after_typing=%s\ntab_marker_after_save=%s\ncrlf_status_line_after=%s\n' \
      "${B_BEFORE:-unreadable}" "${B_AFTER:-unreadable}" "${TM:-unknown}" "${TM2:-unknown}" "$SA" >> "$OUT/paths.txt"; }
  # THE BYTES ARE THE VERDICT: after == before with one 'z' inserted after the three BOM bytes, the BOM still first, every CRLF
  # still there. "Save unchanged, hash unchanged" could not fail, which is why the shape changed.
  local BYTES_VERDICT; BYTES_VERDICT=$(python3 - "$OUT/before.bin" "$OUT/after.bin" <<'PYB'
import sys
b = open(sys.argv[1], 'rb').read(); a = open(sys.argv[2], 'rb').read()
bom = b'\xef\xbb\xbf'
if not b or not a:
    print('unreadable'); sys.exit(3)
if not b.startswith(bom) or not a.startswith(bom):
    print('bom-gone'); sys.exit(2)
if a == b[:3] + b'z' + b[3:]:
    print('exact-insert'); sys.exit(0)
print('changed-beyond-the-insert'); sys.exit(1)
PYB
)
  { printf 'crlf_bytes_verdict=%s\ncrlf_crlf_before=%s\ncrlf_crlf_after=%s\n' "$BYTES_VERDICT" \
      "$(python3 -c 'import sys;print(open(sys.argv[1],"rb").read().count(b"\r\n"))' "$OUT/before.bin")" \
      "$(python3 -c 'import sys;print(open(sys.argv[1],"rb").read().count(b"\r\n"))' "$OUT/after.bin")" >> "$OUT/paths.txt"; }
  case "$BYTES_VERDICT" in
    exact-insert) : ;;
    unreadable) blocked roundtrip "the file's bytes could not be read before or after the save, so nothing here is compared (paths.txt)"; return 1 ;;
    bom-gone) blocked roundtrip "the byte-order mark is gone after a save that only inserted one character, so the app re-encoded the file (paths.txt)" fail; return 1 ;;
    *) blocked roundtrip "the saved bytes differ from 'one z inserted after the BOM' - a CRLF was normalised or the file changed elsewhere ($BYTES_VERDICT) (paths.txt before.bin after.bin)" fail; return 1 ;;
  esac
  # THE MIXED FIELD IS THE STRONGEST ENCODING WITNESS AVAILABLE: a save that leaves mixed line endings behind says so on the status
  # line, and it must not be there after this one. AN ABSENT LINE AFTER THE SAVE IS NO-SIGNAL, NOT A FAIL: sfield returns empty for a
  # line that was never rendered, and empty is not "no", so the old check would red this row with "the status line reads '' with
  # (mixed) in it" - a rendering state manufactured into a product finding. The byte comparison above has already carried the row's
  # main claim; the encoding field is the second witness, and losing it is a NO-SIGNAL on that witness.
  if [ -z "$SA" ]; then
    waiting roundtrip "the dump after the save carries no status line, so this row cannot read the saved file's encoding; the byte comparison passed ($BYTES_VERDICT), so only the encoding field is unread (saved-crlf.xml paths.txt)"
  else
  [ "$(sfield "$(status_fields "$SA")" mixed)" = no ] || { blocked roundtrip "the status line after the save reads '$SA' with (mixed) in it, so the saved file holds mixed line endings (paths.txt)" fail; return 1; }
  res ENC-ROUNDTRIP "${FEAT['ENC-ROUNDTRIP']}" 1 "paths.txt before.bin after.bin (the app opened the file as '$SC', the saved bytes are the old bytes with one 'z' after the three BOM bytes - the BOM still first and the CRLF count unchanged - and the status line after the save reads '$SA')$(cont_note)$(id_note "$MKV" 'file.saved')"
  fi
  fi
  fi
  return 0
}

# ---- BIG-CAP-GOTO -------------------------------------------------------------------------------------
# THE CAPPED PREVIEW'S GO-TO IS A DIFFERENT QUESTION FROM BIG-SCROLL'S. scroll-<TAG>.txt is 16892 bytes and fully loaded, so its
# jump is a jump inside the text. big-<TAG>.txt is over the cap, the editor holds only the first 1 MiB, and MainActivity.kt:3029-3031
# coerces the requested line into 0..text.lineCount-1 - so a line past the loaded prefix lands on the last loaded line with no
# message. THE SUBJECT IS THE STATEMENT, NOT THE LANDING: this row PASSES only when the app says the requested line is past what it
# loaded, and REDS when it says nothing, wherever the caret went.
row_capgoto() {
  save_own_write_row || return 1
  enter_row 5 || return 1
  alive && ! crashed "${ROWLOG:-}" || { blocked capgoto "the app is not alive at this row's own turn, or a crash/ANR is in this window, so this row has no reading of its own (paths.txt)" fail; return 1; }
  open_by_name "big-$TAG.txt" opened-big-goto || { blocked capgoto "no readable hierarchy after opening big-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-big-goto "big-$TAG.txt" || { blocked capgoto "no tab names big-$TAG.txt, so the capped preview did not open and a go-to past its prefix is not measured (opened-big-goto.xml)"; return 1; }
  local S0; S0=$(status_line opened-big-goto)
  { printf 'capgoto_status_line=%s\ncapgoto_big_size=%s\n' "${S0:-}" "${BIG_SIZE:-unreadable}" >> "$OUT/paths.txt"; }
  # THE FIXTURE MUST BE OVER THE CAP. A status line without read-only here is a fixture fault - the generator writes 400000 lines and
  # the cap is 1 MiB - not a product finding, so it is a block with that sentence rather than a red.
  case "$S0" in
    *read-only*) : ;;
    "") waiting capgoto "the dump carries no status line at all, so this row cannot tell whether big-$TAG.txt opened as a capped preview (opened-big-goto.xml)"; return 1 ;;
    *) blocked capgoto "the status line does not say read-only for a ${BIG_SIZE:-?}-byte fixture: '$S0' (opened-big-goto.xml) - a fixture fault, not a product finding"; return 1 ;;
  esac
  local PRE_LN LINE_COUNT MK
  PRE_LN=$(sfield "$(status_fields "$S0")" ln)
  LINE_COUNT=$(last_line_count)          # the app's own draw line: perf: drawmarks lines=N
  MK=$(mark_log)                          # this row's own mark: the keys read below are the ones this row sent
  { printf 'capgoto_line_count=%s\ncapgoto_ln_before=%s\n' "${LINE_COUNT:-}" "${PRE_LN:-}" >> "$OUT/paths.txt"; }
  if [ -z "${LINE_COUNT:-}" ]; then
    waiting capgoto "the app's own draw line reports no line count in this window, so the loaded prefix's last line is unknown and a landing on it cannot be told from a lost jump (paths.txt)"
    return 1
  fi
  # 400000 IS THE GENERATOR'S LAST LINE AND IS FAR PAST A 1 MiB PREFIX.
  ctrl g; sleep 1                        # Ctrl+G: Go: Go to Line (KEYCODE_G is 35, not 34 - BIG-SCROLL's comment)
  probe capgoto-bar || { blocked capgoto "no readable hierarchy after Ctrl+G: $PROBE_WHY"; return 1; }
  if xml_has capgoto-bar 'Find: '; then
    waiting capgoto "the Ctrl+G chord opened the find bar ('Find: ' in capgoto-bar.xml), so the number below would have been a search term and no jump could happen - the chord, not the app"
    return 1
  fi
  type_text "400000"; sleep 1
  probe capgoto-pre || { blocked capgoto "no readable hierarchy after typing the line number: $PROBE_WHY"; return 1; }
  local PRE_FIELD PRE_FOCUS PRE_PROMPT=no
  PRE_FIELD=$(field_text capgoto-pre); PRE_FOCUS=$(field_focused capgoto-pre)
  goto_prompt_present capgoto-pre && PRE_PROMPT=yes
  key enter; sleep 3
  probe capgoto-post || { blocked capgoto "no readable hierarchy after the Enter: $PROBE_WHY"; return 1; }
  local POST_PROMPT=no LN_AFTER="" POSTDUMP=capgoto-post
  goto_prompt_present capgoto-post && POST_PROMPT=yes
  LN_AFTER=$(sfield "$(status_fields "$(status_line capgoto-post)")" ln)
  # THE BAR'S KEYBOARD COVERS THE STATUS LINE (BIG-SCROLL's finding, run 49112533874). Dismiss only when the status line is absent,
  # the bar is already closed and the IME is actually up, so BACK cannot close a bar whose state this row still needs.
  if [ -z "$(status_line capgoto-post)" ] && [ "$POST_PROMPT" = no ] && [ "$(ime_shown)" = true ]; then
    key back; sleep 2
    if probe capgoto-afterime; then
      POSTDUMP=capgoto-afterime
      LN_AFTER=$(sfield "$(status_fields "$(status_line capgoto-afterime)")" ln)
      POST_PROMPT=no; goto_prompt_present capgoto-afterime && POST_PROMPT=yes
    fi
  fi
  local KEYW KDIG KDIGG KENTER S1 MSG=no NODE_TEXT=""
  KEYW=$(key_window "$MK"); KDIG=$(key_digits "$MK"); KDIGG=$(key_digit_goto "$MK"); KENTER=$(key_enter "$MK")
  S1=$(status_line "$POSTDUMP")
  # THE STATEMENT THE ROW IS LOOKING FOR, AND IT HAS TO BE ONE NODE. The first version grepped the whole dump twice - once for
  # '400000', once for a limit word - so the number could come from the go-to field and the word from a different node entirely, and
  # the cell then quoted the STATUS LINE, a sentence the row had never checked. text_attrs_read emits one line per node, so a line that
  # carries both tokens is one node - and it is the library's quote-aware reader, not a `<node [^>]*>` parse that stops at the first
  # '>' inside a node's own text (window_lint reds that shape, and it redded this row's first draft). Narrow on purpose: the ordinary
  # cap notice ("read-only, first 1 of 14 MB"), which never names 400000, cannot satisfy it.
  local NODE_TEXT=""
  NODE_TEXT=$(text_attrs_read "$OUT/$POSTDUMP.xml" "$OUT/$POSTDUMP.textsrc.txt" text 2>/dev/null | grep -F '400000' | grep -iE 'past|beyond|not loaded|only .* loaded|limit' | head -1)
  if [ -n "$NODE_TEXT" ]; then MSG=yes; fi
  { printf 'capgoto_field=%s\ncapgoto_field_focus=%s\ncapgoto_prompt_before=%s\ncapgoto_prompt_after=%s\ncapgoto_keys=%s\ncapgoto_digits=%s\ncapgoto_digits_at_goto=%s\ncapgoto_enter_keydowns=%s\ncapgoto_ln_after=%s\ncapgoto_message=%s\n' \
      "$PRE_FIELD" "$PRE_FOCUS" "$PRE_PROMPT" "$POST_PROMPT" "${KEYW:-none}" "${KDIG:-0}" "${KDIGG:-0}" "${KENTER:-0}" "${LN_AFTER:-}" "$MSG" >> "$OUT/paths.txt"; }
  # 1. THE STATEMENT IS THE PASS. Wherever the caret went, an app that names the limit has done what this row asks.
  if [ "$MSG" = yes ]; then
    res BIG-CAP-GOTO "${FEAT['BIG-CAP-GOTO']}" 1 "paths.txt $POSTDUMP.xml $POSTDUMP.textsrc.txt (asked for line 400000 in a ${BIG_SIZE:-?}-byte fixture the app draws as ${LINE_COUNT} lines and one node states the limit: '${NODE_TEXT}'; the caret is at Ln ${LN_AFTER:-unread}, the go-to field held '$PRE_FIELD' and the keys seen were ${KEYW:-none})$(cont_note)$(id_note "$MK" 'file.capped')"
    return 0
  fi
  # 2. THE REQUEST HAS TO BE PROVEN TO HAVE REACHED THE APP BEFORE ITS SILENCE CAN BE THE APP'S. A digit logged at the go-to bar and an
  # ENTER key-down are BIG-SCROLL's own two witnesses; without them this is the harness, and it is NO-SIGNAL.
  if [ "${KDIGG:-0}" -eq 0 ] || [ "${KENTER:-0}" -eq 0 ]; then
    waiting capgoto "the app logged no digit at the go-to bar (digits at goto ${KDIGG:-0}) or no ENTER (${KENTER:-0}) in this window, so the request never reached the app - the harness, not the product (keys ${KEYW:-none}, field '$PRE_FIELD')"
    return 1
  fi
  # 3. NO LANDING TO REPORT IS NO-SIGNAL, NOT A RED: the keys arrived but nothing readable came back, so the row cannot say what the app
  # did, and a red over an unread screen would be a verdict on the dump.
  if [ -z "${LN_AFTER:-}" ]; then
    waiting capgoto "the keys reached the go-to bar but no dump after the submit carries an Ln, so the row cannot say where the caret is ('${S1:-no status line}', field '$PRE_FIELD', keys ${KEYW:-none})"
    return 1
  fi
  # 4. THE SILENCE IS THE DEFECT. The keys arrived, the caret is somewhere readable, and the app said nothing about the requested line
  # being past what it loaded. The cell names the landing AND says which landing it is, because the coercion at MainActivity.kt:3029-3031
  # clamps to the LAST loaded line - a reader must never take this red for "the caret went to the top", and a landing that is neither
  # where it was nor the last loaded line is a landing this row has no expectation for, so it is named as exactly that rather than judged.
  if [ "${LN_AFTER:-}" = "${LINE_COUNT:-}" ]; then
    local LANDING="the caret landed on Ln ${LN_AFTER}, the last loaded line of the ${LINE_COUNT} the app draws - the coercion at MainActivity.kt:3029-3031 clamping the request, not a jump"
  elif [ "${LN_AFTER:-}" = "${PRE_LN:-}" ]; then
    local LANDING="the caret did not move at all: Ln ${PRE_LN} before and after"
  else
    local LANDING="the caret landed on Ln ${LN_AFTER}, which is neither where it was (Ln ${PRE_LN:-unknown}) nor the last loaded line (${LINE_COUNT}) - a landing this row has no expectation for"
  fi
  blocked capgoto "asked for line 400000 in a ${BIG_SIZE:-?}-byte fixture the app draws as ${LINE_COUNT} lines and the app said nothing about the line being past what it loaded: $LANDING, and the status line reads '${S1:-no status line}'. The go-to field held '$PRE_FIELD' and the keys seen were ${KEYW:-none}" fail
  return 1
}

save_own_write_row() {
  # THE APP'S OWN WRITE MUST NOT MAKE ITS OWN BASELINE STALE. A save that writes moves the record to the bytes it wrote; if
  # it does not, the next Ctrl+S compares that record against the file the app itself just rewrote and refuses it with
  # why=changed-on-disk - the app treating its own write as somebody else's. This row is that second save and nothing else:
  # no external edit happens between the two, so a refusal here has no honest cause, and the arm that must pass is the one
  # the whole item stands on.
  # THE LENGTH IS THE ORDERING ITSELF. The ok line carries recordedFileLength (what the record holds) and diskFileLength
  # (the descriptor read before the write), and both have to be the length the file has on the device: that is moveRecord
  # running before saveHot, read off the app's own line rather than inferred from the bytes.
  enter_row 6 || return 1
  open_by_name "ext4-$TAG.txt" opened-ext4 || { blocked ownwrite "no readable hierarchy after opening ext4-$TAG.txt: $PROBE_WHY"; return 1; }
  tab_open opened-ext4 "ext4-$TAG.txt" || { blocked ownwrite "no tab names ext4-$TAG.txt, so the row has no document to save twice (opened-ext4.xml)"; return 1; }
  buffer_has opened-ext4 "line 1 " || { blocked ownwrite "the dump holds no text from ext4-$TAG.txt, so the editor did not take it and a save of it would measure nothing (opened-ext4.xml)"; return 1; }
  type_text "w"; sleep 1
  local MKW OKW LENW; MKW=$(mark_log)
  ctrl s; sleep 3
  OKW=$(grep_since "$MKW" 'op=save result=ok')
  LENW=$(dev_size "$EXT4")
  case "${LENW:-}" in ''|*[!0-9]*) blocked ownwrite "the file's length could not be read from the device ('${LENW:-none}') after the app's own save, so the record cannot be compared against it"; return 1 ;; esac
  [ -n "$OKW" ] || { blocked ownwrite "the first save wrote no 'op=save result=ok' line (the window carried '$(grep_since "$MKW" 'op=save')'), so the second save would stand on a write that never happened"; return 1; }
  local MK2 OK2 REF2 RLEN DLEN A=no
  MK2=$(mark_log)
  ctrl s; sleep 3
  OK2=$(grep_since "$MK2" 'op=save result=ok'); REF2=$(grep_since "$MK2" 'why=changed-on-disk')
  RLEN=$(ev_field "$OK2" recordedFileLength); DLEN=$(ev_field "$OK2" diskFileLength)
  [ -n "$OK2" ] && [ -z "$REF2" ] && [ -n "$RLEN" ] && [ "$RLEN" = "$LENW" ] && [ "$DLEN" = "$LENW" ] && A=yes
  printf 'ownwrite_first=%s\nownwrite_second=%s\nownwrite_refused=%s\nownwrite_record_len=%s\nownwrite_disk_len=%s\nownwrite_file_len=%s\n' \
    "${OKW:-none}" "${OK2:-none}" "${REF2:-none}" "${RLEN:-none}" "${DLEN:-none}" "$LENW" >> "$OUT/paths.txt"
  if [ "$A" = yes ]; then
    res SAVE-OWN-WRITE "${FEAT['SAVE-OWN-WRITE']}" 1 "paths.txt (the first save wrote '$OKW'; the second Ctrl+S with no external edit wrote '$OK2' and the window carried no why=changed-on-disk line; the record's length and the descriptor's length both read $LENW, the length the file has on the device)$(cont_note)"
  elif [ -z "$OK2" ]; then
    resn SAVE-OWN-WRITE "${FEAT['SAVE-OWN-WRITE']}" "the second Ctrl+S wrote no 'op=save result=ok' line, so this row has no reading of it (the window carried '${REF2:-no save line at all}'; the first save was '${OKW:-none}'). Not a product finding"
  else
    res SAVE-OWN-WRITE "${FEAT['SAVE-OWN-WRITE']}" 0 "the second save of a file the app itself wrote came back '${OK2}'${REF2:+ and refused it as changed on disk: '${REF2}'}, against a record whose length read ${RLEN:-none} and a descriptor whose length read ${DLEN:-none} for a file of $LENW bytes on the device"
  fi
  return 0
}

run_flow || true
coverage_gate
# THE SCRIPT GATES ITSELF, AND A ROW THAT COULD NOT MEASURE IS NOT A FAILED RUN. A blocked row returns from its own row function now,
# so the ledger stays whole; what this tail counts is what was written. NO-SIGNAL is counted and printed and does not fail the run,
# and neither does a FAIL row: the ledger carries it and the workflow's row gate reds the job on it. A coverage red still fails the
# run as not certifiable. Exit 3 stays reserved for the lib check at the top.
# THE LEDGER'S OWN READ, BEFORE ITS COUNTS. These four numbers are what the run says it measured, and `|| true` made a
# ledger that could not be read print as "0 PASS, 0 FAIL, 0 NO-SIGNAL, 0 MANUAL" - a run that measured nothing, described
# as a run that found nothing. logcount keeps the count 0 (a real reading) separate from a read that failed (status 2),
# and a failed read stops the run as not certifiable rather than reporting zeroes.
PASSN=$(logcount '| PASS |' "$OUT/results.md"); PASSN_RC=$?
FAILN=$(logcount '| FAIL |' "$OUT/results.md"); FAILN_RC=$?
NOSIGNN=$(logcount '| NO-SIGNAL: ' "$OUT/results.md"); NOSIGNN_RC=$?
MANN=$(logcount '| MANUAL |' "$OUT/results.md"); MANN_RC=$?
if [ "$PASSN_RC" = 2 ] || [ "$FAILN_RC" = 2 ] || [ "$NOSIGNN_RC" = 2 ] || [ "$MANN_RC" = 2 ]; then
  echo "rows: $OUT/results.md could not be read (logcount status $PASSN_RC/$FAILN_RC/$NOSIGNN_RC/$MANN_RC), so this run cannot say what it measured"
  exit 1
fi
echo "rows: $PASSN PASS, $FAILN FAIL, $NOSIGNN NO-SIGNAL, $MANN MANUAL (a NO-SIGNAL row carries MANUAL in its Result cell and its waiting reason in the evidence, so the last two counts overlap)"
# A COVERAGE RED IS NOT A PRODUCT FAIL AND IT IS NOT A GREEN JOB EITHER: the ledger keeps every row it measured, and the job colour
# says the run cannot certify. The merge's no-FAIL check never sees a manufactured FAIL from here.
if [ "${COVERAGE:-green}" != green ]; then
  echo "coverage: NOT CERTIFIABLE - the rows this run measured stand as written, and the run is short of its own declaration (paths.txt stop.txt)"
  exit 1
fi
exit 0

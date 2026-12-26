#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal-text rows: the terminal's VISIBLE text, read from the accessibility node the pane now exposes.
# Usage: term_text_rows.sh app-debug.apk outdir
#
# Why this script exists. The terminal draws on a canvas, so uiautomator saw an empty View where the terminal is and
# four rows in the tree were manual only because nothing could read what the terminal showed: PTY0a (one clean line
# after typing), PTY10 (text after the shell work), HF5 ('clear' leaves no unknown-command text) and SH-1-key ('key'
# twice prints the public key twice). They are asserted here against the pane's own node
# (TerminalPane.onInitializeAccessibilityNodeInfo, class app.keyport.ide.TerminalPane) instead of against a screenshot.
#
# WHAT THE NODE IS, because the rows depend on it: the visible region of the active buffer, rows top..top+mRows-1,
# the same slice the renderer draws - not the scrollback. TXT5 is the row that proves the bound rather than trusting it.
#
# WHAT IT COSTS: nothing per frame. The node is built PER QUERY, inside onInitializeAccessibilityNodeInfo, which
# onDraw never calls - so a keystroke in the terminal costs what it cost before this node existed. One query copies
# the visible region once: mRows x mColumns characters, a few KB. Do not add a cache to fix a per-frame cost that
# does not exist; the thing to watch is a dump rate, not a frame rate.
#
# EXPECT=fix (default): every row must pass.
# EXPECT=notext: the same steps against a build without the node (tools/qa/mutations/terminal-text-off.patch). The six
# text rows must come back RED and the two route rows must stay GREEN, so a red row is attributable to the missing node
# and not to a route that never reached the terminal. qa-control-builds.yml runs it as the second term_text_rows.sh entry in tools/qa/control_matrix.py.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP. A row that MEASURED NOTHING is MANUAL with 'NO-SIGNAL: <reason>' at the front of
# its evidence cell - the shape tools/qa's resn() already writes, so one verdict keeps one name and ledger_collect,
# manual_guard and the census all read it. The run still exits 2 for such a row: it is not a product failure and it is
# not a pass, and a tool that can only say PASS or FAIL forces every precondition failure into the product's column.
# The run exits 1 for a red that is the product's. Every row this script intends to write is listed in ROWS; at the end
# that list is compared with results.md, a row that never got written becomes a SKIP row with a reason, and the file
# carries a population line (declared, written, skipped), so a report cannot list what ran and stay quiet about the rest.
#
# ORDER MATTERS AND IS PART OF THE ROWS. TXT4 ('key' twice) ends the shell - TerminalPane.onTitleChanged ->
# LocalShell.shimCommand -> leaveShell() installs a fresh toy emulator - so it runs last, after TXT5. A queued product
# defect: a live session should not end because the user asked for their public key.
#
# The rows are named TXT0..TXT5, not TT0..TT5: TT0-TT6 are the touch and IME rows in qa_touch*.sh (QA_MATRIX F06) and
# a second row answering to TT2 would make a matrix entry ambiguous.
#
# NOT COVERED, and not claimed: whether the text is MONOSPACE and readable - that is a font and pixels judgement and
# stays the visual one the old PTY10 made (the Roborazzi screenshot tests are where a font change would show).
#
# ---- row predicates: each row's verdict, pure, so tools/qa/term_text_selftest.sh can run every one of them on
# ---- evidence from a build with the node, a build without it, and the near misses in between, with no emulator.
t_lines() { # text needle -> how many lines are exactly needle
  printf '%s\n' "$1" | grep -cxF -- "$2" || true; }
t_occ() { # text needle -> how many times the fixed string occurs
  printf '%s\n' "$1" | grep -oF -- "$2" | wc -l; }
t_count() { # text -> how many non-empty lines
  printf '%s\n' "$1" | grep -c . || true; }
t_at() { # text needle -> 1-based line number of the first line that is exactly needle, 0 when absent
  printf '%s\n' "$1" | grep -nxF -- "$2" | head -1 | cut -d: -f1 | grep . || echo 0; }

tt0_ok() { # terminal text  marker -> the node carries text that did not exist before the action
  # A LINE COUNT WAS NOT A CLAIM. "The pane's node carries at least one line" is satisfied by the screen as it was
  # before the row typed anything - it is nearly TXT-OPEN read through a different node - so it could not fail on a
  # build where the node works and told nobody anything. The marker is typed by this row and counted twice (the echoed
  # command and its output), which no earlier screen can hold.
  { [ -n "$1" ] && [ "$(t_count "$1")" -ge 1 ] && [ "$(t_occ "$1" "$2")" -ge 2 ]; } && echo 1 || echo 0; }
tt1_ok() { # terminal text  marker -> exactly one line equal to the marker
  { [ "$(t_lines "$1" "$2")" = 1 ]; } && echo 1 || echo 0; }
tt2_ok() { # terminal text  first  second  third -> each appears once, in the order they were printed
  local a b c; a=$(t_at "$1" "$2"); b=$(t_at "$1" "$3"); c=$(t_at "$1" "$4")
  { [ "$(t_lines "$1" "$2")" = 1 ] && [ "$(t_lines "$1" "$3")" = 1 ] && [ "$(t_lines "$1" "$4")" = 1 ] \
    && [ "$a" -ge 1 ] && [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ]; } && echo 1 || echo 0; }
tt3_ok() { # terminal text  marker -> the marker is gone, the screen still holds the prompt, no unknown-command text
  # The non-empty check is load-bearing: on a build with no node the text is empty, and "the marker is absent" is then
  # true for the wrong reason. This is the row that replaced HF5, whose old form passed on a dump with no terminal text.
  { [ "$(t_count "$1")" -ge 1 ] && [ "$(t_occ "$1" "$2")" = 0 ] && [ "$(t_occ "$1" unknown)" = 0 ] \
    && [ "$(t_occ "$1" 'not found')" = 0 ] && [ "$(t_occ "$1" 'command not')" = 0 ]; } && echo 1 || echo 0; }
tt4_ok() { # terminal text -> THIS dump holds exactly one key print
  # Counted on 'Public key (copied)', the header line showKey prints once per invocation, NOT on 'ssh-rsa'. The key is
  # ~700 chars, about nine wrapped rows, so two prints overflow a 24-row screen and the first print's 'ssh-rsa' prefix
  # scrolls away while its body stays: counting the prefix counted 1 on a build that had printed the key twice (run
  # 47713520357, n4.xml). The header line is short, appears once per print, and stays on screen. A counter has to be
  # something that is still there when the row looks.
  #
  # ONE, NOT TWO, SINCE THE ROW TAKES TWO DUMPS: the screen is cleared before each key, so a correct build shows one
  # header in each dump and the "twice" is the conjunction over the two of them. This predicate kept asking for two in
  # one dump and so kept TXT4 red on every run after the split (47723039271, 47725381462, 47727432798) while the
  # evidence cell printed the right numbers beside it. A dump with two headers now means the clear between the keys did
  # not happen, which is a real failure and not a pass.
  { [ "$(t_occ "$1" 'Public key (copied)')" = 1 ]; } && echo 1 || echo 0; }
tt4_live() { # terminal text -> the pane answered as a shell, not as the toy prompt
  # The defect TXT4 was built around: before the fix, `key` ended the session and the second `key` went to the toy
  # prompt, which answers "Unknown command: key. Type help." That string is the signature of a dead session, and it is
  # what makes this row able to fail on the defect rather than only on a missing key.
  { [ "$(t_occ "$1" 'Unknown command')" = 0 ]; } && echo 1 || echo 0; }
tt5_ok() { # terminal text  last  first -> the newest line is there, the oldest is not, and the node is screen-sized
  # COUNTED, NOT MATCHED WHOLE-LINE, for the same reason TXT4 is: a line's boundaries are the last thing to settle, so an
  # exact-line match reads "absent" for a line that is on screen and glued to its neighbour. That cuts both ways here and
  # the false green is the worse one: with t_lines, the oldest line glued onto another line counted as "scrolled away",
  # which is the row's whole claim passing for a layout reason. t_occ cannot be fooled by where the breaks landed.
  # TWO, NOT ONE, for the newest line: the row types `echo L040`, so the marker is on screen twice when the line
  # printed - once in the echoed command and once as its output - and once if only the echo landed. On run 47725381462
  # this predicate asked for exactly one and went red on a screen that was right ("23 line(s), L040 x1" in the evidence
  # because the evidence still counted whole lines). The oldest line's check is 0, which no echo can satisfy.
  { [ "$(t_count "$1")" -le 60 ] && [ "$(t_occ "$1" "$2")" -ge 2 ] && [ "$(t_occ "$1" "$3")" = 0 ]; } && echo 1 || echo 0; }

# The verdict of a whole run: 0 when the rows held, non-zero otherwise. A function so the self-test can feed it
# results files it builds itself - the accounting is the one thing here no device run can test.
tt_bad() { # results.md  expect
  local f=$1 exp=$2 bad route
  case "$exp" in
    notext)
      # A control run is green only when the text rows came back RED and the route rows stayed GREEN.
      # A text row that is INVALID did not go red, it did not report at all, and a control leg that cannot show the
      # mutation red has not measured the mutation. Counted with the text rows that passed.
      bad=$(grep -cE '\| (TXT0|TXT1|TXT2|TXT3|TXT4|TXT5) \|.*\| (PASS|INVALID) \|' "$f" || true)
      route=$(grep -cE '\| (TXT-OPEN|TXT-ROUTE) \|.*\| FAIL \|' "$f" || true)
      echo "text rows that must have gone red on this build (PASS or INVALID): $bad; route rows that must have passed: $route" >&2
      echo $((bad + route))
      ;;
    *)
      grep -c '| FAIL |' "$f" || true
      ;;
  esac
}

tt_invalid() { # results.md -> rows that measured nothing or never ran: MANUAL with NO-SIGNAL in the evidence, or SKIP
  # MANUAL in the verdict column with 'NO-SIGNAL:' at the front of the evidence is how tools/qa's resn() writes a row
  # that measured nothing, and it is the only thing this script writes MANUAL for, so the two together are the signal.
  # INVALID counts here too: a screen never obtained is the same family as a condition never seen, and a run that
  # carries one is not green. It is not counted as a product failure - see resx.
  grep -cE '\| SKIP \||\| MANUAL \| NO-SIGNAL:|\| INVALID \|' "$1" || true; }
tt_written() { # results.md -> rows that carry a verdict. The header and the '---' separator are not rows: the first
  # population line this script printed said "written: 10" for eight rows because it counted every line starting '| '.
  # A population line that is itself uncounted is the same defect it exists to catch.
  grep -cE '^\| [^|]+ \| [^|]* \| (PASS|FAIL|MANUAL|SKIP) \|' "$1" || true; }

# Every row this script intends to write, in the order it writes them. The run compares this list with results.md at the
# end: a row that never got written is a SKIP row with a reason, not silence.
ROWS="TXT-OPEN TXT-ROUTE TXT0 TXT1 TXT2 TXT3 TXT5 TXT4"

# The self-test sources this file for the predicates alone. Everything below this line starts an emulator run.
if [ "${TT_PREDICATES_ONLY:-0}" = 1 ]; then return 0 2>/dev/null || exit 0; fi

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-term-text-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}

# THE DUMP HELPER IS QA'S, NOT THIS SCRIPT'S. A dump either returns the screen as it was when it was asked for or it
# returns nothing with a non-zero status and a reason: the device file is deleted before every attempt, the local file is
# emptied first, and what comes back must be non-empty, parse as a hierarchy, and be no older than the moment of the
# ask. That is what makes `dump_to NAME || ...` below mean something, and it is why this script no longer defines a dump
# of its own.
. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
anr_suppress "$OUT" setup || true
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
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
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
texts() { dump_to "$1" || return 0; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -v '^$'; }
rd()    { adb shell cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
rmf()   { for f in "$@"; do adb shell rm -f "/sdcard/Download/$f"; done; }
rdp()   { adb exec-out run-as $PKG cat "files/$1" 2>/dev/null | tr -d '\r'; }   # the shell's HOME is filesDir
rmp()   { for f in "$@"; do adb shell run-as $PKG rm -f "files/$f" >/dev/null 2>&1; done; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res()   { # a row that could not read its screen has no reading of the feature: dump.inc.sh records the last dump's
  # outcome, and counting zero nodes off an empty file is not the product's answer (run 48167159951).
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
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id what reason -> the row measured nothing; this is NOT a product failure and NOT a pass
  # MANUAL in the verdict column with 'NO-SIGNAL: ...' at the front of the evidence is the shape tools/qa's own resn()
  # writes (bracket_rows.sh, gap_rows.sh, fling_probe.sh). This script writes the verdict the harness already writes
  # rather than a fourth one: a second name for one verdict is how a ledger counts the same row twice.
  local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || { dump_last_ok && r=FAIL; }; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL: $3"; row_window_close; }
resx() { # id what dumpname reason -> the screen was never obtained
  # INVALID IS ITS OWN VERDICT: a condition never seen is NO-SIGNAL, a screen never obtained is INVALID, and neither is
  # green. It is not a product failure either, so the rows that did read a screen keep the verdicts they earned.
  local r=INVALID;
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | INVALID: the dump $3 could not be certified - $4 |" >> "$OUT/results.md"; echo "$1 $r $3 $4"; row_window_close; }
rowdump() { # id dumpname what -> the pane's text on stdout, or the row written INVALID and a non-zero status
  local id=$1 name=$2 what=$3 t
  dump_row "$id"
  if t=$(termtext "$name"); then printf '%s' "$t"; return 0; fi
  resx "$id" "$what" "$name" "$(dump_reason)"
  return 1; }

# The terminal's visible text, off the pane's own node. Empty when the build has no such node, which is exactly what
# the control build looks like: the rows then fail instead of passing on a screenshot nobody read.
termtext() { # dump-name -> the pane's text, or a non-zero status when there is no certified screen
  dump_to "$1" || return 1
  python3 - "$OUT/$1.xml" <<'PYX'
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer(r'<node [^>]*>', x):
    n = m.group(0)
    if 'class="app.keyport.ide.TerminalPane"' not in n:
        continue
    d = re.search(r'content-desc="([^"]*)"', n)
    sys.stdout.write(html.unescape(d.group(1)) if d else '')
    sys.exit(0)
PYX
}

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# ---- TXT-OPEN: the route every text row rides on. Reads the Compose header, not the pane's node, so it passes on a
# ---- build without the node and a red text row can be blamed on the node rather than on the terminal not opening.
fresh clear; ctrl j; sleep 4
if dump_to open; then
  H=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/open.xml" | head -1)
  res TXT-OPEN "Ctrl+J opens the terminal panel (header '${H:-none}')" $([ -n "$H" ] && echo 1 || echo 0) "open.xml"
else resx TXT-OPEN "Ctrl+J opens the terminal panel" open "$(dump_reason)"; fi

# ---- TXT-ROUTE: the terminal takes typed input and its shell runs the command. A file in the app's own files dir,
# ---- read back with run-as, so this row is independent of the node: it is the second route row the control run leans
# ---- on. It writes to HOME (~ = context.filesDir, where the shell starts) and not to /sdcard/Download: that path came
# ---- back empty on run 47713520357 and a path the app may not be allowed to write proves nothing about the shell.
NONCE=$(date +%s)
rmp tt_route.txt
# ABSOLUTE, inside the app's own data dir - not '~/'. On run 47715576660 the screen showed the command and a fresh
# prompt, and files/tt_route.txt did not exist afterwards: a tilde is expanded only by a shell that set HOME, and this
# row is about the shell taking typed input, not about which directory HOME names. The retry is for the other half of
# that run - the same command landed on the mutated build and not on the feature build, so the row was racing a shell
# that was still starting. Typing the same line twice is harmless; the attempt count goes in the evidence.
ATT=0; R=""
while [ "$ATT" -lt 3 ]; do
  ATT=$((ATT+1)); line "echo TTSHELL > /data/data/$PKG/files/tt_route.txt"; sleep 3
  R=$(rdp tt_route.txt); [ "$R" = TTSHELL ] && break
done
if T=$(rowdump TXT-ROUTE nr "the terminal's shell runs a typed command"); then
  TOY=$(t_occ "$T" 'Unknown command')
  if [ "$R" = TTSHELL ]; then res TXT-ROUTE "the terminal's shell runs a typed command (files/tt_route.txt says 'TTSHELL', attempt $ATT)" 1 "nr.xml files/tt_route.txt"
  elif [ "$TOY" -ge 1 ]; then resn TXT-ROUTE "the terminal's shell runs a typed command" "the pane answered from the toy prompt ('Unknown command' on screen), so no shell ran the command and the file was never written"
  else res TXT-ROUTE "the terminal's shell runs a typed command (files/tt_route.txt says '${R:-nothing}' after $ATT attempt(s))" 0 "nr.xml files/tt_route.txt"; fi
fi

# ---- TXT0: the node itself, and now with something of its own to say. The row types a nonce and requires the pane's
# ---- node to carry it: text that did not exist before the action, on the node that is the whole subject of this script.
T0="TXT0OK$NONCE"
line "echo $T0"; sleep 3
if T=$(rowdump TXT0 n0 "the pane exposes its visible text on its own accessibility node"); then
  N=$(t_count "$T"); O0=$(t_occ "$T" "$T0")
  res TXT0 "the pane exposes its visible text on its own accessibility node (${N} line(s) read, marker x$O0 counted as command+output)" $(tt0_ok "$T" "$T0") "n0.xml"
fi

# ---- TXT1 (was PTY0a): one clean line, not two and not none.
fresh clear; ctrl j; sleep 4
M1="TXT1OK$NONCE"; line "echo $M1"; sleep 3
if T=$(rowdump TXT1 n1 "echo typed right after the terminal opens gives exactly ONE clean line of output"); then
  C=$(t_lines "$T" "$M1")
  res TXT1 "echo typed right after the terminal opens gives exactly ONE clean line of output ('$M1' x$C)" $(tt1_ok "$T" "$M1") "n1.xml"
fi

# ---- TXT2 (was PTY10, the content half): three commands accumulate in the order they were run.
A="TXT2A$NONCE"; B="TXT2B$NONCE"; C="TXT2C$NONCE"
line "echo $A"; sleep 1; line "echo $B"; sleep 1; line "echo $C"; sleep 2
if T=$(rowdump TXT2 n2 "after shell work the visible text holds the last three outputs, once each, in the order they ran"); then
  res TXT2 "after shell work the visible text holds the last three outputs, once each, in the order they ran" $(tt2_ok "$T" "$A" "$B" "$C") "n2.xml"
fi

# ---- TXT3 (was HF5): 'clear' actually empties the screen. The marker is what makes this a row: before the node existed
# ---- the old row only looked for the words 'unknown'/'not found' in a dump that had no terminal text at all, so it
# ---- passed on any build. Now it can see both the error text and the screen it was supposed to clear.
M3="TXT3MARK$NONCE"; line "echo $M3"; sleep 2
if T=$(rowdump TXT3 n3a "'clear' empties the screen"); then
  BEFORE=$(t_occ "$T" "$M3")
  line "clear"; sleep 3
  if T=$(rowdump TXT3 n3 "'clear' empties the screen"); then
    AFTER=$(t_occ "$T" "$M3"); CLEAN=$(tt3_ok "$T" "$M3")
    # The marker has to have been on screen first, or "it is gone" proves nothing about clear.
    res TXT3 "'clear' empties the screen (marker before x$BEFORE, after x$AFTER) and prints no unknown-command text" \
      $([ "$BEFORE" -ge 1 ] && [ "$CLEAN" = 1 ] && echo 1 || echo 0) "n3a.xml n3.xml"
  fi
fi

# ---- TXT5: the node is the VISIBLE REGION, not the scrollback. 40 lines through a 24-row screen: the newest is on
# ---- screen, the oldest has scrolled out of the node, and the node is screen-sized rather than transcript-sized.
# ---- The lines come from 40 typed `echo`s, not from `cat`: the shell may be a toy prompt with no cat, and the first
# ---- version of this row used `cat /data/local/tmp/tt200.txt` and measured nothing (run 47713520357: "Unknown command:
# ---- cat"). Plain echo works in the shell and needs no file, no push and no applet.
for n in $(seq -w 1 40); do line "echo L0$n"; done; sleep 4
if T=$(rowdump TXT5 n5 "the node is the visible region, not the scrollback"); then
  L=$(t_count "$T"); TOY=$(t_occ "$T" 'Unknown command')
  if [ "$TOY" -ge 1 ]; then resn TXT5 "the node is the visible region, not the scrollback" "the pane answered from the toy prompt ('Unknown command' on screen): no shell echoed the 40 lines, so the scrollback bound was never exercised"
  else res TXT5 "the node is the visible region, not the scrollback (${L} line(s), L040 x$(t_occ "$T" L040) counted as command+output, L001 x$(t_occ "$T" L001))" $(tt5_ok "$T" L040 L001) "n5.xml"; fi
fi

# ---- TXT4 (was SH-1-key): 'key' twice in the SAME tab prints the public key twice AND leaves the shell alive.
# ---- The second half is the defect this row exists for. `key` is an rc function that prints an OSC 2 title;
# ---- onTitleChanged turned it into `leaveShell(); run("key")`, which finished the PTY and replaced it with the toy
# ---- emulator - so the key printed, the session was already gone, and the next `key` answered "Unknown command: key.
# ---- Type help." Counting headers alone cannot tell that apart from a working shell.
# ----
# ---- TWO DUMPS, NOT ONE, because one dump cannot hold two prints. The node is the VISIBLE REGION (TXT5 is the row that
# ---- proves it), a key is about nine wrapped rows, and two prints plus the echoed commands overflow a 23-row screen:
# ---- on run 47719597552 the second print pushed the first header off the top and the row counted x1 on a build where
# ---- both keys had printed - the same shape as the 'ssh-rsa' counter that counted one key when two had been printed.
# ---- So the screen is cleared before each key and each print gets a dump of its own: a header in BOTH dumps is two
# ---- prints, each visible, with no arithmetic about how much scrollback a screen holds.
# ---- AND THE SHELL HAS TO STILL BE THERE. After the second key the row types a plain `echo TXT4ALIVE` and requires
# ---- that line on screen: a shell that is gone cannot answer it, and the toy prompt answers it with "Unknown command".
# ---- A typed echo is the idiom TXT1 and TXT5 already use, and it needs no shell variable: an earlier version of this
# ---- probe typed `echo KPN=$KP_N` and NOT ONE LINE of it reached the screen on run 47721483895, on a leg where the
# ---- shell was demonstrably alive - not "KPN=2" and not even an empty "KPN=". So that probe measured the typing, not
# ---- the shell. The marker is typed twice at most, and the second attempt is a retry for exactly that reason.
# ---- CANDIDATE FINDING, NOT CHASED HERE (run 47723039271, n4c.xml): on the twin leg the node's text held the key print,
# ---- the echoed `echo TXT4ALIVE` and its output as ONE line, padded to the right of the key, and a dump three seconds
# ---- later had them on separate lines. Either the node lags the layout after a long wrapped print, or the emulator really
# ---- held one un-terminated line at that instant - one snapshot cannot tell those apart. It is recorded because a screen
# ---- reader would read that merged run; if a second run shows it, it is a question about the node rather than about a row.
line "clear"; sleep 2; line "key"; sleep 6
if T1=$(rowdump TXT4 n4a "'key' twice in one tab prints the key twice and the shell still answers"); then
  K1=$(t_occ "$T1" 'Public key (copied)'); TOY1=$(t_occ "$T1" 'Unknown command')
  line "clear"; sleep 2; line "key"; sleep 6
  if T=$(rowdump TXT4 n4 "'key' twice in one tab prints the key twice and the shell still answers"); then
    K2=$(t_occ "$T" 'Public key (copied)'); TOY=$(t_occ "$T" 'Unknown command')
    # COUNTED, NOT MATCHED WHOLE-LINE, and the count is 2 because the marker appears twice when the shell answers: once
    # in the echoed command line and once in its output. On run 47723039271 attempt 1 the two were on the SAME line - the
    # key print's 654-char line had not been terminated when the node was read, so "keyport$ echo TXT4ALIVE" and its
    # output were appended to the tail of the key's line and a whole-line match saw nothing, while the shell had plainly
    # answered. An occurrence count is blind to where the line boundaries are. It also cannot pass on the echo alone: a
    # dead session or a toy prompt shows the typed command once and answers "Unknown command", so 1 is not a pass and 0
    # means the typing did not land. GLUED is not a verdict, it is the observation: how many marker rows carried other
    # text, which is what the merged-line snapshot looks like from the outside.
    line "echo TXT4ALIVE"; sleep 3
    if T2=$(rowdump TXT4 n4c "'key' twice in one tab prints the key twice and the shell still answers"); then
      A=$(t_occ "$T2" 'TXT4ALIVE'); ATT=1
      # THE ATTEMPT COUNT IS PART OF THE VERDICT, not an aside. A retry that is what makes the marker appear has
      # absorbed the defect this probe exists to catch: a build that drops a keystroke would go green on the second try.
      if [ "$A" -lt 2 ]; then
        ATT=2; line "echo TXT4ALIVE"; sleep 3
        if T2=$(rowdump TXT4 n4d "'key' twice in one tab prints the key twice and the shell still answers"); then
          A=$(t_occ "$T2" 'TXT4ALIVE')
          GLUED=$(printf '%s\n' "$T2" | grep -F 'TXT4ALIVE' | awk 'length($0) > 40' | wc -l)
          res TXT4 "'key' twice in one tab prints the key twice (header x$K1 then x$K2 in two dumps) and the shell still answers (marker x$A on attempt $ATT: 2 = echoed command plus its output, 1 = the echo only; marker rows shared with other text x$GLUED, toy-prompt answers x$((TOY1+TOY)))" \
            $([ "$(tt4_ok "$T1")" = 1 ] && [ "$(tt4_ok "$T")" = 1 ] && [ "$(tt4_live "$T1")" = 1 ] && [ "$(tt4_live "$T")" = 1 ] \
               && [ "$(tt4_live "$T2")" = 1 ] && [ "$A" -ge 2 ] && echo 1 || echo 0) "n4a.xml n4.xml n4c.xml n4d.xml"
        fi
      else
        GLUED=$(printf '%s\n' "$T2" | grep -F 'TXT4ALIVE' | awk 'length($0) > 40' | wc -l)
        res TXT4 "'key' twice in one tab prints the key twice (header x$K1 then x$K2 in two dumps) and the shell still answers (marker x$A on attempt $ATT: 2 = echoed command plus its output, 1 = the echo only; marker rows shared with other text x$GLUED, toy-prompt answers x$((TOY1+TOY)))" \
          $([ "$(tt4_ok "$T1")" = 1 ] && [ "$(tt4_ok "$T")" = 1 ] && [ "$(tt4_live "$T1")" = 1 ] && [ "$(tt4_live "$T")" = 1 ] \
             && [ "$(tt4_live "$T2")" = 1 ] && [ "$A" -ge 2 ] && echo 1 || echo 0) "n4a.xml n4.xml n4c.xml n4d.xml"
      fi
    fi
  fi
fi

kill $LCPID 2>/dev/null
# POPULATION, stated before the verdicts are read: a report that lists the rows that ran and stays quiet about the rest
# cannot be told apart from a full pass.
MISSING=0
for r in $ROWS; do
  grep -q "| $r |" "$OUT/results.md" || { echo "| $r | declared, never written | SKIP | the run ended before this row; see the rows above it |" >> "$OUT/results.md"; MISSING=$((MISSING+1)); row_window_close; }
done
{ echo; echo "Declared rows: $(echo $ROWS | wc -w); written: $(tt_written "$OUT/results.md"); skipped: $MISSING; invalid: $(grep -c '| INVALID |' "$OUT/results.md" || true)"; } >> "$OUT/results.md"
# THE INVALID ROWS ARE NAMED, NOT COUNTED. A count tells a reader the run is not green; it does not tell them which
# screens were never obtained or why, and that is the difference between "the device flaked" and "the row is broken".
if grep -q '| INVALID |' "$OUT/results.md"; then
  { echo; echo "INVALID rows - the screen was never obtained, so these rows measured nothing (not a product failure):"
    grep '| INVALID |' "$OUT/results.md" | sed -E 's/^\| ([^ ]+) \|.*\| INVALID \| (.*) \|$/  \1 - \2/'; } >> "$OUT/results.md"
fi
cat "$OUT/results.md"
# A DUMP FAILURE IS INVALID FOR ITS ROW, NOT FOR THE RUN. Every dump goes through rowdump, which writes that row INVALID
# with the helper's own reason and leaves every other row's verdict alone: one flaky dump must not throw away the rest of
# the evidence, and the run must not go red for a flake rather than for the product. What voids the run is LAUNDERING -
# a verdict computed from a screen the helper could not certify. That is the invariant worth failing on, and it is also
# the backstop for a row added later that reads a dump without going through rowdump.
DUMPLOG=${DUMP_STATS:-$OUT/dump-stats.txt}
LAUNDER=0
if [ -s "$DUMPLOG" ]; then
  for r in $(grep 'outcome=FAIL' "$DUMPLOG" 2>/dev/null | sed 's/^row=\([^ ]*\).*/\1/' | sort -u); do
    if grep -qE "^\| $r \| .* \| (PASS|FAIL) \|" "$OUT/results.md"; then
      LAUNDER=$((LAUNDER+1))
      sed -i -E "s/^\| $r \| (.*) \| (PASS|FAIL) \| (.*) \|$/| $r | \1 | INVALID | a verdict was computed from a dump the helper could not certify; see dump-stats.txt |/" "$OUT/results.md"
    fi
  done
fi
if [ "$LAUNDER" -gt 0 ]; then
  { echo; echo "INVALID RUN: $LAUNDER row(s) carried a verdict computed from a dump the helper could not certify; they are rewritten INVALID above. $(dump_stats)"; } | tee -a "$OUT/results.md"
  exit 2
fi
BAD=$(tt_bad "$OUT/results.md" "$EXPECT")
EMPTY=$(tt_invalid "$OUT/results.md")
echo "rows that must not have failed: $BAD; rows that measured nothing: $EMPTY"
[ "$BAD" = 0 ] || exit 1
# A row that measured nothing is not a product failure and not a pass: the run is invalid (exit 2) so it can never be
# read as green, and the evidence cell says why.
[ "$EMPTY" = 0 ] || exit 2

#!/usr/bin/env bash
# TWO FACTS ABOUT THIS TERMINAL PANE, read from the pane itself, after a project folder is open.
#
# WHY. Run 49079360483's control leg stopped on the granted root, before any root switch, with the pane showing
#   keyport$ cat flow.py
#   keyport$
#   keyport$
# - the command echoed, the prompt came back, and nothing else was drawn. On the same build and the same emulator a
# fresh session draws stdout normally: PTY0a shows "keyport$ echo hi" followed by "hi". So the silence is not the pane's
# general ability to draw. Two separable questions remain, and this probe asks each one on its own line:
#   LS-SHOWN   what it lists there, which is the same fact from the other side
#   ERR-SHOWN  whether a failing command's message reaches the pane at all, because a cwd that is not the project root
#              would make 'cat flow.py' fail with a message, and a pane that does not draw stderr would show nothing
# This probe states what it sees. It does not decide the cwd row and it does not call the silence a rendering defect.
# PWD-SHOWN IS GONE, DELETED RATHER THAN RENAMED. It ran `pwd` and passed if ANY absolute path appeared in the pane, so it
# passed on /storage/emulated/0/Documents/KpFlow while CWD-AFTER in term_cwd_identity.sh fails on that exact string - the
# same path in a PASS evidence cell here and a FAIL sentence there, and the PASS cell is the one a reader meets first. It
# anchored on a shape (^/[^ ]*) where the two rows beside it anchor on their fixtures (flow.py, inner.py) and on an error
# vocabulary, so it added no coverage; the cwd fact is asserted once, strictly, by CWD-AFTER.
#
# The folder is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: term_pane_facts.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-pane-facts-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/panel.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

CTRL=113; SHIFT=59; ENTER=66; DOWN=20
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$HERE/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; esac; adb shell input keyevent "$1"; }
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
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(LS-SHOWN ERR-SHOWN)
FEAT=(
 'the shell lists what it sees: ls prints the folder contents in the pane'
 'a failing command message reaches the pane: cat of a name that does not exist draws its error line')
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do resn "${ROWS[$i]}" "${FEAT[$i]}" "not run: the session stopped at $1"; done
  return 1; }
PROBE_WHY=""
probe() { # $1 = dump name : 0 with a certified dump, 1 with PROBE_WHY naming what the attempt hit
  # THE REASON IS THE TREE'S OWN DUMP'S, WORD FOR WORD. This file carried its own three-attempt loop and then one bare
  # `uiautomator dump --compressed`, and when uiautomator printed nothing its whole diagnosis was "(exit 137): " with
  # nothing after the colon - the sentence that sent two lanes to a picker that was on screen and correct on 2026-12-25.
  # lib/dump.inc.sh already retries, asks for --compressed once when the plain dump comes back empty, and names the exit
  # status, the elapsed seconds, the attempt and whether the command said anything at all. So this asks it, and keeps
  # the two names its callers read: PROBE_WHY for the sentence, and the return code for the branch.
  PROBE_WHY=""
  if dump_to "$1"; then return 0; fi
  PROBE_WHY="$(dump_reason)"
  return 1
}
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
# THE PANE'S OWN TEXT, WRITTEN TO A FILE SO THE ROW CAN BE READ WITHOUT TRUSTING THE JUDGEMENT THAT MADE IT.
pane_to_file() { # name
  dump "$1" >/dev/null 2>&1
  pane_state "$1"
  printf '%s\n' "$PANE_TEXT" > "$OUT/$1.pane.txt"
  PANE_CLASS
}
# THE PANEL TAKES A MOMENT TO APPEAR, AND A PANE THAT IS NOT THERE YET IS NOT A SHELL THAT DID NOT ANSWER. idle_wait returns
# 2 on the first read that finds no TerminalPane node, so it has to be given a panel to read first (run 49081180751 read
# the all-files dialog instead of a terminal).
wait_pane() { # name, seconds : 0 when a TerminalPane node published text
  local name=$1 n=${2:-12} i=0
  while [ "$i" -lt "$n" ]; do
    i=$((i+1))
    dump "$name" >/dev/null 2>&1
    pane_state "$name"
    case "$PANE_CLASS" in text|content-desc) return 0 ;; esac
    sleep 1
  done
  return 1
}

# A FIXED SNAPSHOT IS NOT A MEASUREMENT: the pane draws when it draws, so every fact below is polled for, bounded, and the
# last pane text is kept whatever the outcome so a miss can be read rather than guessed at.
wait_pane_pattern() { # name, basic-regex, seconds : 0 when the pane published a line matching
  local name=$1 pat=$2 n=${3:-12} i=0
  while [ "$i" -lt "$n" ]; do
    i=$((i+1))
    dump "$name" >/dev/null 2>&1
    pane_state "$name"
    case "$PANE_CLASS" in
      text|content-desc) printf '%s\n' "$PANE_TEXT" > "$OUT/$name.pane.txt"; printf '%s' "$PANE_TEXT" | grep -q -- "$pat" && return 0 ;;
    esac
    sleep 1
  done
  return 1
}

# THE APP'S OWN ALL-FILES DIALOG, DISMISSED AS SETUP AND NEVER ANSWERED WITH ITS ALLOW - the same convention the other
# fixtures in this tree use (arabic_ime_rows.sh, gap_rows.sh, caret_rows.sh). It appears when the app first needs a real
# path, which is after the fixture has started, so it is checked before each chord that needs the app rather than once.
skipaf() { # 0 when no dialog is up or it is gone afterwards; 1 only when it is still there
  probe af 2>/dev/null || return 0
  xml_has af 'Allow all files access' || return 0
  # THE BUTTON IS TAPPED WHEN IT IS THERE AND BACK DISMISSES IT WHEN IT IS NOT. Run 49084523868 reported "the dialog is up
  # and the tap on NOT NOW did not land" while its own stop screenshot is the Welcome screen with no dialog: the message
  # named the wrong cause, because a failed probe or a missing label and a refused tap all returned the same 1.
  if control_tap afn 'NOT NOW'; then sleep 2; else adb shell input keyevent 4; sleep 2; fi
  probe af2 2>/dev/null || return 0
  if xml_has af2 'Allow all files access'; then SKIPAF_WHY="the all-files dialog is still up after NOT NOW and Back"; return 1; fi
  printf 'setup: the all-files dialog was dismissed\n' >> "$OUT/setup.txt"
  return 0
}

run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb shell settings put global window_animation_scale 0
  adb shell settings put global transition_animation_scale 0
  adb shell settings put global animator_duration_scale 0
  { adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; exit_trap_add 'kill "$LOGPID" 2>/dev/null || true'   # appended: a plain trap here would take the exit chain out of the path
  anr_suppress "$OUT" setup || true
  local dir=/sdcard/Documents/KpFlow
  local sub=$dir/sub
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }

  # THE ALL-FILES GRANT GOES IN AFTER THE CLEAR AND BEFORE THE APP STARTS. `pm clear` revokes the appop, and without it the
  # app answers its own first real-path need with an "Allow all files access?" dialog that sits on top of everything: it
  # ate Ctrl+J in run 49081874697 (no terminal at all) and held focus on its own button in 49081876267. This is the one
  # place in this script where the clear and the grant happen, and the read-back is kept so an appop that did not land is
  # visible in setup.txt instead of being guessed at.
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  { printf 'appops after clear: %s
' "$(storage_grant)"; } >> "$OUT/setup.txt"
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4

  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift o; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { _ct=$?; blocked picker "the tap on KpFlow did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked picker "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker-confirm "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3; fi

  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  ensure_panel pane-open 4 || { blocked open "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  wait_pane pane-open 12 || { blocked open "no TerminalPane node appeared within 12s of Ctrl+J, so there was no terminal to read (see pane-open.xml)"; return 1; }
  idle_wait pane-open 15; local irc=$?
  [ "$irc" != 0 ] && { blocked open "the terminal pane could not be read after Ctrl+J (idle_wait exit $irc)"; return 1; }

  # ---- 1. ls ------------------------------------------------------------------------------------------
  STAGE=0
  vline "ls" || { blocked ls "the command never reached the shell's input line: ${TV_WHY:-no reason}"; return 1; }
  wait_pane_pattern ls 'flow.py\|inner.py' 12 || true
  [ -s "$OUT/ls.pane.txt" ] || pane_to_file ls >/dev/null
  frame ls
  if ! grep -q 'flow.py\|inner.py' "$OUT/ls.pane.txt"; then
    blocked ls "ls drew neither flow.py nor inner.py in the pane: the pane holds '$(tr '\n' '|' < "$OUT/ls.pane.txt" | cut -c1-200)' (ls.pane.txt)" fail
    return 1
  fi
  res LS-SHOWN "${FEAT[0]}" 1 "ls.pane.txt ls.png (the pane listed the folder contents)"

  # ---- 2. a failing command's message ------------------------------------------------------------------
  STAGE=1
  vline "cat nosuchname-xyz" || { blocked err "the command never reached the shell's input line: ${TV_WHY:-no reason}"; return 1; }
  wait_pane_pattern err 'No such file\|no such file\|not found\|Not found\|cannot\|Cannot' 12 || true
  [ -s "$OUT/err.pane.txt" ] || pane_to_file err >/dev/null
  frame err
  if ! grep -qi 'no such file\|not found\|cannot' "$OUT/err.pane.txt"; then
    blocked err "a command that must fail drew no message in the pane: the pane holds '$(tr '\n' '|' < "$OUT/err.pane.txt" | cut -c1-200)' (err.pane.txt)" fail
    return 1
  fi
  res ERR-SHOWN "${FEAT[1]}" 1 "err.pane.txt err.png (the failing command's message was drawn)"
  return 0
}
run_flow

# THE RUN'S EXIT COMES FROM lib/exit_tail.inc.sh, SOURCED LAST. This script used to end at run_flow and exit 0 whatever
# its ledger held: a NO-SIGNAL row was written and the run was green, which is the one thing a row that measured nothing
# must never be. The tail is sourced after run_flow so every row is written before it judges, and it is one line because
# the policy lives in one file: NO-SIGNAL (unbought), INVALID, PRECONDITION and a run with no PASS row exit 2 here.
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"

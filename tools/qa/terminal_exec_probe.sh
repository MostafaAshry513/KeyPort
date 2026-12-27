#!/usr/bin/env bash
# DOES THE SHELL EXECUTE WHAT IS TYPED, AND WHERE DOES A RELATIVE WRITE LAND - read from the DEVICE, not from the pane.
#
# WHAT THIS SCRIPT IS ALLOWED TO CONCLUDE, AND WHAT IT IS NOT. A missing file in the shared test folder has three
# different causes, and this probe separates them before it says anything about the working directory:
#   1. the shell never ran the typed command          -> TEP-WITNESS, which needs no shared folder at all
#   2. the shell cannot write the shared test folder  -> TEP-ACCESS, the precondition for rows 3 and 4
#   3. the relative write landed somewhere else       -> TEP-CWD-ROOT and TEP-CWD-SUB, which is the question
# The earlier version of this probe reused one filename (probe-rel.txt) for two stages. Stage 2 left that file in the
# granted root, so stage 3's "did it land in the root?" check found the stage-2 leftover and would have called a correct
# cwd a failure. Run 49079835794 did not reach the question at all (it read an unreadable pane as an unanswered shell,
# because the pane reader's dump helper was never included). Every stage below writes its OWN file, named with a tag from
# the run, and every destination is proven absent before the command that is supposed to create it.
#
# The folder is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: terminal_exec_probe.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-term-exec-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
# term_verified.inc.sh reads the terminal node through dump(), and ready.inc.sh deliberately does NOT define one. Run
# 49079835794 stopped at TEP-EXEC with "the terminal did not reach a prompt (exit 2)" while its logcat shows the shell
# starting ("term: shell started ok=true after=387"): nothing wrote tep-open.xml, so an unreadable pane was read as an
# unanswered shell. A missing dump is not a terminal that has not answered.
. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/panel.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/type_verified.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/term_verified.inc.sh"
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
. "$(cd "$(dirname "$0")" && pwd)/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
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
ROWS=(TEP-WITNESS TEP-ACCESS TEP-CWD-ROOT TEP-CWD-SUB)
FEAT=(
 'a typed command runs and writes into the app own files directory, so this run can tell a shell that did not execute from a file that landed elsewhere'
 'the shell can write the shared test folder with the permissions this test already grants, so a missing file there can be read as something other than a permission refusal'
 'on the granted root a relative write lands in that root: the stage file appears there and holds the fixture line'
 'after the keyboard root switch a relative write lands in the child folder: the stage file appears there and not in the granted root')
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do resn "${ROWS[$i]}" "${FEAT[$i]}" "not run: the session stopped at $1"; done
  return 1; }
PROBE_WHY=""
probe() { local name=$1 i=0
  PROBE_WHY=""
  while [ "$i" -lt 3 ]; do i=$((i+1)); if _fresh_dump "$name"; then return 0; fi; PROBE_WHY="${_FRESH_DUMP_WHY:-no reason}"; sleep 1; done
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
dev_read() { adb exec-out cat "$1" 2>/dev/null | tr -d '\r'; }
dev_has() { adb shell "test -f $1" >/dev/null 2>&1; }
# THE APP'S OWN FILES DIRECTORY IS MODE 0700, so `adb shell test -f /data/user/0/<pkg>/files/x` is refused and reads as
# "the file is not there" whatever the app wrote. Run 49080802799 stopped at TEP-WITNESS on exactly that: the check could
# not see a directory it was never allowed to look at. These go through run-as, which is what can see it.
app_has() { adb shell run-as "$PKG" test -f "$1" >/dev/null 2>&1; }
app_read() { adb exec-out run-as "$PKG" cat "$1" 2>/dev/null | tr -d '\r'; }
app_rm() { adb shell run-as "$PKG" rm -f "$1" >/dev/null 2>&1; }
wait_app() { local p=$1 n=${2:-10} i=0; while [ "$i" -lt "$n" ]; do i=$((i+1)); app_has "$p" && return 0; sleep 1; done; return 1; }
# A DESTINATION IS PROVEN EMPTY BEFORE THE COMMAND THAT SHOULD FILL IT. A leftover file from an earlier stage is
# indistinguishable from a write this stage made, which is how the previous version could have called a correct cwd wrong.
clear_path() { # path : 0 when the path is absent afterwards, 1 when it is still there
  adb shell rm -f "$1" >/dev/null 2>&1
  dev_has "$1" && return 1
  return 0
}
wait_path() { # path, seconds : 0 as soon as the file exists
  local p=$1 n=${2:-10} i=0
  while [ "$i" -lt "$n" ]; do i=$((i+1)); dev_has "$p" && return 0; sleep 1; done
  return 1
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
  local TAG; TAG=$(date -u +%H%M%S)
  local W=/data/user/0/$PKG/files/witness-$TAG.txt
  local A=$dir/access-$TAG.txt
  local R=$dir/cwdroot-$TAG.txt
  local S=$sub/cwdsub-$TAG.txt
  local S2=$dir/cwdsub-$TAG.txt
  local P1=/data/user/0/$PKG/files/pid1-$TAG.txt
  local P2=/data/user/0/$PKG/files/pid2-$TAG.txt
  { printf 'tag=%s\nwitness=%s\naccess=%s\ncwd_root=%s\ncwd_sub_child=%s\ncwd_sub_root=%s\n' "$TAG" "$W" "$A" "$R" "$S" "$S2"; } > "$OUT/paths.txt"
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

  # ---- 0. the witness: does a typed command run and write at all, with no shared folder in the question -----------
  STAGE=0
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  ensure_panel pane-open 4 || { blocked open "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  wait_pane pane-open 12 || { blocked witness "no TerminalPane node appeared within 12s of Ctrl+J, so there was no terminal to read (see pane-open.xml)"; return 1; }
  idle_wait tep-open 15; local irc=$?
  [ "$irc" != 0 ] && { blocked witness "the terminal pane could not be read after Ctrl+J (idle_wait exit $irc), so nothing here says whether the shell answered"; return 1; }
  adb shell run-as "$PKG" true >/dev/null 2>&1 || { blocked witness "run-as does not work for $PKG on this device, so the app's own files directory cannot be read and the witness cannot be measured this way"; return 1; }
  # A KNOWN-PRESENT FILE FIRST, AND THE RAW RESULT OF THE CHECK. Existence was being asked as the adb shell user while the
  # content was read as the app, so a refusal could read as absence. run-as creates this file with the app identity and the
  # check that follows has to find it; the raw command output is kept so an access error cannot be read as absence.
  # THE REDIRECT HAS TO HAPPEN INSIDE THE APP-IDENTITY SHELL. Written as `run-as $PKG sh -c "echo ... > f"` the device
  # shell applies the redirect as the adb user, the write is refused, and the check below then reads "absent" for a file
  # that was never created (run 49081873072, access-check.txt "rc=1" with no error).
  adb shell "run-as $PKG sh -c 'echo PRESENT > files/control-$TAG.txt'" >/dev/null 2>&1
  { adb shell "run-as $PKG test -f files/control-$TAG.txt; echo rc=\$?" 2>&1 | tr -d '\r'; } > "$OUT/access-check.txt"
  grep -q 'rc=0' "$OUT/access-check.txt" || { blocked witness "the identity this check uses cannot see a file it just created with the app identity, so absence cannot be told from an access error (access-check.txt)"; return 1; }
  app_rm "files/control-$TAG.txt"
  app_rm "files/witness-$TAG.txt"
  app_has "files/witness-$TAG.txt" && { blocked witness "a leftover files/witness-$TAG.txt was still in the app's storage after rm, so a write cannot be told from a leftover"; return 1; }
  vline "echo WITNESSOK > $W" || { blocked witness "the command never reached the shell's input line: ${TV_WHY:-no reason}"; return 1; }
  if ! wait_app "files/witness-$TAG.txt" 10; then
    blocked witness "no files/witness-$TAG.txt appeared in the app's own storage within 10s of a typed command (checked through run-as), so this run cannot tell whether the shell executed anything, and it says nothing about the shared folder"
    return 1
  fi
  printf '%s\n' "$(app_read "files/witness-$TAG.txt")" > "$OUT/witness.txt"
  grep -q WITNESSOK "$OUT/witness.txt" || { blocked witness "the witness file exists but does not hold the line the command wrote: '$(tr -d '\n' < "$OUT/witness.txt")'"; return 1; }
  res TEP-WITNESS "${FEAT[0]}" 1 "witness.txt (read back through run-as from the app's own files directory)"

  # ---- 1. the precondition: can the shell write the shared test folder at all? ------------------------------------
  STAGE=1
  clear_path "$A" || { blocked access "a leftover $A was still on the device after rm"; return 1; }
  vline "echo SHAREDOK > $A" || { blocked access "the command never reached the shell's input line: ${TV_WHY:-no reason}"; return 1; }
  if ! wait_path "$A" 10; then
    blocked access "the shell could not write $A with the permissions this test already grants, so a missing file in that folder cannot be read as a cwd or execution finding; the precondition is unmet and the two rows below are not measured"
    return 1
  fi
  printf '%s\n' "$(dev_read "$A")" > "$OUT/access.txt"
  res TEP-ACCESS "${FEAT[1]}" 1 "access.txt (an absolute write into the shared test folder, read back with adb)"

  # ---- 2. where does a RELATIVE write land on the granted root? ---------------------------------------------------
  STAGE=2
  clear_path "$R" || { blocked cwdroot "a leftover $R was still on the device after rm, so a write cannot be told from a leftover"; return 1; }
  printf 'cwd_root_absent_before=yes\n' >> "$OUT/paths.txt"
  vline "cat flow.py > cwdroot-$TAG.txt" || { blocked cwdroot "the command never reached the shell's input line: ${TV_WHY:-no reason}"; return 1; }
  if ! wait_path "$R" 10; then
    blocked cwdroot "the relative write did not appear in the granted root within 10s, although the same shell had just written the app's own storage and this folder by absolute path" fail
    return 1
  fi
  printf '%s\n' "$(dev_read "$R")" > "$OUT/cwd-root.txt"
  grep -q 'outer = 1' "$OUT/cwd-root.txt" || { blocked cwdroot "the file landed in the granted root but holds '$(tr -d '\n' < "$OUT/cwd-root.txt")' instead of the fixture line" fail; return 1; }
  res TEP-CWD-ROOT "${FEAT[2]}" 1 "paths.txt cwd-root.txt (relative write read back from the granted root)"
  app_rm "files/pid1-$TAG.txt"
  vline "echo \$\$ > $P1" || true
  wait_app "files/pid1-$TAG.txt" 5 && app_read "files/pid1-$TAG.txt" > "$OUT/pid1.txt"

  # ---- 3. the switch, by keys, then where a RELATIVE write lands -------------------------------------------------
  STAGE=3
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  ensure_hidden pane-hidden 4 || { blocked switch "the terminal panel could not be hidden, and the picker cannot be driven over it (panel.txt)"; return 1; }
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift p; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 2
  probe list-root || { blocked sub "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  xml_has list-root 'sub/' || { blocked sub 'the folder list does not show "sub/" (see list-root.xml)' fail; return 1; }
  key $DOWN; sleep 0.5; key $ENTER; sleep 1.5
  probe list-in || { blocked sub "no readable hierarchy inside the child: $PROBE_WHY"; return 1; }
  xml_has list-in 'Use this folder: /sub' || { blocked sub 'the picker is not inside sub/, so the switch this row needs cannot be made (list-in.xml)' fail; return 1; }
  key $ENTER; sleep 2
  probe switched || { blocked sub "no readable hierarchy after the switch: $PROBE_WHY"; return 1; }
  xml_has switched 'inner.py' || { blocked sub 'the tree does not show inner.py after the switch (switched.xml)' fail; return 1; }
  if xml_has switched 'flow.py'; then blocked sub 'the tree still shows the parent file flow.py, so the root did not move (switched.xml)' fail; return 1; fi
  # BOTH DESTINATIONS ARE EMPTY BEFORE THE COMMAND THAT IS SUPPOSED TO FILL ONE OF THEM.
  clear_path "$S" || { blocked sub "a leftover $S was still on the device after rm"; return 1; }
  clear_path "$S2" || { blocked sub "a leftover $S2 was still on the device after rm"; return 1; }
  { printf 'cwd_sub_child_absent_before=yes\ncwd_sub_root_absent_before=yes\n'; } >> "$OUT/paths.txt"
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  ensure_panel pane-open 4 || { blocked open "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  wait_pane pane-open2 12 || { blocked sub "no TerminalPane node appeared within 12s of reopening the terminal (see pane-open2.xml)"; return 1; }
  idle_wait tep-open2 15; irc=$?
  [ "$irc" != 0 ] && { blocked sub "the terminal pane could not be read after reopening it (idle_wait exit $irc)"; return 1; }
  app_rm "files/pid2-$TAG.txt"
  vline "echo \$\$ > $P2" || true
  wait_app "files/pid2-$TAG.txt" 5 && app_read "files/pid2-$TAG.txt" > "$OUT/pid2.txt"
  { printf 'pid_before=%s\npid_after=%s\n' "$(cat "$OUT/pid1.txt" 2>/dev/null | tr -d '\n')" "$(cat "$OUT/pid2.txt" 2>/dev/null | tr -d '\n')"; } > "$OUT/pids.txt"
  vline "cat inner.py > cwdsub-$TAG.txt" || { blocked sub "the command never reached the shell's input line after the switch: ${TV_WHY:-no reason}"; return 1; }
  local i=0 ok=0
  while [ "$i" -lt 10 ]; do
    i=$((i+1)); sleep 1
    if dev_has "$S"; then ok=1; break; fi
    if dev_has "$S2"; then ok=2; break; fi
  done
  { printf 'landed_in_child=%s\nlanded_in_root=%s\n' "$(dev_has "$S" && echo yes || echo no)" "$(dev_has "$S2" && echo yes || echo no)"; } > "$OUT/probe-paths.txt"
  case "$ok" in
    1) printf '%s\n' "$(dev_read "$S")" > "$OUT/cwd-sub.txt"
       grep -q 'inner = 7' "$OUT/cwd-sub.txt" || { blocked sub "the write landed in the child folder but holds '$(tr -d '\n' < "$OUT/cwd-sub.txt")' instead of the fixture line" fail; return 1; }
       frame sub
       res TEP-CWD-SUB "${FEAT[3]}" 1 "paths.txt probe-paths.txt cwd-sub.txt pids.txt (relative write read back from the child folder; both destinations were proven empty first)" ;;
    2) blocked sub 'the relative write landed in the granted root and not in the child folder, so the shell did not move with the root (probe-paths.txt)' fail; return 1 ;;
    *) blocked sub 'no stage file appeared in either destination within 10s of the command, so the command did not run after the switch (probe-paths.txt)' fail; return 1 ;;
  esac
  return 0
}
run_flow

# THE RUN'S EXIT COMES FROM lib/exit_tail.inc.sh, SOURCED LAST. This script used to end at run_flow and exit 0 whatever
# its ledger held: a NO-SIGNAL row was written and the run was green, which is the one thing a row that measured nothing
# must never be. The tail is sourced after run_flow so every row is written before it judges, and it is one line because
# the policy lives in one file: NO-SIGNAL (unbought), INVALID, PRECONDITION and a run with no PASS row exit 2 here.
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"

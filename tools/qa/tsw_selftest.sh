#!/usr/bin/env bash
# tsw_selftest.sh - the row waits for the shell a root switch started, and the anchor it waited on is the one it says.
#
# WHY THIS EXISTS. TSW-AFTER typed its command as soon as a prompt was on screen, and after a root switch the first prompt
# is the OLD shell's, so the row read an echo with no output and reported a product failure on a build where the product was
# right. The anchor that fixed it was proven once, by a harness outside the tree - which means the day the anchor breaks
# nothing reds and the row goes on passing for a reason nobody wrote down.
#
# WHAT THIS PROVES, one case per branch, and it asserts THE ANCHOR NAME each case reports and not only the return code: a
# version that returns 0 from the wrong anchor is the failure a return-code-only test survives.
#   the old shell's prompt alone            -> 1, no anchor: this is the state that produced today's FAIL
#   the moved line with a prompt after it   -> 0, naming the pane's own line
#   the app's restart line, prompt on screen-> 0, naming the log line
#   the root moved but the pane still draws -> 1, no anchor, because a prompt is where the cursor is
# Exit 0 when every case reads as expected, 1 otherwise.
set -u
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
. tools/qa/lib/tsw.inc.sh
# THE STUBS ARE AT FILE LEVEL ON PURPOSE: lib_closure_check reads a driver's closure from its file, and stubs defined
# inside a function read as calls to helpers that do not exist.
probe() { return 0; }
pane_state() { PANE_TEXT=$(cat "$tmp/pane.txt"); }
# SABOTAGE=1 FLIPS THE EXPECTED ANCHOR, so the mutation harness can prove this fixture is able to fail.
WANT_ANCHOR_MOVED="project folder moved"
WANT_ANCHOR_LOG="Terminal restarted in"
[ "${SABOTAGE:-0}" = 1 ] && { WANT_ANCHOR_MOVED="Terminal restarted in"; WANT_ANCHOR_LOG="project folder moved"; }
run_case() { # name want-rc want-anchor-text, pane on stdin
  local name=$1 want=$2 word=$3 rc
  OUT="$tmp/$name"; rm -rf "$OUT"; mkdir -p "$OUT"
  cat > "$tmp/pane.txt"
  : > "$OUT/logcat-full.txt"
  [ -n "${4:-}" ] && printf '%s\n' "$4" > "$OUT/logcat-full.txt"
  wait_shell_ready 1 tsw-ready >/dev/null 2>&1; rc=$?
  check "$name: rc is $want (it is $rc)" '[ "$rc" = "'"$want"'" ]'
  if [ -n "$word" ]; then
    check "$name: the anchor it names is [$word] (it named [${READY_ANCHOR:-nothing}])" 'printf "%s" "$READY_ANCHOR" | grep -qF -- "'"$word"'"'
  else
    check "$name: it names no anchor (it named [${READY_ANCHOR:-nothing}])" '[ -z "$READY_ANCHOR" ]'
  fi
}

# THE OLD SHELL'S PROMPT IS THE WHOLE POINT OF THE ROW: it is on screen, it looks ready, and it is about to be replaced.
# PAYLOAD kind=synthetic assumption="the pane publishes its visible region as one line per row, so a fixture pane is a text file whose last non-empty line is where the cursor sits"
run_case old-prompt 1 "" <<'PANE'
keyport$ cat flow.py
outer = 1
keyport$
PANE

# PAYLOAD kind=synthetic assumption="the pane publishes its visible region as one line per row, so a fixture pane is a text file whose last non-empty line is where the cursor sits"
run_case moved-line 0 "$WANT_ANCHOR_MOVED" <<'PANE'
keyport$ cat flow.py
outer = 1
keyport$
project folder moved to /storage/emulated/0/Documents/KpFlow/sub
keyport$
PANE

# THE PANE HERE DOES NOT CARRY THE MOVED LINE, which is the case the log anchor exists for.
# PAYLOAD kind=synthetic assumption="the pane publishes its visible region as one line per row, so a fixture pane is a text file whose last non-empty line is where the cursor sits"
run_case restart-log 0 "$WANT_ANCHOR_LOG" "01-01 00:00:09.100 I/KeyPort( 1): Terminal restarted in /sub - the project folder moved" <<'PANE'
keyport$
PANE

# PAYLOAD kind=synthetic assumption="the pane publishes its visible region as one line per row, so a fixture pane is a text file whose last non-empty line is where the cursor sits"
run_case still-drawing 1 "" <<'PANE'
project folder moved to /storage/emulated/0/Documents/KpFlow/sub
starting shell...
PANE

echo "tsw_selftest: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1

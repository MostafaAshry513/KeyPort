#!/usr/bin/env bash
# shell_assert must refuse a pane with no shell, and it must be able to be wrong: SABOTAGE=1 restores the empty-line-is-idle
# behaviour and the toy-prompt case must then pass, which reds this fixture.
#
# THE FIXTURES ARE RECORDINGS, NOT INVENTIONS. tools/qa/fixtures/shell_assert/toy-local.xml is gate 49382005346's
# results-pty_rows.sh t9.xml trimmed to two nodes (header "Terminal 1/1  local", pane content-desc "keyport$"), and
# live-shell.xml is that artifact's pty6idle.xml trimmed the same way (header "Terminal 1/1  shell (ash)", pane
# "KeyPort shell: BusyBox ash, ..."). Each file says so in its own header.
set -uo pipefail
cd "$(dirname "$0")" || exit 2
fails=0
say() { printf '  %-5s %s\n' "$1" "$2"; }
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
OUT="$d"; export OUT
. ./lib/shell_assert.inc.sh

texts() { rm -f "$OUT/$1.xml"; cp "fixtures/shell_assert/$SHELL_FIXTURE.xml" "$OUT/$1.xml" 2>/dev/null || true; }
idle_wait() { return "${SHELL_IDLE:-0}"; }

# NOT IN A SUBSHELL: SHELL_STATE and SHELL_CAUSE are the verdict this fixture reads, and $(...) would drop them.
run() { SHELL_FIXTURE=$1; SHELL_IDLE=${2:-0}; shell_assert case 2; }

run toy-local; rc=$?
if [ "$rc" = 1 ] && [ "$SHELL_STATE" = local ] && case "$SHELL_CAUSE" in *"header reads 'local'"*|*"toy prompt"*) true;; *) false;; esac; then
  say PASS "the toy-prompt recording is refused, and the cause names what was read"
else
  say FAIL "the toy-prompt recording was not refused as expected: rc=$rc state=$SHELL_STATE cause=$SHELL_CAUSE"; fails=$((fails+1))
fi

run live-shell; rc=$?
if [ "$rc" = 0 ] && [ "$SHELL_STATE" = live ]; then
  say PASS "the live-shell recording proceeds"
else
  say FAIL "the live-shell recording did not proceed: rc=$rc state=$SHELL_STATE cause=$SHELL_CAUSE"; fails=$((fails+1))
fi

# THE PROMPT IS STILL THE SECOND CONDITION: a live header with a shell that never returns a prompt is a refusal too.
run live-shell 1; rc=$?
if [ "$rc" = 1 ] && [ "$SHELL_STATE" = no-prompt ] && case "$SHELL_CAUSE" in *'no shell prompt before typing'*) true;; *) false;; esac; then
  say PASS "a live header whose input line never reaches a prompt is refused, naming the prompt"
else
  say FAIL "a live header with no prompt was not refused: rc=$rc state=$SHELL_STATE cause=$SHELL_CAUSE"; fails=$((fails+1))
fi

run absent; rc=$?
if [ "$rc" = 2 ]; then say PASS "an unreadable pane is 2, not a pass and not a refusal"; else
  say FAIL "an unreadable pane returned $rc, expected 2"; fails=$((fails+1)); fi

# THE CALLERS, STATIC: both rows must go through the guard, and neither may keep a bare idle_wait as its first condition.
if grep -q 'shell_assert tb-shell' gap_rows.sh && grep -q 'shell_assert rev-shell' gap_rows.sh; then
  say PASS "GAP-TERM-BASIC and GAP-FS-REVOKE both assert the shell before typing"
else
  say FAIL "a gap_rows row still types without shell_assert"; fails=$((fails+1))
fi
if grep -q 'cause: \$SHELL_CAUSE' gap_rows.sh; then
  say PASS "both rows put the cause sentence in their NO-SIGNAL cells"
else
  say FAIL "the NO-SIGNAL cells do not quote SHELL_CAUSE"; fails=$((fails+1))
fi

# SABOTAGE=1 RESTORES THE DEFECT, so the toy-prompt case must now PASS the guard and this fixture must go red.
if [ "${SABOTAGE:-0}" = 1 ]; then
  run toy-local; rc=$?
  if [ "$rc" = 0 ]; then
    say FAIL "SABOTAGE: the toy-prompt recording passed the guard, which is the defect - the fixture is red as it must be"
    fails=$((fails+1))
  else
    say PASS "SABOTAGE: the toy-prompt recording is still refused, so the guard does not depend on the sabotaged line"
  fi
fi

echo "shell_assert_selftest: $fails case(s) wrong"
[ "$fails" = 0 ]

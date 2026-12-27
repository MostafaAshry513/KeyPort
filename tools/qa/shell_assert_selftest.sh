#!/usr/bin/env bash
# shell_assert must refuse a pane with no shell, must ACCEPT a live one, and must be able to be wrong in both directions:
# a fixture that only proves the guard still refuses is the shape that let a live shell be refused on a device.
#
# THE FIXTURES ARE RECORDINGS, NOT INVENTIONS. tools/qa/fixtures/shell_assert/toy-local.xml is gate 49382005346's
# results-pty_rows.sh t9.xml (header "Terminal 1/1  local", pane "keyport$"); live-shell.xml is that artifact's
# pty6idle.xml; live-history.xml is run 49407280567's tb-shell-3.xml, the live pane with history that the first version of
# this guard refused. Each file names its source in its own header.
set -uo pipefail
cd "$(dirname "$0")" || exit 2
fails=0
say() { printf '  %-5s %s\n' "$1" "$2"; }
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
OUT="$d"; export OUT
. ./lib/shell_assert.inc.sh

# THE MIXED STATE IS COMPOSED HERE, NOT CHECKED IN. fixtures/ holds bytes a device produced and nothing else - fixture_lint
# refuses a synthetic payload outright - so the state no recording shows is built at test time from two recorded nodes: the
# live header from live-shell.xml and the toy pane from toy-local.xml. It proves the pane does not veto the header.
texts() {
  rm -f "$OUT/$1.xml"
  # A MODE THAT WRITES NOTHING IS THE HARNESS TAKING NO DUMP, and it is a state of its own: the two greps the guard used
  # to read answer the empty string for a file that is not there, so before this case existed "never written" and
  # "written, no terminal" produced one verdict, and the absent case below passed on a dump that was never written.
  [ "$SHELL_FIXTURE" = nodump ] && return 0
  if [ "$SHELL_FIXTURE" = mixed ]; then
    # PAYLOAD kind=synthetic assumption="a live shell header can sit above a pane that still holds only the toy prompt; no recording shows it, so the state is composed from two recorded nodes to prove the pane does not veto the header"
    printf '<hierarchy>\n%s\n%s\n</hierarchy>\n' "$(grep -m1 'text="Terminal 1/1  shell (ash)"' fixtures/shell_assert/live-shell.xml)" "$(grep -m1 'content-desc="keyport\$"' fixtures/shell_assert/toy-local.xml)" > "$OUT/$1.xml"
    return 0
  fi
  # A FIXTURE THAT IS NOT THERE IS A BROKEN TEST, NOT AN ABSENT DUMP: the copy used to swallow its own failure with
  # `|| true`, so a missing fixture file silently became "no dump was written" and the case passed on nothing.
  cp "fixtures/shell_assert/$SHELL_FIXTURE.xml" "$OUT/$1.xml" 2>/dev/null || { echo "  FAIL  no fixture $SHELL_FIXTURE.xml" >&2; return 1; }
}
idle_wait() { return "${SHELL_IDLE:-0}"; }

# NOT IN A SUBSHELL: SHELL_STATE and SHELL_CAUSE are the verdict this fixture reads, and $(...) would drop them.
run() { SHELL_FIXTURE=$1; SHELL_IDLE=${2:-0}; shell_assert case 2; }

# DIRECTION ONE: A LIVE SHELL MUST BE ACCEPTED. Two recorded shapes, both live, both must proceed.
for f in live-shell live-history; do
  run "$f"; rc=$?
  if [ "$rc" = 0 ] && [ "$SHELL_STATE" = live ] && [ -z "$SHELL_TOKEN" ]; then
    say PASS "$f proceeds, and a pass carries no cause token"
  else
    say FAIL "$f was refused: rc=$rc state=$SHELL_STATE cause=$SHELL_CAUSE"; fails=$((fails+1))
  fi
done

# DIRECTION TWO: THE TOY PROMPT MUST NEVER BE ACCEPTED.
run toy-local; rc=$?
if [ "$rc" = 1 ] && [ "$SHELL_STATE" = local ] && [ "$SHELL_TOKEN" = no-shell-header-local ] && case "$SHELL_CAUSE" in *"reads 'local'"*) true;; *) false;; esac; then
  say PASS "the toy-prompt recording is refused, token no-shell-header-local, and the cause names the header it read"
else
  say FAIL "the toy-prompt recording was not refused as expected: rc=$rc state=$SHELL_STATE cause=$SHELL_CAUSE"; fails=$((fails+1))
fi

# THE PANE DOES NOT VETO THE HEADER: a live header beside a toy pane proceeds, because the pane's text cannot answer the
# question (a cleared live shell reads exactly "keyport$" and a toy pane with history does not).
run mixed; rc=$?
if [ "$rc" = 0 ] && [ "$SHELL_STATE" = live ]; then
  say PASS "a live header with a toy pane proceeds: the pane is evidence, not a veto"
else
  say FAIL "the pane vetoed a live header: rc=$rc state=$SHELL_STATE cause=$SHELL_CAUSE"; fails=$((fails+1))
fi

# NO TERMINAL AT ALL IS A REFUSAL THAT NAMES ITSELF (the post-revoke state, run 49407280567 pid 12463).
run absent; rc=$?
if [ -f "$OUT/case-2.xml" ] && [ "$rc" = 1 ] && [ "$SHELL_STATE" = absent ] && [ "$SHELL_TOKEN" = no-terminal-node ] \
   && case "$SHELL_CAUSE" in *'no terminal header or pane'*) true;; *) false;; esac; then
  say PASS "a dump that EXISTS and holds no terminal refuses, token no-terminal-node"
else
  say FAIL "a dump with no terminal returned rc=$rc state=$SHELL_STATE token=$SHELL_TOKEN cause=$SHELL_CAUSE (dump present: $([ -f "$OUT/case-2.xml" ] && echo yes || echo no))"; fails=$((fails+1))
fi

# THE THREE STATES ARE THREE VERDICTS. A dump that was never written is a harness failure (rc=2, its own token) and it
# must not be readable as the absent case above: that collapse is what QA found in 6693ce50.
run nodump; rc=$?
if [ "$rc" = 2 ] && [ "$SHELL_STATE" = dump-never-written ] && [ "$SHELL_TOKEN" = dump-never-written ] \
   && case "$SHELL_CAUSE" in *'never written, so nothing was read'*) true;; *) false;; esac; then
  say PASS "a dump that was never written is rc=2 and says the dump was never written, not 'no terminal'"
else
  say FAIL "a dump that was never written returned rc=$rc state=$SHELL_STATE token=$SHELL_TOKEN cause=$SHELL_CAUSE"; fails=$((fails+1))
fi

# THE PROMPT IS STILL THE SECOND CONDITION: a live header with a shell that never returns a prompt is a refusal.
run live-shell 1; rc=$?
if [ "$rc" = 1 ] && [ "$SHELL_STATE" = no-prompt ] && [ "$SHELL_TOKEN" = no-prompt ] && case "$SHELL_CAUSE" in *'no shell prompt before typing'*) true;; *) false;; esac; then
  say PASS "a live header whose input line never reaches a prompt is refused, naming the prompt"
else
  say FAIL "a live header with no prompt was not refused: rc=$rc state=$SHELL_STATE cause=$SHELL_CAUSE"; fails=$((fails+1))
fi

# THE CALLERS, STATIC: both rows must go through the guard and quote the cause sentence.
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

# SABOTAGE=1 RESTORES THE DEFECT (the empty input line decides), so the toy-prompt case must then pass the guard and this
# fixture must go red.
if [ "${SABOTAGE:-0}" = 1 ]; then
  run toy-local; rc=$?
  if [ "$rc" = 0 ]; then
    say FAIL "SABOTAGE: the toy-prompt recording passed the guard, which is the defect - the fixture is red as it must be"
    fails=$((fails+1))
  else
    say PASS "SABOTAGE: the toy-prompt recording is still refused, so the guard does not depend on the sabotaged line"
  fi
fi

# SABOTAGE=dump-existence SKIPS THE EXISTENCE TEST, which is the defect QA found in 6693ce50: the two greps answer the
# empty string for a file that is not there, so a dump that was never written reads as the absent case. The nodump case
# above must then be one of the wrong ones, and it has to be red by name rather than merely counted.
if [ "${SABOTAGE:-0}" = dump-existence ]; then
  run nodump; rc=$?
  if [ "$rc" != 2 ] || [ "$SHELL_TOKEN" != dump-never-written ]; then
    say PASS "SABOTAGE: with the existence test skipped a never-written dump reads state=$SHELL_STATE token=$SHELL_TOKEN, so the nodump case is red and names the line it protects"
  else
    say FAIL "SABOTAGE: the existence test was skipped and a never-written dump still read dump-never-written, so the case cannot see the defect"
    fails=$((fails+1))
  fi
fi

echo "shell_assert_selftest: $fails case(s) wrong"
[ "$fails" = 0 ]

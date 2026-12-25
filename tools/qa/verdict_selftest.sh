#!/usr/bin/env bash
# verdict_selftest.sh - prove the verdict table and the proof rule can fail.
#
# WHY THIS EXISTS
#   The exit status of the gate is a policy, not a shell line: PASS 0, FAIL 1, NO-SIGNAL 2, and 2 for a run of nothing
#   but MANUAL and NO-CONTROL rows. A policy that is only ever exercised by real runs is tested by the runs it happens
#   to get, and tonight the one verdict that mattered - NO-SIGNAL - had no fixture at all until a row came back with it
#   for the wrong reason. This script runs the REAL tail of run_f01_f22.sh, extracted from that file, against fixture
#   result files, so a change to the tail is exercised here instead of in a green run.
#
#   The three fixtures main asked for, and why each one is here:
#     1. the exit table itself: PASS, FAIL, NO-SIGNAL, and all-MANUAL, each with the message it must print.
#     2. a toast as the only proof: it must be NO-SIGNAL, because a row that cannot fail certifies nothing.
#     3. a row whose precondition failed while its assertion would otherwise have passed. It must be NO-SIGNAL with a
#        reason that names the precondition and not the feature. dev B's R-ENC-16LE-RESTORE row is the case: the tab
#        did come back with its text, the typed marker had never been typed, and the row's reason blamed the feature.
#        On a build without the :4654 fix that row would have PASSED on the case the fix exists for.
#
#   The harness below declares rows that borrow real ids so the fixtures look like rows. They are not rows of the
#   product, and nothing has to say so: doc_rows_check reads a heredoc body as text this script writes for another
#   program, so the harness is never counted. The # qa-fixtures: list that used to name them here is retired.
#
# WHAT IT STUBS, AND WHY THAT IS NOT A WEAK TEST
#   The fixture rows borrow their ids from real rows (F01, F19) rather than inventing one: a fixture is not a row of
#   the product, and an id of its own would arrive in the inventory as a row nobody can find in the matrix.
#
#   alive() and crashed() are device probes; they are stubbed so this runs without an emulator. Everything under test -
#   res, resm, resn, proof_ok, proof_reason, precondition_failed and the exit tail - is read from the real files.
#
# USAGE
#   bash tools/qa/verdict_selftest.sh        run from the repo root
#   Exit 0 when every fixture behaves, 1 when one does not, 2 when the tail could not be extracted (the test reached
#   nothing, which is not a pass).
set -u

SRC=tools/qa/run_f01_f22.sh
INC=tools/qa/proof.inc.sh

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The verdict tail lives in tools/qa/lib/exit_tail.inc.sh now, and the script ends by sourcing it. Follow the source
# line rather than assuming the tail is still in the script: this test exists to read the tail that actually runs,
# and where the tree keeps it is not the test's business. If neither file carries the marker, the test says so and
# exits 2 - reaching nothing is not a pass.
TAILSRC=$SRC
if ! grep -q '^# EXIT STATUS\.' "$TAILSRC"; then
  # Every include the script sources, in order, and the one that carries the marker wins. The first include is not
  # necessarily the tail: the harness rows are sourced near the top, so picking the first source line by position
  # reads a file that never had a verdict in it.
  TAILSRC=''
  for inc in $(sed -n 's|^\. .*/lib/\([A-Za-z0-9_.-]*\.inc\.sh\).*|tools/qa/lib/\1|p' "$SRC"); do
    [ -f "$inc" ] && grep -q '^# EXIT STATUS\.' "$inc" && { TAILSRC=$inc; break; }
  done
  [ -n "$TAILSRC" ] || TAILSRC=$SRC
fi
start=$(grep -n '^# EXIT STATUS\.' "$TAILSRC" | head -1 | cut -d: -f1)
if [ -z "${start:-}" ]; then
  echo "verdict_selftest: no '# EXIT STATUS.' marker in $SRC nor in the include it sources (${TAILSRC}); the tail this test exists for was not found"
  exit 2
fi
tail -n +"$start" "$TAILSRC" > "$tmp/gate.sh"
if ! grep -q '^exit 0' "$tmp/gate.sh"; then
  echo "verdict_selftest: the extracted tail does not end in 'exit 0'; extraction is broken"
  exit 2
fi

# The row writers and the proof helpers, taken from the files themselves rather than retyped.
#
# A WRITER THAT HAS MOVED IS SOURCED, NOT MISSED. run_f01_f22.sh no longer defines resn: it sources lib/rows.inc.sh, the
# shared emitter, and the deletion of its copy is the point of that change. Reading only the script went blind on the
# third writer and exited 2, which is the reader reporting a change instead of following it. So each writer is looked up
# in the script first and then in the includes the script sources, and when it lives in an include this harness sources
# that include rather than carrying a copy: the test still runs the code that actually runs, which is the reason it
# extracts anything at all. A writer found in neither place is a real failure and still exits 2.
fn() { awk -v f="$1" 'index($0, f "()") == 1 {on=1} on {print} on && /^}$/ {exit}' "$2"; }
# Every include the script sources, in the order it sources them: the comment after each source line is not part of the
# path, and two of the lines use a different cd form, so the name is taken from the path's lib/ segment rather than from
# the exact quoting around it.
INC_LIST=$(sed -n 's|^\. .*/lib/\([A-Za-z0-9_.-]*\.inc\.sh\).*|tools/qa/lib/\1|p' "$SRC")
: > "$tmp/rows.sh"
missing=''
for w in res resm resn; do
  if fn "$w" "$SRC" | grep -q "^$w()"; then
    fn "$w" "$SRC" >> "$tmp/rows.sh"
  else
    prov=''
    for inc in $INC_LIST; do
      [ -f "$inc" ] && grep -q "^$w()" "$inc" && { prov=$inc; break; }
    done
    if [ -n "$prov" ]; then
      printf '. "%s"\n' "$prov" >> "$tmp/rows.sh"
      echo "verdict_selftest: $w is not in $SRC; sourcing $prov, which defines it"
    else
      missing="$missing $w"
    fi
  fi
done
if [ -n "$missing" ]; then
  echo "verdict_selftest: could not read$missing out of $SRC nor out of the includes it sources"
  exit 2
fi

cat > "$tmp/harness.sh" <<'H'
alive() { return 0; }
crashed() { return 1; }
# adb IS STUBBED AS A PRESENT DEVICE, because the shared emitter asks it whether the row ended with a device at all: with no
# adb on the fixture host the answer is "the device was gone", the row says its app's state could not be read, and
# allowance_check correctly refuses to buy it - so every case about the allowance table would fail for a reason that has
# nothing to do with allowances. A fixture states the device it assumes instead of inheriting the host's.
adb() { [ "$1" = get-state ] && { echo device; return 0; }; return 0; }
# dump_last_ok() is the probe the emitters consult before judging a screen (lib/dump.inc.sh): it reads what the device's
# last dump did. A fixture takes no dump, which on a real run reads as "no failed dump", so the probe answers that - and
# t_dumpfail below turns it on, so the guard is exercised here rather than only in a run that happens to break.
dump_last_ok()     { return "${DUMPFAIL:-0}"; }
dump_last_name()   { echo sFIXTURE; }
dump_last_reason() { echo 'the dump command failed: ERROR: could not get idle state.'; }
. "$ROWS"
. "$INC"
. "$(dirname "$INC")/lib/row_window.inc.sh"   # row_window_close: the writers call it after every row
t_pass()     { res F01 'a feature' 1 'marker abc present in the saved bytes'; }
t_fail()     { res F01 'a feature' 0 'expected abc, found xyz'; }
t_nosignal() { resn F19 'the row could not reach the command' 'PRECONDITION NOT ESTABLISHED: the palette never opened'; }
t_manual()   { resm F01 'a human judgement' 1 'see 88-shot.png'; }
t_toast()    { proof_ok toast 'Line endings: CRLF' || resn F19 'the pair counted a toast' "$(proof_reason toast 'Line endings: CRLF')"; }
t_precond()  { local m=''; proof_ok marker "$m" || resn F19 'the 16LE restore row' "$(precondition_failed 'the typed marker 16LEMARK' "marker '$m'")"; }
t_boundary() { res F19 'the pair counted a toast' 1 "toast 'Line endings: CRLF' seen"; }
# An INVALID row is what a row writes when its screen could not be certified: the verdict exists in the scripts that take
# dumps, and the shared tail has to see it or a run with a hole in it exits 0.
t_invalid()  { echo "| F19 | the pair | INVALID | INVALID: the dump r2 could not be certified - the dump command failed |" >> "$OUT/results.md"; }
# The assertion t_pass above PASSes on. The only difference is that the dump probe says the screen was never read.
t_dumpfail() { DUMPFAIL=1 res F01 'a feature' 1 'marker abc present in the saved bytes'; }
H

case_dir() { mkdir -p "$tmp/$1"; : > "$tmp/$1/results.md"; }

row() { # case command
  OUT="$tmp/$1" ROWS="$tmp/rows.sh" INC="$INC" bash -c '. "$0/harness.sh"; "$@"' "$tmp" "$2" \
    > "$tmp/$1/rows.txt" 2>&1
}

gate() { # case [the script whose declarations count] -> exit status in $rc, output in $tmp/<case>/out.txt
  # QA_TAIL_SCRIPT is the tail's own hook: it runs here as an extracted copy, so $0 is the copy and the script whose
  # `# no-signal allowed:` lines should count has to be named. Empty means no declarations anywhere - the world before
  # the tail could see one, which the first NO-SIGNAL case pins.
  OUT="$tmp/$1" QA_TAIL_SCRIPT="${2:-}" bash "$tmp/gate.sh" > "$tmp/$1/out.txt" 2>&1
  rc=$?
}

pass=0; fail=0
check() { # name condition
  if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1));
    echo "     case dir: $tmp/$3"; echo "     results.md: $(tr '\n' '|' < "$tmp/$3/results.md")";
    echo "     gate said: $(tr '\n' '|' < "$tmp/$3/out.txt")"; fi
}

case_dir pass;     row pass t_pass;     gate pass
# SABOTAGE=1 makes this case's condition false, so mutation_harness.py can prove the file is able to fail.
SAB=0; if [ "${SABOTAGE:-0}" = 1 ]; then SAB=1; fi
check 'a run with a PASS row exits 0' '[ "$SAB" = 0 ] && [ "$rc" = 0 ]' pass

# A FAIL row is a result, not an exit code (GATE 20): a mutation leg asks for one, and a script that exits 1 here kills
# its own job before the assert can rule. What must still hold is the pair, on the SAME ledger: red for a green leg,
# green for a mutation leg. The fixture carries one PASS and one FAIL, so the green leg fails on the FAIL row and not
# on a missing PASS.
case_dir fail;     row fail t_pass;     row fail t_fail;     gate fail
check 'a FAIL row no longer fails the script (the assert is the judge)' '[ "$rc" = 0 ]' fail
assert_rc() { python3 tools/qa/control_assert.py --results "$tmp/$1/results.md" --expect "$2" > "$tmp/$1/assert.txt" 2>&1; echo $?; }
check 'the same ledger is still red at the assert on a green leg' '[ "$(assert_rc fail green:1)" != 0 ]' fail
check 'and the same ledger passes at the assert on a mutation leg' '[ "$(assert_rc fail red:1)" = 0 ]' fail

# A ledger of nothing but FAIL rows. The tail exits 2 on it, and that is right rather than the old gate surviving:
# red:N means the mutation redded rows a healthy build passes, and with no PASS row there is no contrast to measure -
# a leg whose every row is red cannot tell a mutation that did its job from a build that was broken for some other
# reason. "Invalid, nothing measured" is the honest answer, and this case pins it so the next person does not read
# exit 2 as an accident.
# A row whose dump failed must not judge the feature: run 48167159951 is what that costs - uiautomator itself died
# walking a 2 MB text node, every dump came back empty, and rows reported "app not running" and "first-line nodes 0"
# about an app that was alive throughout. Same row and same assertion as the PASS case above, one failed dump probe.
case_dir dumpfail; row dumpfail t_dumpfail; gate dumpfail
check 'a row whose dump failed is NO-SIGNAL naming the dump, not a verdict' 'grep -q "NO-SIGNAL: the dump this row judges with (sFIXTURE) failed" "$tmp/dumpfail/results.md" && ! grep -q "| PASS |" "$tmp/dumpfail/results.md"' dumpfail
check 'and a run of it exits 2, because nothing here was measured' '[ "$rc" = 2 ]' dumpfail

case_dir failonly; row failonly t_fail;  gate failonly
check 'a ledger of nothing but FAIL rows exits 2: no PASS row means no contrast, so nothing was measured' \
      '[ "$rc" = 2 ] && grep -q "contains no PASS row" "$tmp/failonly/out.txt"' failonly

# ---- THE DECLARATION HAS TO REACH THE EXIT (kp-159) ---------------------------------------------------------------
# One ledger, and the only thing that changes between these four checks is the declaration file the tail is pointed at.
# That is the property: a NO-SIGNAL row is refused on its own, a declaration of THAT row buys it, and a declaration of a
# different row, or one whose allowance has run out, buys nothing. The PASS row and the NO-SIGNAL row are identical
# throughout, so none of these can be the "no PASS row" refusal in disguise.
case_dir nosig;    row nosig t_pass; row nosig t_nosignal; gate nosig
check 'a NO-SIGNAL row beside a PASS row exits 2, carries its reason and names the row as not bought' \
      '[ "$rc" = 2 ] && grep -q "PRECONDITION NOT ESTABLISHED" "$tmp/nosig/out.txt" && grep -q "is not bought" "$tmp/nosig/out.txt"' nosig
printf '# no-signal allowed: F19 - the row could not reach the command. Allowance until 2099-01-01\n' > "$tmp/decl_ok.sh"
gate nosig "$tmp/decl_ok.sh"
check 'the SAME ledger exits 0 once its script declares that row' \
      '[ "$rc" = 0 ] && grep -q "every NO-SIGNAL row above is declared" "$tmp/nosig/out.txt"' nosig
printf '# no-signal allowed: F19-ONE - a different row. Allowance until 2099-01-01\n' > "$tmp/decl_other.sh"
gate nosig "$tmp/decl_other.sh"
check 'a declaration for a DIFFERENT id buys nothing: exit 2' \
      '[ "$rc" = 2 ] && grep -q "NO-SIGNAL row F19 is not bought" "$tmp/nosig/out.txt"' nosig
printf '# no-signal allowed: F19 - the row could not reach the command. Allowance until 2020-01-01\n' > "$tmp/decl_old.sh"
gate nosig "$tmp/decl_old.sh"
check 'a declaration whose allowance EXPIRED buys nothing: exit 2' \
      '[ "$rc" = 2 ] && grep -q "expired on 2020-01-01" "$tmp/nosig/out.txt"' nosig

# A MIXED RUN EXITS 2 AND SAYS BOTH FACTS. One PASS row, one FAIL row, one undeclared NO-SIGNAL row: the code is 2, because
# the member's exit reports whether the instrument measured and not what it found - a FAIL that drove the code would drive it
# in the declared case too, and GATE 20 (a mutation leg has to be able to ask for a red row) would fall with it. What the
# tail owes the reader is both facts on the same screen: the FAIL row, the NO-SIGNAL row, and the line that says which one
# the code is reporting.
case_dir mixed;    row mixed t_pass; row mixed t_fail; row mixed t_nosignal; gate mixed
check 'a run holding a FAIL row and an undeclared NO-SIGNAL row exits 2, prints both, and says the code reports measurement' \
      '[ "$rc" = 2 ] && grep -q "the code reports measurement, not findings" "$tmp/mixed/out.txt" && grep -q "NO-SIGNAL:" "$tmp/mixed/out.txt" && grep -q "| FAIL |" "$tmp/mixed/results.md"' mixed

case_dir manual;   row manual t_manual;  gate manual
check 'a run of nothing but MANUAL rows exits 2' '[ "$rc" = 2 ] && grep -q "no PASS row" "$tmp/manual/out.txt"' manual

case_dir toast;    row toast t_toast;    gate toast
check 'a toast as the only proof is NO-SIGNAL, never PASS' \
  '[ "$rc" = 2 ] && grep -q "a toast is not a proof" "$tmp/toast/results.md" && ! grep -q "| PASS |" "$tmp/toast/results.md"' toast

case_dir precond;  row precond t_precond; gate precond
check 'a failed precondition is NO-SIGNAL naming the precondition, not the feature' \
  '[ "$rc" = 2 ] && grep -q "PRECONDITION NOT ESTABLISHED" "$tmp/precond/results.md" \
   && grep -q "typed marker 16LEMARK" "$tmp/precond/results.md" \
   && ! grep -q "did not come back" "$tmp/precond/results.md" && ! grep -q "| FAIL |" "$tmp/precond/results.md"' precond

# The boundary, recorded rather than hidden: the exit table cannot see HOW a row got its evidence. A row that hands a
# toast to res() passes, and this case says so. That is why proof_ok exists and why the toast fixture above is written
# against the row, not against the table.
case_dir boundary; row boundary t_boundary; gate boundary
check 'BOUNDARY: the table cannot see a toast used as evidence; only proof_ok can' '[ "$rc" = 0 ]' boundary

case_dir invalid;  row invalid t_pass;   row invalid t_invalid; gate invalid
check 'an INVALID row beside a PASS row exits 2, and the run names it' \
  '[ "$rc" = 2 ] && grep -q "QA INVALID rows" "$tmp/invalid/out.txt" && grep -q "F19" "$tmp/invalid/out.txt"' invalid

case_dir invalidonly; row invalidonly t_invalid; gate invalidonly
check 'a run of nothing but an INVALID row exits 2' '[ "$rc" = 2 ] && grep -q "QA INVALID rows" "$tmp/invalidonly/out.txt"' invalidonly

# THE CALL SITE, NOT ONLY THE TAIL. Everything above proves the tail reaches the right verdict. None of it proves a
# SCRIPT carries that verdict out: gap_rows.sh sources the tail in a subshell - `( . ... ) || exit $?` - because the tail
# ends in `exit 0`, and a script that dropped the `|| exit $?` would exit 0 over a NO-SIGNAL run while every case above
# stayed green. That is the shape this suite exists to refuse: a green that stands for a check nobody ran. So the call
# site is extracted from the script itself, exactly as the tail is, and run against two ledgers.
CALLSITE=tools/qa/gap_rows.sh
call_line=$(grep -n 'lib/exit_tail.inc.sh' "$CALLSITE" | grep -v '^[0-9]*:#' | tail -1)
if [ -z "$call_line" ]; then
  echo "verdict_selftest: $CALLSITE no longer sources lib/exit_tail.inc.sh; the call-site case has nothing to read"
  exit 2
fi
call_no=${call_line%%:*}
# The line as written, with the include's path replaced by the extracted tail this test already holds. Nothing else is
# rewritten: the subshell, the `|| exit $?`, and whatever follows are the script's own text.
call_text=$(printf '%s\n' "${call_line#*:}" | sed "s|\$(cd \"\$(dirname \"\$0\")\" && pwd)/lib/exit_tail.inc.sh|$tmp/gate.sh|; s|\$(dirname \"\$0\")/lib/exit_tail.inc.sh|$tmp/gate.sh|")
{ printf '%s\n' "$call_text"; tail -n +"$((call_no + 1))" "$CALLSITE" | grep -v '^[[:space:]]*#'; } > "$tmp/callsite.sh"
case_dir callnosig; row callnosig t_pass; row callnosig t_nosignal
OUT="$tmp/callnosig" bash "$tmp/callsite.sh" > "$tmp/callnosig/out.txt" 2>&1
call_rc=$?
check 'the script'"'"'s own call site carries a NO-SIGNAL verdict out: exit 2, not 0' '[ "$call_rc" = 2 ]' callnosig
case_dir callclean; row callclean t_pass
OUT="$tmp/callclean" bash "$tmp/callsite.sh" > "$tmp/callclean/out.txt" 2>&1
call_rc=$?
check 'and the same call site leaves a run that measured something at 0' '[ "$call_rc" = 0 ]' callclean

# EVERY SCRIPT THAT SOURCES THE TAIL MUST KEEP ITS VERDICT. Two ways to lose it, both silent: source it in a subshell
# without carrying the status, or source it anywhere but last and let a later line decide the exit. Checked over the
# tree rather than by eye, because the next script to source the tail is the one this rule is for.
viol=''
for f in tools/qa/*.sh; do
  # ONLY A SOURCE STATEMENT COUNTS. A comment, or this test's own pattern text, mentions the file without sourcing it.
  ln=$(grep -nE '^[[:space:]]*\(?[[:space:]]*\. .*lib/exit_tail\.inc\.sh' "$f" | tail -1)
  [ -n "$ln" ] || continue
  text=${ln#*:}
  case "$text" in
    *'|| exit $?'*) continue ;;
  esac
  # Not carried, so it must be the last executable line of the file.
  last=$(grep -nv '^[[:space:]]*\(#\|$\)' "$f" | tail -1 | cut -d: -f2-)
  case "$last" in
    *lib/exit_tail.inc.sh*) continue ;;
  esac
  viol="$viol $f"
done
check 'every script that sources the verdict tail keeps its exit: carried, or sourced last' '[ -z "$viol" ]' pass

echo "selftest: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
exit 0

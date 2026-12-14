#!/usr/bin/env bash
# The offline checks that can run before a push, and the ones that cannot - so a gate is never dispatched on a tree that
# fails here.
#
# WHY. Three gates were dispatched and cancelled on 2026-12-14, and all three reds were discoverable without a runner:
# a self-test with no case that could be flipped, a summary field left stale beside the parts it summarizes, and an
# environment read through a key the checker could not resolve. Each cost a 22-minute dispatch and a cancel to learn. The
# rule that already worked for derived tables - refuse at the push - is the same rule here.
#
# WHAT IS IN THE SET, and why it is not the whole host suite: every check below needs no device, no token and no fresh
# artifact, and together they cover the three reds above plus the derived-table family. Measured on the tree at
# 930e27fe: 68 seconds for the set. The full host suite is four minutes and does not fit a push, so it stays in the gate -
# that is the residue the gate keeps earning its cost on, named rather than implied.
#
# USAGE
#   tools/qa/preflight.sh          run the set, print one line per check with its time, exit 1 on any red
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
fail=0
run() { # label, command...
  local label=$1; shift
  local t0 t1
  t0=$(date +%s)
  if "$@" >/tmp/preflight-$label.log 2>&1; then
    t1=$(date +%s)
    printf '  ok   %-34s %2ss\n' "$label" "$((t1 - t0))"
  else
    t1=$(date +%s)
    printf '  RED  %-34s %2ss\n' "$label" "$((t1 - t0))"
    tail -6 "/tmp/preflight-$label.log" | sed 's/^/         /'
    fail=1
  fi
}

run derived-tables   bash tools/qa/derived_tables.sh --check
run wf-lint          python3 tools/qa/wf_lint.py
run entry-fields     python3 tools/qa/entry_fields_check.py
run env-reads        python3 tools/qa/env_reads_check.py
run step-map         python3 tools/qa/step_map.py --self-test
run declaration      python3 tools/qa/declaration_check.py
run progress         python3 tools/progress.py --self-test
run helper-defs      python3 tools/qa/helper_defs_check.py --scripts tools/qa
run unassigned-reads python3 tools/qa/unassigned_reads_check.py --scripts tools/qa
run row-precondition python3 tools/qa/ledger_from_artifacts.py --self-test

if [ "$fail" = 0 ]; then
  echo "preflight: every offline check green"
else
  echo "preflight: REFUSED - a check above reds; fix it before a push, because the gate would find it at the cost of a dispatch" >&2
fi
exit $fail

#!/usr/bin/env bash
# Regenerate the derived tables, or refuse when they are stale - the one place both hooks call.
#
# WHY. Three times now a commit moved a row and left the tables that describe it behind: the stale index on the morning
# of 2026-12-14, then QA_MATRIX's ROW COUNTS block and ROW_INDEX after the F06 declaration and its split, which reded
# four host labels on a tip whose rows were fine. Every one of those was arithmetic, not evidence, and every one cost a
# gate. A rule that has to be restated is a rule that is not working, so the refusal lives here and the hooks call it.
#
# USAGE
#   tools/qa/derived_tables.sh --stage   regenerate and stage every derived table (pre-commit)
#   tools/qa/derived_tables.sh --check   refuse when one is stale, printing the command that fixes it (pre-push, CI)
#
# The generators are the ones apply_patch.sh already names, so a landing through either path produces the same tree.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
mode=${1:---check}

regen() {
  python3 tools/qa/doc_rows_check.py --scripts tools/qa --emit-index tools/qa/ROW_INDEX.md >/dev/null || return 1
  python3 tools/qa/matrix_counts.py --emit >/dev/null || return 1
  python3 tools/qa/doc_citations.py --scripts tools/qa --emit >/dev/null || return 1
  python3 tools/qa/gen_keymap_defaults.py >/dev/null || return 1
  python3 tools/qa/gen_palette_reach.py >/dev/null || return 1
}

check() {
  local bad=0
  bash tools/qa/index_stage.sh --check >/tmp/dt-index.log 2>&1 || {
    echo "derived_tables: ROW_INDEX.md is stale - regenerate with: tools/qa/derived_tables.sh --stage"
    sed -n '1,12p' /tmp/dt-index.log | sed 's/^/derived_tables:   /'
    bad=1; }
  python3 tools/qa/matrix_counts.py --check >/tmp/dt-counts.log 2>&1 || {
    echo "derived_tables: QA_MATRIX.md's ROW COUNTS block is stale - regenerate with: tools/qa/derived_tables.sh --stage"
    tail -4 /tmp/dt-counts.log | sed 's/^/derived_tables:   /'
    bad=1; }
  python3 tools/qa/doc_citations.py --check >/tmp/dt-cite.log 2>&1 || {
    echo "derived_tables: the doc coordinate blocks are stale - regenerate with: tools/qa/derived_tables.sh --stage"
    tail -4 /tmp/dt-cite.log | sed 's/^/derived_tables:   /'
    bad=1; }
  python3 tools/qa/gen_keymap_defaults.py --check >/tmp/dt-keys.log 2>&1 || {
    echo "derived_tables: tools/qa/keymap_defaults.txt is stale - regenerate with: tools/qa/derived_tables.sh --stage"
    tail -6 /tmp/dt-keys.log | sed 's/^/derived_tables:   /'
    bad=1; }
  python3 tools/qa/gen_palette_reach.py --check >/tmp/dt-reach.log 2>&1 || {
    echo "derived_tables: tools/qa/palette_reach.txt is stale - regenerate with: tools/qa/derived_tables.sh --stage"
    tail -6 /tmp/dt-reach.log | sed 's/^/derived_tables:   /'
    bad=1; }
  python3 tools/qa/pane_scope_check.py >/tmp/dt-pane.log 2>&1 || {
    echo "derived_tables: a count over a preview dump can read the editor under the pane - see the finding below"
    tail -4 /tmp/dt-pane.log | sed 's/^/derived_tables:   /'
    bad=1; }
  python3 tools/qa/row_cells_check.py >/tmp/dt-cells.log 2>&1 || {
    echo "derived_tables: a table row does not carry six cells - a reader takes the last cell, so it is reading a cell that row did not mean"
    grep 'ROW CELLS' /tmp/dt-cells.log | head -6 | sed 's/^/derived_tables:   /'
    bad=1; }
  python3 tools/qa/doc_rows_check.py --doc tools/qa/QA_MATRIX.md --scripts tools/qa --direction both >/tmp/dt-rows.log 2>&1 || {
    echo "derived_tables: the doc and the rows disagree - see the lines below"
    grep -E 'STALE|no row|named in no doc' /tmp/dt-rows.log | head -6 | sed 's/^/derived_tables:   /'
    bad=1; }
  return $bad
}

case "$mode" in
  --stage)
    regen || { echo "derived_tables: a generator failed; nothing staged" >&2; exit 1; }
    git add tools/qa/ROW_INDEX.md tools/qa/QA_MATRIX.md tools/qa/FEATURE_COVERAGE.md tools/qa/GATE.md tools/qa/keymap_defaults.txt 2>/dev/null || true
    check || { echo "derived_tables: REFUSED - the regenerated tables still red a checker" >&2; exit 1; }
    echo "derived_tables: regenerated and staged (ROW_INDEX, QA_MATRIX counts, doc coordinate blocks); every checker green"
    ;;
  --check)
    check || { echo "derived_tables: REFUSED - commit the regenerated tables with the edit that moved them" >&2; exit 1; }
    echo "derived_tables: every derived table is current"
    ;;
  *) echo "usage: $0 [--stage|--check]" >&2; exit 2 ;;
esac

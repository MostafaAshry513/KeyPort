#!/usr/bin/env bash
# Regenerates tools/qa/ROW_INDEX.md from the row scripts and stages it - nothing else is written and nothing else
# is staged. ROW_INDEX records the LINE NUMBER of every row, so any edit to a row script that adds or removes a
# line above a row makes the index stale even when the edit is unrelated to rows, and the only symptom is a red
# Host checks job on a head that already went out. Run this as the last step before any commit that touches
# tools/qa; .githooks/pre-commit does the same thing automatically once `git config core.hooksPath .githooks` is set.
# Usage: tools/qa/index_stage.sh
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
python3 tools/qa/doc_rows_check.py --scripts tools/qa --emit-index tools/qa/ROW_INDEX.md
git add -- tools/qa/ROW_INDEX.md
if git diff --cached --quiet -- tools/qa/ROW_INDEX.md; then
  echo "index_stage: ROW_INDEX.md was already fresh"
else
  echo "index_stage: staged tools/qa/ROW_INDEX.md ($(git diff --cached --numstat -- tools/qa/ROW_INDEX.md | awk '{print "+"$1" -"$2" lines"}'))"
fi
# The claim is checked here rather than assumed: the tree that carries the staged index must pass the same check
# the Host checks job runs, so a green line from this script means the index it just wrote is the one CI accepts.
python3 tools/qa/doc_rows_check.py --doc tools/qa/QA_MATRIX.md --scripts tools/qa --direction both --quiet
echo "index_stage: doc_rows_check --direction both clean"

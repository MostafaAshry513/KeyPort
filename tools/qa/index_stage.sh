#!/usr/bin/env bash
# Keeps tools/qa/ROW_INDEX.md in step with the row scripts. ROW_INDEX records the LINE NUMBER of every row, so any
# edit to a row script that adds or removes a line above a row makes the index stale even when the edit has nothing
# to do with rows, and the only symptom used to be a red Host checks job on a head that had already gone out.
#
#   tools/qa/index_stage.sh          regenerate the index and stage it - writes nothing else, stages nothing else.
#                                    Run it as the last step before any commit that touches tools/qa;
#                                    .githooks/pre-commit does it automatically once `git config core.hooksPath
#                                    .githooks` is set for the clone.
#   tools/qa/index_stage.sh --check   regenerate into a temp file and diff it against the committed index; exit 1
#                                    with the changed lines when they differ, stage nothing. This is what the Host
#                                    checks job runs, so a stale index reds on the head that carries it.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
mode=${1:-stage}
if [ "$mode" = --check ]; then
  tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
  python3 tools/qa/doc_rows_check.py --scripts tools/qa --emit-index "$tmp"
  if ! diff -u tools/qa/ROW_INDEX.md "$tmp" > "$tmp.diff"; then
    echo "ROW_INDEX.md is stale: the row coordinates it names no longer match the scripts. Changed lines:"
    sed -n '1,40p' "$tmp.diff"
    echo "regenerate with tools/qa/index_stage.sh and commit the index with the edit that moved them"
    exit 1
  fi
  echo "ROW_INDEX.md is fresh"
  # THE READ PATH CHECKS WHAT THE WRITE PATH CHECKS. This branch regenerated the index, diffed it, and stopped there - so
  # "index_stage.sh --check" came back green on a tree where doc_rows_check --direction both was red, and a gate list
  # quoting that line as evidence about the row documentation was quoting a check that never looked at the documentation.
  # The write path below has run the full check all along, because the staged index is a claim about the tree; the two
  # paths agree now. QA raised it while tracing the two host_all reds and did not propose it as a fix for either.
  python3 tools/qa/doc_rows_check.py --doc tools/qa/QA_MATRIX.md --scripts tools/qa --direction both --quiet
  # ONE COMMAND OWNS EVERY GENERATED COORDINATE BLOCK. There are two owners of one fact - this script regenerates
  # ROW_INDEX.md, doc_citations.py regenerates the blocks in GATE.md and FEATURE_COVERAGE.md - and a commit can satisfy one
  # and forget the other. It did, twice in one hour: index_stage --check was rc 0 on ce3a3052 while doc_citations was rc 1
  # on the same tree, which is the proof that one check cannot stand in for the other. Both are asked here now, so "I ran
  # the index check" means every coordinate block is fresh.
  if ! python3 tools/qa/doc_citations.py >/dev/null; then
    echo "the generated coordinates blocks are stale: run python3 tools/qa/doc_citations.py --emit and commit the result"
    python3 tools/qa/doc_citations.py || true
    exit 1
  fi
  echo "index_stage --check: ROW_INDEX.md is fresh, doc_rows_check --direction both is clean, and the generated coordinates blocks are fresh"
  exit 0
fi
python3 tools/qa/doc_rows_check.py --scripts tools/qa --emit-index tools/qa/ROW_INDEX.md
git add -- tools/qa/ROW_INDEX.md
if git diff --cached --quiet -- tools/qa/ROW_INDEX.md; then
  echo "index_stage: ROW_INDEX.md was already fresh"
else
  echo "index_stage: staged tools/qa/ROW_INDEX.md ($(git diff --cached --numstat -- tools/qa/ROW_INDEX.md | awk '{print "+"$1" -"$2" lines"}'))"
fi
# The claim is checked rather than assumed: the tree carrying the staged index must pass the same check the Host
# checks job runs, so a green line from this script means the index it wrote is the one CI accepts.
python3 tools/qa/doc_rows_check.py --doc tools/qa/QA_MATRIX.md --scripts tools/qa --direction both --quiet
echo "index_stage: doc_rows_check --direction both clean"
# AND THE OTHER GENERATED BLOCKS, written by the same command that writes the index, for the same reason.
python3 tools/qa/doc_citations.py --emit >/dev/null || { echo "index_stage: doc_citations --emit failed"; exit 1; }
git add -- tools/qa/GATE.md tools/qa/FEATURE_COVERAGE.md
if git diff --cached --quiet -- tools/qa/GATE.md tools/qa/FEATURE_COVERAGE.md; then
  echo "index_stage: the generated coordinates blocks were already fresh"
else
  echo "index_stage: staged the generated coordinates blocks ($(git diff --cached --numstat -- tools/qa/GATE.md tools/qa/FEATURE_COVERAGE.md | awk '{print "+"$1" -"$2}' | paste -sd' '))"
fi
python3 tools/qa/doc_citations.py >/dev/null || { echo "index_stage: the blocks it just wrote do not check clean"; exit 1; }
echo "index_stage: the generated coordinates blocks are fresh"

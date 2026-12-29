# provenance.inc.sh - the ledger says which build it measured, in its own words.
#
# WHY THIS EXISTS
#   On 2026-12-13 a nine-row certificate had to be checked against sixteen artifacts forwarded by hand, because none of the four
#   results.md files named the product sha, the build run or the harness sha it was measured under. The provenance existed - in the
#   build-guard job's log, in the dispatch inputs and in the run's head_sha - but a reader holding only a ledger could not tell which
#   dispatch wrote it, and the person who asked for the number had to reconstruct it from the guard line and the run window.
#
#   The line is written once, at the top of the ledger, from the environment the workflow passes to every row job:
#     QA_PRODUCT_SHA   the product commit the dispatch declares (qa-multi.yml, inputs.product_sha)
#     QA_BUILD_RUN_ID  the build run that produced the APK under test
#     GITHUB_SHA       the harness commit the row job checked out
#     GITHUB_RUN_ID    the dispatch itself
#   A missing value is printed as "unknown", never as a blank: a ledger that cannot name its build says so.
# THE TREE THESE SCRIPTS CAME FROM, RESOLVED FROM THE CHECKOUT AND NOT FROM THE ENVIRONMENT. GITHUB_SHA names the harness
# commit in CI and does not exist in a worktree run, and a worktree run is exactly the one that needed to say this: on
# 2026-12-28 a device walked the twelve landing rows out of a worktree at 89d96b77 / tree 58c90289 and the ledger it wrote
# named the product and the run and nothing about the rows, so a reader a week later could not tell which version of them
# produced the verdicts. The product line says what was measured; these two say who measured it.
_PROVENANCE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." 2>/dev/null && pwd)

stamp_provenance() { # appends the Tested build line to $OUT/results.md
  [ -n "${OUT:-}" ] || { echo "stamp_provenance: OUT is not set" >&2; return 1; }
  [ -f "$OUT/results.md" ] || { echo "stamp_provenance: $OUT/results.md does not exist yet" >&2; return 1; }
  # AN UNKNOWN IS NAMED AS A GAP, NOT AS A BUILD. Run 49757456657 wrote four ledgers whose line read "product unknown, build
  # run unknown" while the run's own build guard named 6c3ce185 and 49757279374 - a reader holding the ledger could not tell a
  # dispatch that forgot to pass its inputs from a build that has no sha at all. The two values come from the job environment
  # (qa-multi.yml exports them, falling back to the guard's own answer when the dispatch names no product_sha); when they are
  # absent the line says so, so the gap is actionable rather than anonymous.
  # A GAP IS NAMED, NOT SHRUGGED: the line says which variable is absent, and a workflow that genuinely has none can say
  # why through QA_PRODUCT_SHA_GAP rather than leaving a reader to guess. Every workflow that stamps a ledger now exports
  # both values from the build run it downloaded, so this is a fallback for a case that should stop existing - and if it
  # fires again it fires with a reason.
  local gap=""
  if [ -z "${QA_PRODUCT_SHA:-}" ]; then
    gap=" (provenance gap: QA_PRODUCT_SHA is not in this job's environment${QA_PRODUCT_SHA_GAP:+ - $QA_PRODUCT_SHA_GAP})"
  elif [ -z "${QA_BUILD_RUN_ID:-}" ]; then
    gap=" (provenance gap: QA_BUILD_RUN_ID is not in this job's environment - the product sha is known but not the build run that produced the apk)"
  fi
  # AND WHERE IT CAME FROM, because "product 9cc90a98" does not say whether a person declared that commit or a fallback picked
  # it. QA_PRODUCT_SHA_SOURCE is set by the workflow that passes the sha, in the same place it passes it, so the two cannot
  # drift: a job that names a source without a sha, or a sha without a source, is what the job check reads.
  printf 'Tested build: product %s%s, build run %s, harness %s, run %s%s\n' \
    "${QA_PRODUCT_SHA:-unknown}" "${QA_PRODUCT_SHA_SOURCE:+ (from $QA_PRODUCT_SHA_SOURCE)}" \
    "${QA_BUILD_RUN_ID:-unknown}" "${GITHUB_SHA:-unknown}" "${GITHUB_RUN_ID:-unknown}" "$gap" >> "$OUT/results.md"
  # WHICH VERSION OF THE ROWS RAN, ON ITS OWN TWO LINES. "product unknown" is a statement about the build and stays exactly
  # as it is: a dispatch that named no product and a build with no sha are different gaps and neither one is filled by
  # naming the harness. A checkout that cannot be read says so instead of going blank, and a dirty worktree says that the
  # tree hash is HEAD's rather than the bytes that ran - a hash that is true of the wrong thing is worse than no hash.
  local rows_head rows_tree rows_gap=""
  rows_head=$(git -C "$_PROVENANCE_ROOT" rev-parse HEAD 2>/dev/null)
  rows_tree=$(git -C "$_PROVENANCE_ROOT" rev-parse 'HEAD^{tree}' 2>/dev/null)
  if [ -z "$rows_head" ]; then
    rows_gap=" (provenance gap: the script tree is not a git checkout, so the rows cannot name their version)"
  elif [ -n "$(git -C "$_PROVENANCE_ROOT" status --porcelain 2>/dev/null | head -1)" ]; then
    rows_gap=" (worktree dirty: rows_tree is HEAD's tree, not the bytes that ran)"
  fi
  printf 'rows_head: %s\nrows_tree: %s%s\n\n' \
    "${rows_head:-unknown}" "${rows_tree:-unknown}" "$rows_gap" >> "$OUT/results.md"
  # WHAT THE LEG READ, AGAINST WHAT THE TICKET BOOKED. rows_head above is measured from the checkout and never from the
  # environment; observed is that same measurement named as the ticket's field, and it is compared with the sha the ticket
  # booked. Three cases and only the first is silent: match; differ, which prints STALE with both shas; and unread, which
  # prints STALE (unread) rather than copying the booked value and looking like a measurement. A tally that counts a STALE
  # result as PASS or FAIL is the defect this line exists to stop.
  local booked
  booked=${QA_PRODUCT_SHA:-${PRODUCT_SHA:-}}
  if [ -z "${rows_head:-}" ]; then
    printf 'observed: STALE (unread) - the leg could not read the tree it ran in, so nothing here says what was measured\n' >> "$OUT/results.md"
  elif [ -n "$booked" ] && [ "$booked" != "$rows_head" ]; then
    printf 'observed: STALE (%s) - the ticket booked %s and the leg read %s\n' "$rows_head" "$booked" "$rows_head" >> "$OUT/results.md"
  else
    printf 'observed: %s\n' "$rows_head" >> "$OUT/results.md"
  fi

}

# THE LEG THAT CANNOT NAME ITS BUILD DOES NOT GET TO PRINT VERDICTS. stamp_provenance returns 1 when it cannot write the
# line at all - OUT unset, or no results.md to append to - and 57 scripts call it as `stamp_provenance || true`, which
# turns that into a run that looks complete and cannot say what it measured. Run 50801800230 is the measured case: three
# jobs, and the two legs whose call could not write produced result files that begin with the table header and carry no
# Tested build line anywhere, while the third job in the same run wrote its line normally.
#
# This wrapper is the shape a leg should call instead: name the build, or stop. It writes a NO-SIGNAL row naming the gap
# (so the artifact says why there is no table) and returns 1, which the caller turns into exit 2 - the abstention code the
# suite already uses - rather than into a table a reader would take as a run.
provenance_or_abstain() {
  stamp_provenance && return 0
  local why="stamp_provenance could not append the 'Tested build' line (OUT='${OUT:-unset}'${OUT:+, results.md $([ -f "$OUT/results.md" ] && echo exists || echo missing)})"
  [ -n "${OUT:-}" ] && printf '| PROVENANCE | the ledger names the build it measured | NO-SIGNAL | %s, so every verdict in this leg would be unattributable; the leg stops here instead of printing a table it cannot date |\n' "$why" >> "$OUT/results.md" 2>/dev/null
  printf 'PROVENANCE: %s - stopping rather than reporting verdicts that cannot name their build\n' "$why" >&2
  return 1
}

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
stamp_provenance() { # appends the Tested build line to $OUT/results.md
  [ -n "${OUT:-}" ] || { echo "stamp_provenance: OUT is not set" >&2; return 1; }
  [ -f "$OUT/results.md" ] || { echo "stamp_provenance: $OUT/results.md does not exist yet" >&2; return 1; }
  printf 'Tested build: product %s, build run %s, harness %s, run %s\n\n' \
    "${QA_PRODUCT_SHA:-unknown}" "${QA_BUILD_RUN_ID:-unknown}" "${GITHUB_SHA:-unknown}" "${GITHUB_RUN_ID:-unknown}" >> "$OUT/results.md"
}

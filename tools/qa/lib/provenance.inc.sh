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
#   and one value it reads for itself: the blob sha of lib/rows.inc.sh, hashed at stamp time from the bytes this run is
#   executing. That is the emitter - the file that turns a measurement into PASS, FAIL or NO-SIGNAL - and it is on the
#   line because a verdict can move because the rule moved, which the harness sha alone cannot say.
#   A missing value is printed as "unknown", never as a blank: a ledger that cannot name its build says so.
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
  # THE EMITTER THE ROW ACTUALLY RAN UNDER, BY CONTENT AND READ NOW. A row's verdict can change because the product
  # changed or because the RULE that wrote the verdict changed, and until this field existed the ledger could not tell
  # those apart: it recorded which tree the job checked out and nothing about the emitter that turned a measurement into
  # a status. The blob sha of lib/rows.inc.sh - the file that decides NO-SIGNAL, FAIL and the crash path - is read here,
  # at the same moment as the harness, from the bytes this run is executing rather than resolved later from a tree: a
  # tree can be re-read after a rebase and a blob cannot be guessed from it, and a reader comparing two records needs the
  # content that wrote each one. hash-object hashes the file on disk, so a modified working tree is named as what it is.
  local emitter emitter_gap=""
  emitter=$(git hash-object -- "$(dirname "${BASH_SOURCE[0]}")/rows.inc.sh" 2>/dev/null)
  if [ -z "$emitter" ]; then
    emitter=unknown
    emitter_gap=" (provenance gap: git hash-object could not read lib/rows.inc.sh, so this run cannot say which emitter wrote its rows)"
  fi
  printf 'Tested build: product %s%s, build run %s, harness %s, emitter %s, run %s%s\n\n' \
    "${QA_PRODUCT_SHA:-unknown}" "${QA_PRODUCT_SHA_SOURCE:+ (from $QA_PRODUCT_SHA_SOURCE)}" \
    "${QA_BUILD_RUN_ID:-unknown}" "${GITHUB_SHA:-unknown}" "$emitter" "${GITHUB_RUN_ID:-unknown}" "$gap$emitter_gap" >> "$OUT/results.md"
}

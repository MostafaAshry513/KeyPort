#!/usr/bin/env bash
# Compile the tree before main sees it, or say why a build is not needed.
#
# WHY. On 2026-12-27 the push gate measured 251 subjects and passed a tree that did not compile: kp-quickfix called
# LspFeatures.diagnosticMap / KpAction in a shape that does not resolve, and CI answered with eight
# "Unresolved reference" in MainActivity.kt. The prepush line said "0 red [build NOT checked]", and 0 red was read as
# "the batch is sound". 0 red with [build NOT checked] is not 0 red; it is 0 red without a build.
#
# THIS BOX CANNOT COMPILE KOTLIN. There is no android.jar here, so a local build step is not a cheap gate that someone
# forgot to write - it is impossible. The only compiler that sees this tree is the one in CI, so the gate pushes the
# candidate sha to a scratch ref and reads the build of that exact sha before main moves:
#
#   1. gate/<sha8> is pushed (never main).
#   2. the "Build debug APK" run on that sha is waited for and its conclusion read.
#   3. green  -> the same sha is pushed to main; the run is the evidence, and main builds the same bytes again.
#      red    -> main does not move. The failing step's error lines are printed, and gate/<sha8> stays so the red is
#                reproducible.
#
# AND THE COST FALLS ONLY WHERE THE RISK IS. A batch that touches no compiled source needs no build at all, and the gate
# says so in words - "[build not needed: no compiled source touched]" - instead of the silence that let a red tree
# through. Five of the batches on 2026-12-27 were tools and rows; none of them needed a build. The one that touched
# app/src needed one, and it was the one that was broken.
#
# USAGE
#   tools/qa/build_gate.sh              judge HEAD: exit 0 green, 1 red, 2 cannot tell (no gh, no token, no run)
#   tools/qa/build_gate.sh --needed     print the verdict and exit: 0 build needed, 3 not needed
#   tools/qa/build_gate.sh --self-test  drive the classifier against fixtures; no network, no push
#
# ENV
#   GH_TOKEN   required for a real judgement (the push routine already exports it)
#   GH_REPO    owner/repo, default MostafaAshry513/KeyPort
#   BUILD_GATE_BASE   sha the range starts from, default KP_PREPUSH_WALK_BASE, else merge-base with origin/main
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

REPO=${GH_REPO:-MostafaAshry513/KeyPort}
WORKFLOW_NAME='Build debug APK'
POLL_SECONDS=${BUILD_GATE_POLL:-20}
WAIT_MINUTES=${BUILD_GATE_WAIT_MINUTES:-30}

# THE CLASSIFIER IS A PURE FUNCTION OF THE PATHS, so it can be driven against fixtures with no repository, no network
# and no CI. A gate whose classifier is only exercised by the batches it lets through is a gate nobody has seen fail.
classify_paths() {
  # stdin: one path per line. stdout: "needed" or "not needed". exit 0 always; the caller decides what it means.
  local needed=0 p
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    case "$p" in
      app/src/*|app/build.gradle.kts|build.gradle.kts|settings.gradle.kts|gradle.properties|gradle/*|gradlew|gradlew.bat)
        printf 'needed %s\n' "$p"; needed=1 ;;
    esac
  done
  if [ "$needed" = 1 ]; then printf 'VERDICT needed\n'; else printf 'VERDICT not needed\n'; fi
}

changed_paths() {
  local base=$1
  git diff --name-only "$base"..HEAD 2>/dev/null || git show --name-only --format= HEAD
}

resolve_base() {
  if [ -n "${BUILD_GATE_BASE:-}" ]; then printf '%s' "$BUILD_GATE_BASE"; return 0; fi
  if [ -n "${KP_PREPUSH_WALK_BASE:-}" ]; then printf '%s' "$KP_PREPUSH_WALK_BASE"; return 0; fi
  git merge-base HEAD origin/main 2>/dev/null && return 0
  return 1
}

# THE CASE HELPER IS AT FILE SCOPE, NOT NESTED IN self_test. helper_defs_check reads a nested definition as an undefined
# call and reds the gate on this script itself, which is how this file was caught the first time it ran in a push.
GATE_FAILS=0
gate_case() { # name, expected verdict, paths...
  local name=$1 want=$2; shift 2
  local got; got=$(printf '%s\n' "$@" | classify_paths | sed -n 's/^VERDICT //p')
  if [ "$got" = "$want" ]; then printf 'ok   %s -> %s\n' "$name" "$got"
  else printf 'FAIL %s -> %s (wanted %s)\n' "$name" "$got" "$want"; GATE_FAILS=$((GATE_FAILS + 1)); fi
}


self_test() {
  GATE_FAILS=0
  # The control is the whole point: a classifier that answers "not needed" to everything would pass every tools-only
  # fixture below and fail exactly these. If the "needed" cases ever go quiet, the gate has stopped gating.
  gate_case 'kotlin source'          needed     app/src/main/kotlin/app/keyport/ide/MainActivity.kt
  gate_case 'kotlin test source'     needed     app/src/test/kotlin/app/keyport/ide/QuickFixTest.kt
  gate_case 'python payload'         needed     app/src/main/python/completer.py
  gate_case 'androidTest source'     needed     app/src/androidTest/kotlin/SmokeTest.kt
  gate_case 'app gradle'             needed     app/build.gradle.kts
  gate_case 'root gradle'            needed     build.gradle.kts
  gate_case 'settings gradle'        needed     settings.gradle.kts
  gate_case 'gradle properties'      needed     gradle.properties
  gate_case 'wrapper properties'     needed     gradle/wrapper/gradle-wrapper.properties
  gate_case 'qa row script'          'not needed' tools/qa/r12_rows.sh
  gate_case 'qa python checker'      'not needed' tools/qa/prepush.py
  gate_case 'workflow file'          'not needed' .github/workflows/build.yml
  gate_case 'docs'                   'not needed' README.md
  gate_case 'mixed: one source'      needed     tools/qa/r12_rows.sh app/src/main/kotlin/A.kt README.md
  gate_case 'mixed: no source'       'not needed' tools/qa/r12_rows.sh README.md .github/workflows/build.yml
  if [ "$GATE_FAILS" -eq 0 ]; then printf 'build_gate self-test: 15/15\n'; return 0; fi
  printf 'build_gate self-test: %d FAILED\n' "$GATE_FAILS"; return 1
}

judge() { # $1 = mode: judge|needed
  local mode=$1 base sha verdict
  sha=$(git rev-parse HEAD) || { echo 'build_gate: cannot read HEAD' >&2; return 2; }
  base=$(resolve_base) || { echo 'build_gate: no base sha; set BUILD_GATE_BASE or KP_PREPUSH_WALK_BASE' >&2; return 2; }
  verdict=$(changed_paths "$base" | classify_paths | sed -n 's/^VERDICT //p')
  if [ -z "$verdict" ]; then echo "build_gate: could not classify $base..HEAD" >&2; return 2; fi
  if [ "$verdict" = 'not needed' ]; then
    printf '[build not needed: no compiled source touched] %s..%s\n' "${base:0:8}" "${sha:0:8}"
    return 3
  fi
  if [ "$mode" = 'needed' ]; then printf '[build needed: compiled source touched] %s..%s\n' "${base:0:8}" "${sha:0:8}"; return 0; fi

  command -v gh >/dev/null 2>&1 || { echo 'build_gate: gh is not on PATH, so the build cannot be read' >&2; return 2; }
  [ -n "${GH_TOKEN:-}" ] || { echo 'build_gate: GH_TOKEN is not set, so the build cannot be read' >&2; return 2; }

  local ref="refs/heads/gate/${sha:0:8}"
  # THE REF IS A SCRATCH NAMESPACE. If it already exists at another sha, this is a different tree under the same name;
  # forcing it is deliberate, and the run is found by sha rather than by ref for exactly that reason.
  if ! git push --force "https://x-access-token:${GH_TOKEN}@github.com/${REPO}.git" "HEAD:${ref}" >/tmp/build_gate_push.log 2>&1; then
    echo 'build_gate: the scratch ref was not accepted; the build was never asked for' >&2
    sed -n '1,6p' /tmp/build_gate_push.log >&2
    return 2
  fi
  printf 'build_gate: gate/%s pushed for %s; waiting on "%s"\n' "${sha:0:8}" "${sha:0:8}" "$WORKFLOW_NAME"

  local waited=0 run_id='' status conclusion
  while [ "$waited" -lt $((WAIT_MINUTES * 60)) ]; do
    run_id=$(GH_REPO="$REPO" gh run list --workflow "$WORKFLOW_NAME" --limit 20 \
              --json databaseId,headSha,name --jq "[.[] | select(.headSha == \"$sha\")] | .[0].databaseId // empty" 2>/dev/null)
    if [ -n "$run_id" ]; then
      read -r status conclusion < <(GH_REPO="$REPO" gh run view "$run_id" --json status,conclusion \
              --jq '"\(.status) \(.conclusion // "-")"' 2>/dev/null)
      [ "$status" = 'completed' ] && break
    fi
    sleep "$POLL_SECONDS"; waited=$((waited + POLL_SECONDS))
  done

  if [ -z "$run_id" ] || [ "${status:-}" != 'completed' ]; then
    printf 'build_gate: NO VERDICT - no completed "%s" run for %s after %d minutes\n' "$WORKFLOW_NAME" "${sha:0:8}" "$WAIT_MINUTES" >&2
    printf 'build_gate: the push is not certified either way; gate/%s stays\n' "${sha:0:8}" >&2
    return 2
  fi

  printf 'build_gate: run %s -> %s  https://github.com/%s/actions/runs/%s\n' "$run_id" "$conclusion" "$REPO" "$run_id"
  if [ "$conclusion" = 'success' ]; then
    # GREEN: THE RUN IS THE ARCHIVE, KEYED BY THE SHA, so the scratch ref has done its job and goes. A leftover ref is a
    # branch someone later mistakes for work in progress.
    git push "https://x-access-token:${GH_TOKEN}@github.com/${REPO}.git" ":${ref}" >/tmp/build_gate_delete.log 2>&1 \
      && printf 'build_gate: gate/%s deleted (run %s is the archive)\n' "${sha:0:8}" "$run_id" \
      || printf 'build_gate: gate/%s could NOT be deleted; the build is green, the cleanup is owed\n' "${sha:0:8}"
    return 0
  fi

  # RED: THE REF STAYS, so the red is reproducible by anyone holding it, and the compiler's own lines are printed rather
  # than summarised. Nobody fixes anything here; the operator reads the file, the line and the message.
  printf 'build_gate: [build FAILED on this sha] gate/%s kept for reproduction\n' "${sha:0:8}" >&2
  GH_REPO="$REPO" gh run view "$run_id" --log-failed 2>/dev/null \
    | sed -e 's/\x1b\[[0-9;]*m//g' \
    | grep -E '(^|\s)(e: file|error:|FAILURE:|> Task .* FAILED|Execution failed for task)' \
    | sed -e 's/^[^\t]*\t[^\t]*\t[0-9T:.Z-]* //' | head -20 >&2
  return 1
}

case "${1:---judge}" in
  --self-test) self_test ;;
  --needed)    judge needed ;;
  --judge|'')  judge judge ;;
  *) echo "build_gate: unknown argument $1" >&2; sed -n '25,40p' "$0" >&2; exit 2 ;;
esac

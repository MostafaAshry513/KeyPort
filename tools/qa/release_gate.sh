#!/usr/bin/env bash
# Refuse to publish a release unless the three runs on that sha are all success.
#
# WHY. v0.29.1-main-5018f795-debug was published when its build went green and before its host checks had finished.
# The host then went red, so a release existed - and was handed to a device - pointing at a sha whose checks failed.
# Nothing in the release step had asked what the other two runs said, because asking was a step in an operator's head.
# A green build says the tree compiles and its unit tests pass. It says nothing about the host checks, and the host
# checks are the ones that read the device.
#
# THE VERDICT IS A PURE FUNCTION OF THE RUN LIST, so it can be driven against fixtures with no network, no token and no
# CI. A release gate that is only ever exercised by the releases it lets through is a gate nobody has seen refuse.
#
# WHAT THIS DOES NOT DO. It does not create the release. It prints the gh command it would allow, with the three run ids
# in the body, and the operator (or the next script) runs it. Publishing downloads and hashes the assets, and that
# belongs to whoever is looking at the bytes.
#
# USAGE
#   tools/qa/release_gate.sh <sha>          judge a sha: exit 0 all three success, 1 refused, 2 cannot tell
#   tools/qa/release_gate.sh --build-run <sha>  judge, then print the build run id alone (for release.sh)
#   tools/qa/release_gate.sh --self-test    drive the verdict against fixtures; no network, no token
#
# ENV
#   GH_TOKEN   required for a real judgement
#   GH_REPO    owner/repo, default MostafaAshry513/KeyPort
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

REPO=${GH_REPO:-MostafaAshry513/KeyPort}
REQUIRED_WORKFLOWS='identity on push|Build debug APK|Host checks'

# THE THREE WORKFLOWS ARE NAMED, NOT COUNTED. A sha with four runs, one of them a workflow nobody has seen before, is
# judged on the three that decide the release; a sha with two runs is refused for the one that is missing by name. A
# count would accept the wrong three.
verdict_from() { # stdin: "workflow|status|conclusion|runid" per line. exit 0 allow, 1 refuse.
  local lines=() name line l s c id refused=0
  mapfile -t lines
  local IFS='|'
  for name in $REQUIRED_WORKFLOWS; do
    line=''
    for l in "${lines[@]}"; do
      case "$l" in "$name|"*) line=$l; break ;; esac
    done
    if [ -z "$line" ]; then
      printf 'REFUSE %-18s no run for this sha\n' "$name"; refused=1; continue
    fi
    IFS='|' read -r _ s c id <<<"$line"
    if [ "$s" != 'completed' ]; then
      printf 'REFUSE %-18s %s, not completed (run %s)\n' "$name" "$s" "$id"; refused=1
    elif [ "$c" != 'success' ]; then
      printf 'REFUSE %-18s %s (run %s)\n' "$name" "$c" "$id"; refused=1
    else
      printf 'ok     %-18s success (run %s)\n' "$name" "$id"
    fi
  done
  [ "$refused" -eq 0 ] || return 1
  return 0
}

GATE_FAILS=0
gate_case() { # name, expected allow|refuse, fixture lines...
  local name=$1 want=$2; shift 2
  local got out
  out=$(printf '%s\n' "$@" | verdict_from)
  if [ $? -eq 0 ]; then got=allow; else got=refuse; fi
  if [ "$got" = "$want" ]; then printf 'ok   %s -> %s\n' "$name" "$got"
  else printf 'FAIL %s -> %s (wanted %s)\n' "$name" "$got" "$want"; GATE_FAILS=$((GATE_FAILS + 1)); fi
}

self_test() {
  GATE_FAILS=0
  # The control is the allow case: a verdict function that refused everything would pass every refuse case below and
  # fail exactly this one. If the allow case ever goes quiet, the gate has stopped being a gate and become a wall.
  gate_case 'all three success'            allow \
    'identity on push|completed|success|111' 'Build debug APK|completed|success|222' 'Host checks|completed|success|333'
  gate_case 'host pending'                 refuse \
    'identity on push|completed|success|111' 'Build debug APK|completed|success|222' 'Host checks|pending|-|333'
  gate_case 'host in_progress'             refuse \
    'identity on push|completed|success|111' 'Build debug APK|completed|success|222' 'Host checks|in_progress|-|333'
  gate_case 'build failed'                 refuse \
    'identity on push|completed|success|111' 'Build debug APK|completed|failure|222' 'Host checks|completed|success|333'
  gate_case 'host failed'                  refuse \
    'identity on push|completed|success|111' 'Build debug APK|completed|success|222' 'Host checks|completed|failure|333'
  gate_case 'identity cancelled'           refuse \
    'identity on push|completed|cancelled|111' 'Build debug APK|completed|success|222' 'Host checks|completed|success|333'
  gate_case 'host missing entirely'        refuse \
    'identity on push|completed|success|111' 'Build debug APK|completed|success|222'
  gate_case 'no runs at all'               refuse
  gate_case 'a fourth unknown workflow'    allow \
    'identity on push|completed|success|111' 'Build debug APK|completed|success|222' 'Host checks|completed|success|333' \
    'Some New Workflow|completed|failure|444'
  # THE CASE THE GATE EXISTS FOR: build green, host not yet finished. This is 5018f795 exactly.
  gate_case 'green build, host not yet run' refuse \
    'identity on push|completed|success|111' 'Build debug APK|completed|success|222' 'Host checks|queued|-|333'
  if [ "$GATE_FAILS" -eq 0 ]; then printf 'release_gate self-test: 10/10\n'; return 0; fi
  printf 'release_gate self-test: %d FAILED\n' "$GATE_FAILS"; return 1
}

judge() {
  local sha=${1:-}
  if [ -z "$sha" ]; then echo 'release_gate: no sha given' >&2; return 2; fi
  command -v gh >/dev/null 2>&1 || { echo 'release_gate: gh is not on PATH, so the runs cannot be read' >&2; return 2; }
  [ -n "${GH_TOKEN:-}" ] || { echo 'release_gate: GH_TOKEN is not set, so the runs cannot be read' >&2; return 2; }

  # A SHA THAT IS NOT A COMMIT IS NOT A SHA WITH NO RUNS. On 2026-12-27 this script was asked to judge ae7d46da, a
  # string one character away from the real head ae7b46da. gh answers a commit that does not exist with an empty list and
  # exit 0, so the gate said "no runs at all for ae7d46da" - which is true and useless: it reads as "the runs are missing"
  # and sent three people looking for a bug in the query. The two states are different and only one of them is a refusal,
  # so a sha that is not a commit here exits 2 (cannot tell) and says which of the two it is.
  if git rev-parse --git-dir >/dev/null 2>&1 && ! git cat-file -e "${sha}^{commit}" 2>/dev/null; then
    printf 'release_gate: %s is not a commit in this clone, so it has no runs and no release; check the sha against git ls-remote\n' "$sha" >&2
    return 2
  fi

  local runs=/tmp/release_gate_runs.txt
  if ! GH_REPO="$REPO" gh run list --commit "$sha" --limit 30 \
        --json databaseId,workflowName,status,conclusion \
        --jq '.[] | "\(.workflowName)|\(.status)|\(.conclusion // "-")|\(.databaseId)"' > "$runs" 2>/tmp/release_gate_err.txt; then
    echo 'release_gate: could not list the runs for this sha' >&2
    sed -n '1,4p' /tmp/release_gate_err.txt >&2
    return 2
  fi
  if [ ! -s "$runs" ]; then
    # SAY WHICH SHA WAS ASKED ABOUT, IN FULL. The message used to print eight characters, so a wrong sha and a sha whose
    # runs had not been created yet looked identical in the log.
    printf 'release_gate: the query returned no runs for %s (asked gh run list --commit %s)\n' "$sha" "${sha:0:8}" >&2
    printf 'release_gate: REFUSED - no runs at all for %s; a release with no run is a claim, not a build\n' "${sha:0:8}" >&2
    return 1
  fi
  if ! verdict_from < "$runs"; then
    printf 'release_gate: REFUSED - no release for %s until every run above is success\n' "${sha:0:8}" >&2
    return 1
  fi
  printf 'release_gate: ALLOWED - all three runs on %s are success\n' "${sha:0:8}"
  printf 'release_gate: the release body must name them:\n'
  sed -e 's/|/ /g' "$runs"
  printf 'release_gate: publish with  gh release create <tag> --target %s --notes-file <body> <assets...>\n' "$sha"
  return 0
}

case "${1:---self-test}" in
  --self-test) self_test ;;
  --build-run)
    sha=${2:-}
    judge "$sha" >/tmp/release_gate_judge.txt 2>&1 || { cat /tmp/release_gate_judge.txt >&2; exit 1; }
    sed -n 's/^ok     Build debug APK *success (run \([0-9]*\))$/\1/p' /tmp/release_gate_judge.txt
    ;;
  --*) echo "release_gate: unknown argument $1" >&2; sed -n '17,24p' "$0" >&2; exit 2 ;;
  *) judge "$1" ;;
esac

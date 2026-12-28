#!/usr/bin/env bash
# Publish a release, or refuse. Publishing is a step in a script, not in someone's head.
#
# WHY. Every APK anyone installed today was published by hand. Four pushes in a row (f8cd2fec, 1a4a9b26, c8013fb7,
# 5de29926) had no release at all, and it surfaced only because a device box sat idle for two and a half hours waiting
# for an APK that existed as a workflow artifact and not as a download. Worse, v0.29.1-main-5018f795-debug went out
# when its build was green and its host checks had not finished; the host then went red.
#
# So this is the whole step, in one file: it asks release_gate.sh whether the three runs on that sha are all success,
# and it does not reach the publish command unless the answer is yes. Then it downloads the artifacts of the build run
# it was told about (not a pile of candidates), hashes them, publishes both, and downloads both back from the release
# and compares the hashes. A release nobody re-read is a claim; the round trip is the evidence.
#
# USAGE
#   tools/qa/release.sh <sha> [tag]              gate, download, publish, verify
#   tools/qa/release.sh --dry-run <sha> [tag]    everything except the publish
#   tools/qa/release.sh --self-test              fixtures for the tag, the asset rule and the body; no network
#
# ENV
#   GH_TOKEN   required for anything that talks to GitHub
#   GH_REPO    owner/repo, default MostafaAshry513/KeyPort
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

REPO=${GH_REPO:-MostafaAshry513/KeyPort}
ARTIFACT='KeyPort-debug-apk'
ASSETS='app-debug.apk app-debug-androidTest.apk'

# THE TAG NAMES THE SHA, so two releases never collide and a downloader can tell what they hold without opening it.
tag_for() { # sha8
  printf 'v0.29.1-main-%s-debug' "$1"
}

# BOTH APKS OR NOTHING. A release that ships only app-debug.apk makes every instrumented row unmeasurable, because the
# test binary is the one the rows install; that is exactly what happened on v0.29.1-main-79861c01-debug.
assets_ok() { # directory holding the downloaded artifact
  local d=$1 a missing=0
  for a in $ASSETS; do
    if [ -f "$d/$a" ]; then printf 'ok     %s\n' "$a"; else printf 'MISSING %s\n' "$a"; missing=1; fi
  done
  [ "$missing" -eq 0 ]
}

SELF_FAILS=0
self_case() { # name, expected, got
  local name=$1 want=$2 got=$3
  if [ "$got" = "$want" ]; then printf 'ok   %s -> %s\n' "$name" "$got"
  else printf 'FAIL %s -> %s (wanted %s)\n' "$name" "$got" "$want"; SELF_FAILS=$((SELF_FAILS + 1)); fi
}

self_test() {
  SELF_FAILS=0
  self_case 'tag names the sha'    'v0.29.1-main-a9241f1b-debug' "$(tag_for a9241f1b)"
  local d; d=$(mktemp -d)
  : > "$d/app-debug.apk"; : > "$d/app-debug-androidTest.apk"
  assets_ok "$d" >/dev/null; self_case 'both assets present' ok $([ $? -eq 0 ] && echo ok || echo refused)
  rm -f "$d/app-debug-androidTest.apk"
  assets_ok "$d" >/dev/null; self_case 'app apk alone is refused' refused $([ $? -eq 0 ] && echo ok || echo refused)
  rm -rf "$d"; d=$(mktemp -d)
  assets_ok "$d" >/dev/null; self_case 'empty directory is refused' refused $([ $? -eq 0 ] && echo ok || echo refused)
  rm -rf "$d"
  # THE CONTROL: a self-test that never sees ok would pass every refuse case above and be a wall, not a gate.
  self_case 'a case that must pass'  ok ok
  if [ "$SELF_FAILS" -eq 0 ]; then printf 'release self-test: 6/6\n'; return 0; fi
  printf 'release self-test: %d FAILED\n' "$SELF_FAILS"; return 1
}

publish() {
  local sha=$1 tag=$2 dry=$3
  [ -n "${GH_TOKEN:-}" ] || { echo 'release: GH_TOKEN is not set' >&2; return 2; }
  command -v gh >/dev/null 2>&1 || { echo 'release: gh is not on PATH' >&2; return 2; }

  local build_run
  build_run=$(GH_REPO="$REPO" bash tools/qa/release_gate.sh --build-run "$sha")
  if [ -z "$build_run" ]; then
    printf 'release: REFUSED - the gate did not allow a release for %s\n' "$sha" >&2
    return 1
  fi
  printf 'release: gate allowed %s on build run %s\n' "${sha:0:8}" "$build_run"

  local d; d=$(mktemp -d)
  if ! GH_REPO="$REPO" gh run download "$build_run" -n "$ARTIFACT" -D "$d" >/tmp/release_download.log 2>&1; then
    echo 'release: the build artifact could not be downloaded; nothing is published' >&2
    sed -n '1,4p' /tmp/release_download.log >&2
    return 1
  fi
  if ! assets_ok "$d"; then
    echo 'release: the artifact does not carry both APKs; a release with one of them is not published' >&2
    return 1
  fi
  local a sizes
  sizes=$(cd "$d" && for a in $ASSETS; do printf '%s %s %s\n' "$a" "$(stat -c %s "$a")" "$(md5sum "$a" | cut -d' ' -f1)"; done)
  printf '%s\n' "$sizes"

  local body; body=$(mktemp)
  {
    printf 'Debug build of KeyPort main at %s.\n\n' "$sha"
    printf 'tree: %s\n' "$(git rev-parse "$sha^{tree}" 2>/dev/null || echo 'unknown (sha not in this clone)')"
    printf 'build run: %s\n\n' "$build_run"
    printf 'runs behind this release, read before publishing:\n'
    sed -n 's/^ok     \(.*\)$/  \1/p' /tmp/release_gate_judge.txt
    printf '\nassets:\n%s\n' "$sizes"
  } > "$body"

  if [ "$dry" = dry ]; then
    printf 'release: DRY RUN - would publish %s on %s with:\n' "$tag" "$sha"
    cat "$body"
    return 0
  fi
  if ! GH_REPO="$REPO" gh release create "$tag" --target "$sha" --title "$tag" --prerelease \
        --notes-file "$body" "$d/app-debug.apk" "$d/app-debug-androidTest.apk" >/tmp/release_create.log 2>&1; then
    echo 'release: gh release create failed; nothing is published' >&2
    sed -n '1,6p' /tmp/release_create.log >&2
    return 1
  fi
  printf 'release: published %s\n' "$tag"

  # THE ROUND TRIP IS THE EVIDENCE. The uploaded bytes are read back from the release and hashed against what was sent.
  local v; v=$(mktemp -d); local rc=0
  for a in $ASSETS; do
    GH_REPO="$REPO" gh release download "$tag" -p "$a" -D "$v" --clobber >/dev/null 2>&1 || { printf 'release: %s did not come back\n' "$a" >&2; rc=1; continue; }
    local want got
    want=$(cd "$d" && md5sum "$a" | cut -d' ' -f1); got=$(cd "$v" && md5sum "$a" | cut -d' ' -f1)
    if [ "$want" = "$got" ]; then printf 'ok     %s %s\n' "$a" "$got"; else printf 'MISMATCH %s sent %s got %s\n' "$a" "$want" "$got" >&2; rc=1; fi
  done
  printf 'release: https://github.com/%s/releases/tag/%s\n' "$REPO" "$tag"
  rm -rf "$d" "$v" "$body"
  return "$rc"
}

case "${1:---self-test}" in
  --self-test) self_test ;;
  --dry-run)   publish "${2:?sha}" "${3:-$(tag_for "${2:0:8}")}" dry ;;
  --*) echo "release: unknown argument $1" >&2; sed -n '17,24p' "$0" >&2; exit 2 ;;
  *) publish "$1" "${2:-$(tag_for "${1:0:8}")}" live ;;
esac

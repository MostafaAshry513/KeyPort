#!/usr/bin/env bash
# Wait for the debug APK artifact of a (possibly still running) Build debug APK run, then download it.
# Usage: wait_apk.sh BUILD_RUN_ID OUTDIR   (needs GH_TOKEN and GITHUB_REPOSITORY in the environment)
set -u
RUN=$1; OUT=${2:-apk}; mkdir -p "$OUT"
API="https://api.github.com/repos/$GITHUB_REPOSITORY/actions"
ghc() { curl -sS -L --fail -H "Authorization: Bearer $GH_TOKEN" -H "Accept: application/vnd.github+json" "$@"; }
for i in $(seq 1 240); do
  info=$(ghc "$API/runs/$RUN" | jq -r '"\(.name)|\(.status)|\(.conclusion)"') || { echo "run query failed (try $i)"; sleep 5; continue; }
  case "$info" in "Build debug APK|"*) ;; *) echo "run $RUN is not a Build debug APK run: $info"; exit 1;; esac
  case "$info" in *"|completed|"*) [ "${info##*|}" = success ] || { echo "build run $RUN finished ${info##*|}"; exit 1; };; esac
  id=$(ghc "$API/runs/$RUN/artifacts" | jq -r '[.artifacts[]|select(.name=="KeyPort-debug-apk" and (.expired|not))][0].id // empty')
  if [ -n "$id" ]; then
    if ghc "$API/artifacts/$id/zip" -o "$OUT/apk.zip" && unzip -oq "$OUT/apk.zip" -d "$OUT"; then ls -la "$OUT"; exit 0; fi
    echo "download failed (try $i)"
  fi
  sleep 3
done
echo "debug APK never appeared in run $RUN"; exit 1

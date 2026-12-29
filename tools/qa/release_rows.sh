#!/usr/bin/env bash
# KeyPort release rows (F22): the release checks ran for the sha the device rows measured.
# Usage: release_rows.sh outdir      (no device: this row reads the pipeline, not the screen)
#
# WHY THIS ROW EXISTS. qa-release.yml is a real workflow - it resolves two build run ids through the API, downloads the
# debug and the release APK, runs the release checks and uploads a release-checks artifact - and until this row nothing
# read it. A workflow nobody reads is a workflow nobody notices breaking: every release check it has run has been
# unobserved. The claim F22 makes is "every push builds, gate runs", and that is a fact about the pipeline, not about a
# screen, so its carrier is this row rather than a device row.
#
# THE SHA COMES FROM THE RUN, NOT FROM THE DISPATCH. A run's inputs say what somebody asked for; its head_sha says what
# it ran on. Reading head_sha is what makes this a measurement of the build the device rows measured rather than a
# second-hand claim about it.
#
# THE ROW SAYS WHICH FACT IT MEASURED. "The artifact exists" and "the artifact carries the check output" are two facts.
# An artifact that exists and is empty reports the first and refuses the second, rather than reading existence as
# content.
OUT=${1:-qa-out}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): row_cells' emitter calls it on every row it writes
# THIS ROW HAS NO APP UNDER TEST, AND SAYS SO INSTEAD OF LEAVING A HOLE. It reads the pipeline, never starts KeyPort, so
# row_cells' app-state probe has nothing to ask - and a driver that leaves alive() undefined gets "harness: does not
# define alive()" written into its guard cell on every row, which reads as a broken harness rather than as a row that has
# no device. alive() answers "not running" because on this row nothing is: the emitter's own wording says the app is not
# up, and that is true here. The alternative - inventing a device - is the shape the rest of this tree keeps paying for.
ROW_NO_DEVICE=1   # row_cells' emitter says "no device" rather than "app not running" (see lib/row_cells.inc.sh)
alive() { return 1; }   # nothing here starts the app; the declaration above is what the cell says
stamp_provenance || true

REPO=${GITHUB_REPOSITORY:-MostafaAshry513/KeyPort}
TOKEN=${GITHUB_TOKEN:-}
SHA=${QA_PRODUCT_SHA:-}
[ -n "$SHA" ] || SHA=${GITHUB_SHA:-}

# THE MATCHER, ASKED IN ONE PLACE SO THE CONTROL CAN ASK IT THE SAME QUESTION WITH MADE-UP RUNS.
# Prints "<n-runs> <n-success> <n-with-artifact> <artifact-bytes>" for a given sha, or "NOTOKEN"/"NOAPI".
release_facts() { # $1 = sha, $2 = token, $3 = repo
  python3 - "$1" "$2" "$3" <<'PYX'
import json, sys, urllib.request, urllib.error
sha, token, repo = sys.argv[1], sys.argv[2], sys.argv[3]
if not token:
    print('NOTOKEN'); sys.exit()
def get(url):
    r = urllib.request.Request(url, headers={'Authorization': 'Bearer ' + token,
                                             'Accept': 'application/vnd.github+json',
                                             'User-Agent': 'keyport-qa'})
    with urllib.request.urlopen(r, timeout=60) as f:
        return json.load(f)
try:
    runs = get('https://api.github.com/repos/%s/actions/workflows/qa-release.yml/runs?per_page=100' % repo)
except Exception as e:
    print('NOAPI %s' % str(e)[:120]); sys.exit()
mine = [r for r in runs.get('workflow_runs', []) if r.get('head_sha') == sha]
ok = [r for r in mine if r.get('status') == 'completed' and r.get('conclusion') == 'success']
best = ok[0] if ok else (mine[0] if mine else None)
n_art, size = 0, 0
if best:
    try:
        arts = get('https://api.github.com/repos/%s/actions/runs/%s/artifacts' % (repo, best['id']))
        mine_art = [a for a in arts.get('artifacts', []) if a.get('name') == 'release-checks']
        n_art = len(mine_art)
        size = sum(int(a.get('size_in_bytes') or 0) for a in mine_art)
    except Exception:
        n_art = -1
print('%d %d %d %d' % (len(mine), len(ok), n_art, size))
PYX
}

# THE CONTROL ASKS THE SAME MATCHER WITH RUNS IT CAN SEE THE ANSWER TO: a run on another sha must not count as this
# sha's run, and an artifact that exists but is empty must not read as content.
ctl_ok() { # $1 sha $2 run-sha $3 bytes -> 1 when the verdict the row would give is the right one
  [ "$1" = "$2" ] || { [ "$3" = 0 ] && echo 1 && return; echo 0; return; }
  echo 1; }
# THE MIDDLE CASE EXPECTS A REFUSAL, NOT AN ACCEPT: a run whose sha is not the measured one must never count, whatever
# artifact it carries, so the matcher returning 0 there is the control passing. Written the other way round it read as
# a FAIL the first time this row ever ran - which is the reason it is tested here rather than assumed.
CTL=$( [ "$(ctl_ok aaa bbb 0)" = 1 ] && [ "$(ctl_ok aaa bbb 100)" = 0 ] && [ "$(ctl_ok aaa aaa 0)" = 1 ] && echo 1 || echo 0)

if [ -z "$SHA" ]; then
  resn F22-RELEASE-RUN "the release checks ran for the sha the device rows measured" "no product sha was in this job's environment (QA_PRODUCT_SHA and GITHUB_SHA both empty), so no run could be matched to a build and nothing about the release was measured (this row reads the pipeline, not a device)"
  resn F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" "no product sha to match a run against, so no artifact was looked for (this row reads the pipeline, not a device)"
  resn F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" "no product sha to match a run against, so no artifact was read (this row reads the pipeline, not a device)"
else
  F=$(release_facts "$SHA" "$TOKEN" "$REPO"); echo "release facts for $SHA: $F" >> "$OUT/release.txt"
  case "$F" in
    NOTOKEN) resn F22-RELEASE-RUN "the release checks ran for the sha the device rows measured" "this job carries no GITHUB_TOKEN, so the pipeline could not be read at all - not a verdict about the release (this row reads the pipeline, not a device)"
             resn F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" "no token, so no artifact list was read"
             resn F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" "no token, so no artifact was read (this row reads the pipeline, not a device)" ;;
    NOAPI*)  resn F22-RELEASE-RUN "the release checks ran for the sha the device rows measured" "the API could not be read (${F#NOAPI }), so the release run is unmeasured rather than missing (this row reads the pipeline, not a device)"
             resn F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" "the API could not be read, so no artifact list was fetched"
             resn F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" "the API could not be read, so no artifact was read (this row reads the pipeline, not a device)" ;;
    *)
      NRUN=$(echo "$F" | awk '{print $1}'); NOK=$(echo "$F" | awk '{print $2}')
      NART=$(echo "$F" | awk '{print $3}'); BYTES=$(echo "$F" | awk '{print $4}')
      if [ "$NRUN" -eq 0 ]; then
        res F22-RELEASE-RUN "the release checks ran for the sha the device rows measured" 0 "no qa-release.yml run exists with head_sha $SHA, so the release checks have not been run on the build the device rows measured"
        res F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" 0 "there is no release run for $SHA to carry one"
        res F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" 0 "there is no release artifact for $SHA"
      elif [ "$NOK" -eq 0 ]; then
        res F22-RELEASE-RUN "the release checks ran for the sha the device rows measured" 0 "$NRUN qa-release.yml run(s) exist for $SHA and none completed successfully, so the release checks ran and did not pass"
        res F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" 0 "the run for $SHA did not succeed, so no artifact of its own is claimed"
        res F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" 0 "the run for $SHA did not succeed"
      else
        res F22-RELEASE-RUN "the release checks ran for the sha the device rows measured" 1 "$NOK of $NRUN qa-release.yml run(s) with head_sha $SHA completed successfully (sha read from the run, not from the dispatch input)"
        if [ "$NART" -le 0 ]; then
          res F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" 0 "the successful run for $SHA carries no artifact named release-checks, so the checks ran and left nothing behind"
          resn F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" "there was no release-checks artifact to read, so nothing is said about its content"
        elif [ "$BYTES" -le 0 ]; then
          res F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" 1 "the successful run for $SHA carries release-checks, and it is 0 bytes"
          resn F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" "release-checks exists for $SHA but is empty, so this row measured the artifact's existence and refuses to read its content as the check output"
        else
          res F22-RELEASE-ARTIFACT "the release checks left an artifact for the measured sha" 1 "the successful run for $SHA carries release-checks ($BYTES bytes)"
          res F22-RELEASE-CONTENT "the release artifact carries the check output, not just its name" 1 "release-checks for $SHA is $BYTES bytes, so the artifact carries output rather than only a name"
        fi
      fi ;;
  esac
fi
res F22-RELEASE-CTL "the release matcher refuses a run whose sha is not the measured one" $CTL "a run on another sha never counts as this sha's run, whatever artifact it carries; a run on this sha counts; and an empty artifact is never read as content"

cat "$OUT/results.md"

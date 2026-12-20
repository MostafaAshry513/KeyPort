#!/usr/bin/env bash
# The checks that must pass BEFORE a push leaves, run where a push cannot get ahead of them.
#
# WHY A HOOK AND NOT A HABIT. On 2026-12-20 I ran commit_identity_check in the same command line as the push, so its
# refusal printed after both refs had already been updated with a commit whose committer was MostafaAshry513@github.com
# rather than the noreply address. The check was right and it was useless: a check that lives in a command line you
# compose is a habit, and a habit loses to the one time you are in a hurry. This file is what .git/hooks/pre-push calls,
# and it exits non-zero to stop the push.
#
# INSTALL: ln -sf ../../tools/qa/pre_push.sh .git/hooks/pre-push
#
# It is deliberately cheap: identity, the workflow lint, and the reference lint. The device-free suite (host_all.py) is
# the CI gate's job and takes minutes; this is the two seconds that catches the mistake you are about to make.
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
fail=0
run() {
  local name=$1; shift
  if out=$("$@" 2>&1); then
    printf 'pre-push: %s ok\n' "$name"
  else
    printf 'pre-push: %s REFUSED\n%s\n' "$name" "$(printf '%s' "$out" | tail -5)"
    fail=1
  fi
}
run "commit identity" python3 tools/qa/commit_identity_check.py
run "workflow lint" python3 tools/qa/wf_lint.py
run "ref lint" python3 tools/qa/ref_lint.py
run "keycode check" python3 tools/qa/keycode_check.py
exit $fail

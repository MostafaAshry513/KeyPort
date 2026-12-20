#!/usr/bin/env bash
# Install the pre-push identity hook into this clone. Run once per clone; idempotent.
#
# IN THIS SANDBOX THE HOOK DOES NOT RUN. Every git command here is invoked with -c core.hooksPath=/dev/null on the
# command line, which overrides anything installed in .git/hooks (tools/qa/push.sh's header records the same fact for
# .githooks). So on this box the enforcement is push.sh plus the gate's own run of commit_identity_check.py, and this
# installer is for a clone that runs hooks - a laptop, a CI checkout, anyone's machine. Say that plainly rather than
# install a hook and believe it is guarding a box where it cannot fire.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .git/hooks
cp tools/qa/hooks/pre-push .git/hooks/pre-push
chmod +x .git/hooks/pre-push
echo "installed .git/hooks/pre-push (runs commit_identity_check.py on every push)"
if [ "$(git config --show-origin --get-all core.hooksPath 2>/dev/null | tr '\n' ' ')" != "" ]; then
  echo "WARNING: core.hooksPath is set in this clone:"
  git config --show-origin --get-all core.hooksPath
  echo "WARNING: a hook here will NOT run while that is set. This box sets it to /dev/null on every command line."
fi

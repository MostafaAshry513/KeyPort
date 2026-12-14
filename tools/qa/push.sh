#!/usr/bin/env bash
# Push through the derived-table check, so a stale table cannot leave this clone.
#
# WHY THIS AND NOT ONLY THE HOOKS. This sandbox runs every git command with `-c core.hooksPath=/dev/null` on the command
# line, so a hook installed in .githooks does not run here - proven by `git config --show-origin --get-all core.hooksPath`
# reading "command line: /dev/null" above the repo's own value. The hooks are still in the tree for a clone that runs them;
# this wrapper is what makes the rule structural for the clone that does not, because it is the only way a push leaves.
#
# USAGE
#   tools/qa/push.sh <remote-url> [branch]      refuses when a derived table is stale, then pushes
#
# The remote URL carries a token when it is used with one; the output masks any x-access-token credential before printing.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
[ "$#" -ge 1 ] || { echo "usage: tools/qa/push.sh <remote-url> [branch]" >&2; exit 2; }
# THE OFFLINE SET FIRST, BECAUSE THREE GATES ON 2026-12-14 WERE DISPATCHED ON TREES THAT FAILED A CHECK RUNNING LOCALLY IN
# UNDER A SECOND. preflight.sh names its own set and its own residue; derived_tables.sh is the table half and runs inside it,
# but it is also checked here by name so a stale table is refused in the words that say how to fix it.
if ! bash tools/qa/preflight.sh; then
  echo "push: REFUSED - an offline check reds; nothing was pushed. A gate would find it at the cost of a dispatch." >&2
  exit 1
fi
if ! bash tools/qa/derived_tables.sh --check; then
  echo "push: REFUSED - a derived table is stale; nothing was pushed. Regenerate with tools/qa/derived_tables.sh --stage" >&2
  exit 1
fi
git push "$@" 2>&1 | sed -E 's#x-access-token:[^@]*@#x-access-token:***@#g'
st=${PIPESTATUS[0]}
[ "$st" = 0 ] || { echo "push: git push exited $st" >&2; exit "$st"; }
echo "push: landed"

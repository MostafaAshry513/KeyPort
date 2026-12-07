#!/usr/bin/env bash
# Refuse a commit that is not about to land on the branch and the tree you mean.
# Usage: precommit_branch.sh <expected-branch> <file> <extended-regex>
#
# WHY. A commit made while a checkout had failed landed on the previous branch and was pushed to the wrong ref: the
# worktree still held it and nothing checked. Reading the line afterwards caught it, but that depends on remembering.
# This is the cheap check instead: the branch name and one line you expect in the tree, both required, both printed.
set -u
want=$1; file=$2; pat=$3
have=$(git rev-parse --abbrev-ref HEAD)
head=$(git rev-parse HEAD)
echo "precommit: branch=$have want=$want file=$file pattern=$pat head=$head"
[ "$have" = "$want" ] || { echo "precommit: REFUSED - on '$have', not '$want'" >&2; exit 1; }
[ -f "$file" ] || { echo "precommit: REFUSED - $file is not in the tree" >&2; exit 1; }
grep -nE "$pat" "$file" | head -3
grep -qE "$pat" "$file" || { echo "precommit: REFUSED - $file does not carry /$pat/" >&2; exit 1; }
echo "precommit: ok head=$head"

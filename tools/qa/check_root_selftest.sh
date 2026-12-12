#!/usr/bin/env bash
# A CHECK THAT JUDGES THIS TREE FROM ONE DIRECTORY HAS NOT SAID WHAT THIS TREE CONTAINS.
#
# Four checks in this directory took every path as relative to the current directory: helper_defs_check.py,
# unassigned_reads_check.py, verdict_expr_check.py and manual_guard.py. Run from tools/qa - where every other self-test
# in this directory is run from - they globbed tools/qa/tools/qa, found nothing, and printed a clean sentence with exit
# status 0: "scanned 0 scripts ... 0 new". An empty population and a clean one printed the same words. Run from
# elsewhere they judged whatever tree the caller stood in, and this machine has a copy of tools/qa under /tmp, so one
# run read 124 scripts of a tree that is not this one and called it clean.
#
# The world is the same question asked twice: the same check, the same arguments, from this tree's root and from a
# directory that has nothing to do with it. The two answers must be the same sentence with the same exit status. They
# were not, so this reds on the tree before the fix on all four, and it stays red for any check added later that reads
# its paths from the caller's directory.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
pass=0
fail=0

say() { printf '  %-4s %s\n' "$1" "$2"; }
# A CASE THAT CAN FAIL, PROVED BY MAKING IT FAIL. SABOTAGE=1 inverts one case's verdict so the harness's per-case
# operator has something to flip: without a switch it reports "no case that can be flipped", which is the same finding as
# a case that cannot fail, one level up. The case it inverts is the control - the one whose whole job is to tell a check
# that could not look from one that looked and found nothing.
sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 0 || echo "$1"; }

for name in helper_defs_check unassigned_reads_check verdict_expr_check manual_guard; do
  set --
  case $name in
    helper_defs_check|verdict_expr_check) set -- --scripts tools/qa ;;
    unassigned_reads_check) set -- --scripts tools/qa --baseline tools/qa/unassigned_reads_baseline.txt ;;
    manual_guard) ;;
  esac
  home_all=$( cd "$repo" && python3 "$here/$name.py" "$@" 2>&1 ); home_rc=$?
  away_all=$( cd "$tmp"  && python3 "$here/$name.py" "$@" 2>&1 ); away_rc=$?
  home=$(printf '%s\n' "$home_all" | tail -1)
  away=$(printf '%s\n' "$away_all" | tail -1)
  if [ "$home_rc" = "$away_rc" ] && [ "$home" = "$away" ]; then
    pass=$((pass+1)); say PASS "$name reads the same tree from $tmp as from the root"
  else
    fail=$((fail+1)); say FAIL "$name answers differently outside the root"
    printf '       root (rc %s): %s\n' "$home_rc" "$home"
    printf '       away (rc %s): %s\n' "$away_rc" "$away"
  fi
done

# The control: the question is only worth asking if a check that CANNOT see the tree says so differently from one that
# looked and found nothing. A directory with no scripts in it must not produce the clean sentence.
mkdir -p "$tmp/empty"
out=$( cd "$tmp" && python3 "$here/helper_defs_check.py" --scripts "$tmp/empty" 2>&1 ); rc=$?
ok=0; { [ "$rc" = 2 ] && printf '%s' "$out" | grep -q 'could not look'; } && ok=1
if [ "$(sab "$ok")" = 1 ]; then
  pass=$((pass+1)); say PASS "an empty population reports could not look, exit 2, not a clean scan"
else
  fail=$((fail+1)); say FAIL "an empty population printed rc=$rc: $out"
fi

printf 'check root self-test: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" = 0 ]

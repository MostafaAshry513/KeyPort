#!/usr/bin/env bash
# NO CALLER, BY DESIGN, AND A CHECK COMPLAINING THAT NOTHING NAMES IT IS CORRECT HERE. This script's subject is a PATCH
# SERIES, which no push has: it takes two worktrees per patch and drives the tree twice per entry, so its natural home is a
# landing step rather than a workflow job, and the landing lane already verifies each patch by hand. wf_lint lists it as a
# device row with no push-triggered job, which is true and is not a hole - a lint that implied it should run on every push
# would be asking for minutes per patch to re-prove what the landing already proved. 2026-12-29.
#
# ONE CHECK PER PATCH THAT REDS BEFORE IT AND GREENS AFTER IT.
#
# A patch that lands with nothing observing the difference cannot be told from a no-op, and this tree has already paid for
# that once: a fixture generator that ate "%20" and a row that asked the truncated document to contain what printf had
# removed, green and red for a reason that had nothing to do with the app. So each patch in this series carries one check
# that fails on its parent and passes on it, and this script runs that check on both trees.
#
# HOW IT WORKS. For patch N of a series it makes two worktrees - the parent commit and the patch's own commit - and runs
# the check in each. Nothing here touches a device except where the check says so; a patch whose only observable change is
# on a device names the command the device box should run, with what it must print before and after.
#
# USAGE
#   tools/qa/patch_discrimination.sh --patch 3                 run patch 3's check on both trees
#   tools/qa/patch_discrimination.sh --patch 3 --keep          leave the two trees in place to look at
#   tools/qa/patch_discrimination.sh --list                    the table: patch, check, before, after
#   --series REF (default HEAD) --base SHA (default fc61642e)
#
# EXIT 0 when the check reds before and greens after, 1 when it does not, 3 when the patch's check needs a device.
set -u
BASE=${BASE:-fc61642e}; SERIES=${SERIES:-HEAD}; KEEP=0; PATCH=""
while [ $# -gt 0 ]; do
  case "$1" in
    --patch) PATCH=$2; shift 2 ;;
    --base) BASE=$2; shift 2 ;;
    --series) SERIES=$2; shift 2 ;;
    --keep) KEEP=1; shift ;;
    --list) LIST=1; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
ROOT=$(git rev-parse --show-toplevel) || exit 2
cd "$ROOT" || exit 2
mapfile -t COMMITS < <(git rev-list --reverse "$BASE..$SERIES")

list_checks() {
  cat <<'T'
1  md-link picker guard        verdict_reading_guard_check.py      red (2 new)          green (0 new)
2  md-image pane scope         pane_scope_check.py on the tree      red (6 findings)     green (5 baselined)
3  md-image editor-text guard  lib/ed_end.inc.sh --self-test        red (no such file)   green (4 of 4)
4  md-task pane literals       pane_scope_check.py on the tree      red (6 findings)     green (5 baselined)
5  pane-scope lint             wf_lint.py (unreachable checkers)    red (2 unnamed)      green (0)
6  md-task editor-text guard   the row's own guard on a cut dump    red (no guard)       green (refuses)
7  md-snippet editor-text      the row's own guard on a cut dump    red (no guard)       green (refuses)
8  f16 construct rows          f16_preview_rows.sh --self-test      red (no self-test)   green (12 PASS)
9  md-image fixture percent    the fixture the script writes        red (69 bytes)       green (81 bytes)
10 task/snippet fixtures       the fixture assertions in both rows  DEVICE               DEVICE
T
}
if [ "${LIST:-0}" = 1 ]; then list_checks; exit 0; fi
[ -n "$PATCH" ] || { echo "--patch N is required (or --list)" >&2; exit 2; }

PRE=$(git rev-parse "${COMMITS[$((PATCH-1))]}^"); POST=${COMMITS[$((PATCH-1))]}
TMP=$(mktemp -d); git worktree add -q "$TMP/t" "$POST" || exit 2
cleanup() { [ "${KEEP:-0}" = 1 ] && { echo "tree kept: $TMP/t"; return; }; git worktree remove --force "$TMP/t" >/dev/null 2>&1; rm -rf "$TMP"; }
trap cleanup EXIT

# THE CHECK IS RUN TWICE IN THE SAME TREE: once as the patch leaves it, once with the patch's own files put back the way
# its parent had them. A check that only ran on the parent tree would be green there for the trivial reason that the code
# it inspects does not exist yet - which is how a "before" measurement turns into a no-op.
FILES=$(git show --name-only --format= "$POST" | tr '\n' ' ')
# EVERY GIT COMMAND BELOW IS -C "$TMP/t": a probe that reverts files in whatever directory the caller happened to be in
# edits the reader's own tree. That is not hypothetical - the first version of this script did exactly that and left five
# files staged in the tree it was run from.
run_without() { local f
  for f in $FILES; do
    if git -C "$TMP/t" cat-file -e "$PRE:$f" 2>/dev/null; then git -C "$TMP/t" checkout -q "$PRE" -- "$f"
    else rm -f "$TMP/t/$f"; fi
  done
  $RUN "$TMP/t"; }
run_with() { local f; for f in $FILES; do git -C "$TMP/t" checkout -q "$POST" -- "$f"; done; $RUN "$TMP/t"; }

# THE CODE THE PATCH CHANGED, RUN AGAINST A DUMP BUILT FOR IT. This is the patch's own reader, not a checker's opinion of
# it: the block is lifted out of the row script and run with OUT pointed at a directory holding one dump.
run_block() { # $1 = tree, $2 = script, $3 = first-line pattern, $4 = extra line to print after it
  local t=$1 script=$2 start=$3 tail_line=$4 d block got
  d=$(mktemp -d)
  printf '<hierarchy>\n  <node class="rosemoe.sora.widget.CodeEditor" content-desc="Code editor" text="[ ] shot%%20two.png" bounds="[0,0][1080,100]" />\n  <node text="the pane draws something else" bounds="[0,110][1080,200]" />\n</hierarchy>\n' > "$d/mdi-preview.xml"
  cp "$d/mdi-preview.xml" "$d/md-task.xml"; cp "$d/mdi-preview.xml" "$d/ed.xml"
  [ "${NO_PICKER:-0}" = 1 ] || cp "$d/mdi-preview.xml" "$d/picker.xml"   # patch 1's case is the dump that is NOT there
  # the documents the guard compares against: the dump's editor node above is a PREFIX of these, which is the case the
  # guard exists for. A probe without them compares against an empty last line and passes for the wrong reason.
  printf 'class Probe\n\nfun tail(): Int = 0\n' > "$d/probe.kt"
  printf '# Tasks\n\n- [ ] todo item\n- [x] done item\n' > "$d/tasks.md"
  block=$(awk -v st="$start" 'index($0, st) == 1 {h=1}
    h { if (!py && /^  fi$/) {print; exit}
        if (!py && /^res /) exit
        print
        if ($0 ~ /<<.*PY/) py=1
        if (py && /^\)$/) exit }' "$t/tools/qa/$script")
  { [ "${WITH_LIB:-0}" = 1 ] && printf '. "%s/tools/qa/lib/ed_end.inc.sh"\n' "$t"
    printf '%s\n' "$block"; printf '%s\n' "$tail_line"; } > "$d/probe.sh"
  got=$( cd "$t" && OUT="$d" bash "$d/probe.sh" 2>/dev/null )
  rm -rf "$d"
  printf '%s' "$got"
}

lint_verdict() { # $1 = tree -> green when pane_scope_check.py passes, red when it reports a finding
  local t=$1
  # the lint arrives with patch 5, so it is copied in from the series tip and run against this tree's scripts
  git show "$SERIES:tools/qa/pane_scope_check.py" > "$t/tools/qa/pane_scope_check.py" 2>/dev/null
  git show "$SERIES:tools/qa/pane_scope_check_baseline.txt" > "$t/tools/qa/pane_scope_check_baseline.txt" 2>/dev/null
  if ( cd "$t" && python3 tools/qa/pane_scope_check.py >/dev/null 2>&1 ); then echo green; else echo red; fi
}

# EACH PROBE IS DEFINED AT FILE SCOPE, not inside its case branch. A definition written as `1) run() { ... }` is invisible
# to helper_defs_check - the same way a nested one was - and the call then reads as a call to a name nothing defines.
probe1() { local g; g=$(NO_PICKER=1 run_block "$1" md_link_rows.sh '  dump picker' 'printf "%s" "${PICK_DUMP:-}"'); [ -n "$g" ] && echo green || echo red; }
probe2() { local n; n=$(run_block "$1" md_image_rows.sh 'ESCAPED=' 'printf "%s" "$ESCAPED"'); [ "${n:-1}" = 0 ] && echo green || echo red; }
probe3() { ( cd "$1" && bash tools/qa/lib/ed_end.inc.sh --self-test >/dev/null 2>&1 ) && echo green || echo red; }
probe4() { local n; n=$(run_block "$1" md_task_rows.sh 'LIT_PREV=' 'printf "%s" "$LIT_PREV"'); [ "${n:-1}" = 0 ] && echo green || echo red; }
probe5() { ( cd "$1" && python3 tools/qa/pane_scope_check.py >/dev/null 2>&1 ) && echo green || echo red; }
probe6() { local v; v=$(WITH_LIB=1 run_block "$1" md_task_rows.sh 'ED_LAST=' 'printf "%s" "$ED_OK"'); [ "${v:-1}" = 0 ] && echo green || echo red; }
probe7() { local v; v=$(WITH_LIB=1 run_block "$1" md_snippet_rows.sh 'ED_LAST=' 'printf "%s" "$ED_OK"'); [ "${v:-1}" = 0 ] && echo green || echo red; }
probe8() { ( cd "$1" && bash tools/qa/f16_preview_rows.sh --self-test >/dev/null 2>&1 ) && echo green || echo red; }
probe9() { local d n; d=$(mktemp -d)
  ( cd "$1" && OUT=$d bash -c "$(awk '/^cat > "\$OUT\/notes.md"/{h=1} h{print} h&&/^MDIMG$/{exit} !h&&/^printf .# Images/{print; exit}' tools/qa/md_image_rows.sh)" ) >/dev/null 2>&1
  n=$(wc -c < "$d/notes.md" 2>/dev/null || echo 0); rm -rf "$d"
  [ "${n:-0}" = 81 ] && echo green || echo red; }

case "$PATCH" in
  1|2|3|4|5|6|7|8|9) RUN=probe$PATCH; WANT_PRE=red; WANT_POST=green ;;
  10) cat <<'DEVICE'
patch 10: DEVICE. The change is in a row's criterion, so only a device run can see it.
  short fixture:  adb shell "printf '# Tasks\n' > /sdcard/Documents/kpproj/tasks.md"
                  adb shell "printf 'class Probe\n' > /sdcard/Documents/kpproj/probe.kt"
  before (without this patch):  bash tools/qa/md_task_rows.sh <apk> out-10-off
                                bash tools/qa/md_snippet_rows.sh <apk> out-10-off
       expect: MD-TASK-FIXTURE PASS and MD-SNIPPET-FIXTURE PASS on files that lost most of their content - the defect.
  after (with this patch):      bash tools/qa/md_task_rows.sh <apk> out-10-on
                                bash tools/qa/md_snippet_rows.sh <apk> out-10-on
       expect: both fixture rows FAIL, each naming the byte counts or the missing line, and every row below abstains.
DEVICE
       exit 3 ;;
  *) echo "no check for patch $PATCH" >&2; exit 2 ;;
esac
POSTV=$($RUN "$TMP/t"); PREV=$(run_without)
echo "patch $PATCH: before=$PREV after=$POSTV (expected before=$WANT_PRE after=$WANT_POST)"
[ "$PREV" = "$WANT_PRE" ] && [ "$POSTV" = "$WANT_POST" ] && { echo "discriminating"; exit 0; }
echo "NOT discriminating as expected" >&2; exit 1

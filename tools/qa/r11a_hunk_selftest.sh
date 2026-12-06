#!/usr/bin/env bash
# Self-test for the R11a row verdicts. No emulator, no APK, no server.
# Usage: r11a_hunk_selftest.sh
#
# The rows in r11a_hunk_rows.sh end in h_stage_ok / h_commit_ok, and their control rows in h_ctl_ok. This runs those
# predicates on four evidence sets:
#
#   fix          what the fixed build produces: the block under the view is in the index and in the commit, the
#                other block is still on disk -> every row must PASS
#   map stub     what tools/qa/mutations/hunk-index-first.patch produces: line 25 answers hunk 0, so the first
#                block is what gets staged and committed -> the SECOND-block rows must FAIL, and the FIRST-block
#                rows must still PASS. That second fact is the whole reason the first-block rows are not counted
#                as map evidence: a control that demanded they go red would be demanding a broken route instead.
#   whole file   what the whole-file control build produces: both blocks land in the commit -> every row must FAIL
#   degenerate   nothing staged, nothing committed, nothing on disk -> every row must FAIL
#
# plus the near misses that separate a stage row from a commit row: the right hunk in the index with the commit
# never run, the right commit with the other block dragged in, and the right commit with the other block gone.
# The predicate is fed by a device run, so these are the only checks of it that can run without one.
#
# Last, the accounting that decides whether a control run is green at all: r11a_bad is fed results files built here,
# so a control row that went red, or a route row that failed, has to fail the run rather than be averaged away.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
ADB=false R11A_PREDICATES_ONLY=1 . "$HERE/r11a_hunk_rows.sh"
N=0; BAD=0
chk() { # name expected actual
  N=$((N+1)); local r=PASS; [ "$2" = "$3" ] || { r=FAIL; BAD=$((BAD+1)); }
  printf '%-56s expect %s got %s  %s\n' "$1" "$2" "$3" "$r"
}

echo "== fix build: every row must pass =="
chk "PANEL-STAGE: the first block staged alone"     1 "$(h_stage_ok 1 0)"
chk "PANEL: the commit takes the first block only"  1 "$(h_commit_ok 1 0 1)"
chk "PANEL-STAGE-SECOND: the second block staged alone" 1 "$(h_stage_ok 1 0)"
chk "PANEL-SECOND: the commit takes the second block only" 1 "$(h_commit_ok 1 0 1)"
chk "PALETTE-STAGE: the second block staged alone"  1 "$(h_stage_ok 1 0)"
chk "PALETTE: the commit takes the second block only" 1 "$(h_commit_ok 1 0 1)"

echo "== map stub (tools/qa/mutations/hunk-index-first.patch) =="
# The view is on line 25, the second block. The stub answers hunk 0, so line 3 is what gets staged and committed.
chk "PANEL-STAGE-SECOND: the wrong block is in the index" 0 "$(h_stage_ok 0 1)"
chk "PANEL-SECOND: the wrong block is in the commit"      0 "$(h_commit_ok 0 1 0)"
chk "PALETTE-STAGE: the wrong block is in the index"      0 "$(h_stage_ok 0 1)"
chk "PALETTE: the wrong block is in the commit"           0 "$(h_commit_ok 0 1 0)"
# The first-block rows on the same build: the stub's answer is right for a view on the first block, so they pass.
chk "PANEL-STAGE still passes here (route evidence)"      1 "$(h_stage_ok 1 0)"
chk "PANEL still passes here (route evidence)"            1 "$(h_commit_ok 1 0 1)"

echo "== whole-file control build: every row must fail =="
chk "PANEL-STAGE: both blocks staged"               0 "$(h_stage_ok 2 1)"
chk "PANEL-STAGE-SECOND: both blocks staged"        0 "$(h_stage_ok 2 1)"
chk "PANEL: both blocks in the commit"              0 "$(h_commit_ok 1 1 1)"
chk "PANEL-SECOND: both blocks in the commit"       0 "$(h_commit_ok 1 1 1)"
chk "PALETTE: both blocks in the commit"            0 "$(h_commit_ok 1 1 1)"

echo "== degenerate: nothing happened at all =="
chk "PANEL-STAGE: nothing staged"                   0 "$(h_stage_ok 0 0)"
chk "PANEL-STAGE-SECOND: nothing staged"            0 "$(h_stage_ok 0 0)"
chk "PANEL: nothing committed"                      0 "$(h_commit_ok 0 0 1)"
chk "PANEL-SECOND: nothing committed"               0 "$(h_commit_ok 0 0 1)"
chk "PALETTE: nothing committed"                    0 "$(h_commit_ok 0 0 1)"

echo "== near misses =="
# The right hunk in the index and the commit never ran: the stage row is green and the commit row is red. This is
# the distinction cached_has exists for, and why a stage row cannot stand in for a commit row.
chk "PANEL-STAGE green while the commit row is red"  1 "$(h_stage_ok 1 0)"
chk "PANEL red when the commit never ran"            0 "$(h_commit_ok 0 0 1)"
# The right hunk committed, but the other block was dragged in with it.
chk "PANEL red when the other block came too"        0 "$(h_commit_ok 1 1 1)"
# The right hunk committed, but the other block is gone from the file: the change was consumed, not left behind.
chk "PANEL red when the other block is gone"         0 "$(h_commit_ok 1 0 0)"
# The predicate reads presence, not arithmetic: a line that matches twice still counts as present. Stated so the
# row's meaning is not read as "staged exactly once".
chk "PANEL-STAGE passes on a doubled match"          1 "$(h_stage_ok 2 0)"

echo "== the control run's own accounting (r11a_bad) =="
# The accounting decides whether a control run is green, and no device run can test it: it is fed results files
# here. A control run is green only when its control rows held AND the route rows passed.
T=$(mktemp -d)
row() { printf '| %s | what it proves | %s | evidence |\n' "$1" "$2" >> "$T/$3"; }
mkheld() { # file  ctl-verdict
  : > "$T/$1"
  row FIXTURE PASS "$1"; row PANEL-ROUTE PASS "$1"; row PANEL-ROUTE-SECOND PASS "$1"
  row PALETTE-ROUTE PASS "$1"; row PANEL-COMMIT-ROW-SECOND PASS "$1"
  row R11A-PANEL FAIL "$1"; row R11A-PANEL-SECOND FAIL "$1"; row R11A-PALETTE FAIL "$1"
  row R11A-CTL-PANEL-SECOND PASS "$1"; row R11A-CTL-PANEL-FIRSTBYLUCK PASS "$1"
  row R11A-CTL-PALETTE "$2" "$1"
}
mkheld held.md PASS
chk "a control run whose rows held is green"        0 "$(r11a_bad "$T/held.md" nohunkmap | tail -1)"
mkheld ctlred.md FAIL
chk "a control row that went red fails the run"     1 "$(r11a_bad "$T/ctlred.md" nohunkmap | tail -1)"
mkheld routebroken.md PASS
row PANEL-ROUTE-SECOND FAIL routebroken.md
chk "a broken route fails the control run"          1 "$(r11a_bad "$T/routebroken.md" nohunkmap | tail -1)"
chk "a control row cannot pass where its feature row passed" 0 "$(h_ctl_ok 1)"
chk "a control row passes where its feature row went red"    1 "$(h_ctl_ok 0)"
: > "$T/fixok.md"
row R11A-PANEL PASS fixok.md; row R11A-PANEL-SECOND PASS fixok.md
chk "a fix run with every row green is green"       0 "$(r11a_bad "$T/fixok.md" fix | tail -1)"
: > "$T/fixred.md"
row R11A-PANEL PASS fixred.md; row R11A-PANEL-SECOND FAIL fixred.md
chk "a fix run with one row red is red"             1 "$(r11a_bad "$T/fixred.md" fix | tail -1)"
rm -rf "$T"

echo
echo "checks $N, failed $BAD"
[ "$BAD" = 0 ] || exit 1

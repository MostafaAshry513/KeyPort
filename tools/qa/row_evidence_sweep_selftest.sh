#!/usr/bin/env bash
# row_evidence_sweep_selftest.sh - the exit sweep: a row may not stand on bytes this run never wrote.
#
# SABOTAGE=1 TURNS THE SWEEP INTO A NO-OP, which is the state of the tree before this file existed, so every case that
# requires a rewrite has to red: a switch that cannot fail proves nothing.
set -u
cd "$(dirname "$0")/../.." || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

mkdir -p "$tmp/out"
printf 'x' > "$tmp/out/present.png"
: > "$tmp/out/empty.xml"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$tmp/out/results.md"
printf '| A-OK | f | PASS | present.png |\n' >> "$tmp/out/results.md"
printf '| A-GONE | f | PASS | absent.png and present.png |\n' >> "$tmp/out/results.md"
printf '| A-SRC | f | PASS | MainActivity.kt |\n' >> "$tmp/out/results.md"
printf '| A-NS | f | MANUAL | NO-SIGNAL: something absent.png |\n' >> "$tmp/out/results.md"
printf '| A-DEV | f | PASS | /sdcard/device.png |\n' >> "$tmp/out/results.md"
printf '| A-EMPTY | f | PASS | empty.xml |\n' >> "$tmp/out/results.md"

if [ "${SABOTAGE:-0}" = 1 ]; then
  sweep() { echo "row evidence sweep: 0 row(s) rewritten (sabotage)"; }
else
  sweep() { OUT="$tmp/out" bash -c '. tools/qa/lib/row_evidence_sweep.inc.sh; row_evidence_sweep'; }
fi
out=$(sweep)
led="$tmp/out/results.md"
row() { grep -E "^\| $1 \|" "$led"; }

check 'a row citing a file the run wrote keeps its verdict'      "row A-OK | grep -q '| PASS | present.png |'"
check 'a row citing a file the run never wrote becomes NO-SIGNAL' "row A-GONE | grep -q '| NO-SIGNAL | NO-SIGNAL: this row cites absent.png'"
check 'and the name it could not stand on is in the cell'        "row A-GONE | grep -q 'absent.png'"
check 'a source file under the repository is not a citation'     "row A-SRC | grep -q '| PASS | MainActivity.kt |'"
check 'a row already saying NO-SIGNAL is left alone'             "row A-NS | grep -q '| MANUAL | NO-SIGNAL: something absent.png |'"
check 'a device path is not a citation'                          "row A-DEV | grep -q '| PASS | /sdcard/device.png |'"
check 'a file written empty is not evidence'                     "row A-EMPTY | grep -q 'which this run wrote empty'"
check 'the sweep says how many rows it rewrote'                  "case \"\$out\" in *'2 row(s) rewritten'*) : ;; *) false ;; esac"
# THE POPULATION IS THE ONE NUMBER THAT CAN BE ZERO AND STILL LOOK LIKE A MEASUREMENT, SO IT IS CHECKED, NOT PRINTED.
# This self-test sources the rule from the repository root, which is the one working directory where the old
# `dirname/../..` looked right; the case that catches the wrong root is the one that runs it from somewhere else.
check 'the sweep finds the tree it is in'                        "case \"\$out\" in *' 0 script(s) under tools/qa'*) false ;; *'script(s) under tools/qa'*) : ;; *) false ;; esac"
# THE ROOT THIS SELF-TEST STARTED IN, TAKEN BEFORE ANY cd, BECAUSE THE PATH HAS TO BE ABSOLUTE ON THE OTHER SIDE.
root_here=$PWD
out_elsewhere=$(cd "$tmp" && OUT="$tmp/out" bash -c ". $root_here/tools/qa/lib/row_evidence_sweep.inc.sh; row_evidence_sweep" 2>&1)
check 'and it finds it from a working directory that is not the root' "case \"\$out_elsewhere\" in *' 0 script(s) under tools/qa'*) false ;; *'script(s) under tools/qa'*) : ;; *) false ;; esac"
out_noroot=$(python3 tools/qa/row_evidence_sweep.py --results "$tmp/out/results.md" --out "$tmp/out" --repo-root "$tmp" 2>&1); noroot_rc=$?
check 'a root with no tools/qa is refused, not counted as zero'   "case \"\$out_noroot\" in *'NOT RUN'*'no tools/qa'*) : ;; *) false ;; esac && [ \"\$noroot_rc\" = 2 ]"

echo "row evidence sweep selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]

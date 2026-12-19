#!/usr/bin/env bash
# No device needed. This runs the DBG1 predicate from debug_rows.sh against a real pdb, with the same
# fixture, the same command Pdb.command builds and the same marker test, in the three states the device
# row has to tell apart:
#   route on    breakpoint on line 2, the step key reaches pdb        -> the row must PASS
#   route off   breakpoint on line 2, no key reaches pdb (F10 dead)   -> the row must FAIL at the step
#   f9 off      no breakpoint (F9 dead), pdb stops on line 1          -> the row must FAIL at the stop
# It proves the row's assertions discriminate at the pdb level. It does not replace the emulator row:
# the adb, the key events and the terminal are exercised only there.
set -u
F=${1:-/tmp/dbg-self}; rm -rf "$F"; mkdir -p "$F"
printf "open('%s/m1','w').write('1')\nopen('%s/m2','w').write('2')\nopen('%s/m3','w').write('3')\nopen('%s/m4','w').write('4')\n" "$F" "$F" "$F" "$F" > "$F/dbg.py"
FIX=$F/dbg.py
marks() { local s="" m; for m in m1 m2 m3 m4; do if [ -f "$F/$m" ]; then s="$s$m=1 "; else s="$s$m=0 "; fi; done; echo "${s% }"; }
pred() { echo "$1" | grep -q 'm1=1 m2=0 m3=0 m4=0' && echo "$2" | grep -q 'm1=1 m2=1 m3=0 m4=0' && echo "$3" | grep -q 'm4=1'; }
BAD=0
run() { # $1 = name, $2 = pdb args, $3 = keys (printf format, empty = none), $4 = want (pass|fail)
  local name=$1 args=$2 keys=$3 want=$4 S1 S2 S3 P
  rm -f "$F"/m1 "$F"/m2 "$F"/m3 "$F"/m4 "$F"/fifo; mkfifo "$F/fifo"
  eval "python3 -m pdb $args '$FIX'" < "$F/fifo" > "$F/$name.log" 2>&1 &
  exec 3> "$F/fifo"
  sleep 2; S1=$(marks)
  if [ -n "$keys" ]; then printf "$keys" >&3; sleep 2; fi
  S2=$(marks)
  if [ -n "$keys" ]; then printf 'c\n' >&3; sleep 2; fi
  S3=$(marks); exec 3>&-; wait 2>/dev/null
  if pred "$S1" "$S2" "$S3"; then P=pass; else P=fail; fi
  local ok=1; [ "$P" = "$want" ] || ok=0
  [ "$ok" = 1 ] || BAD=1
  printf '%-10s stop: %-30s after step: %-30s after continue: %-30s -> row %s (want %s) %s\n' "$name" "$S1" "$S2" "$S3" "$P" "$want" "$([ "$ok" = 1 ] && echo OK || echo MISMATCH)"
}
# SABOTAGE=1 flips this case's expectation, so mutation_harness.py can prove the file is able to fail.
SAB=""; if [ "${SABOTAGE:-0}" = 1 ]; then SAB="__sabotaged__"; fi
run route-on  "-c 'b $FIX:2' -c continue" 'n\n' "${SAB}pass"
run route-off "-c 'b $FIX:2' -c continue" ''    fail
run f9-off    ""                          ''    fail
# DBG3's predicate, at the same level: the fixture run by a working python3 writes all four markers (the row must
# PASS), and the same fixture behind an interpreter that is not there writes none (the row must FAIL). This is what
# separates "the program ran" from "the terminal was open", which is the whole point of judging on markers.
rm -f "$F"/m1 "$F"/m2 "$F"/m3 "$F"/m4
python3 "$FIX" >/dev/null 2>&1; RAN=$(marks)
rm -f "$F"/m1 "$F"/m2 "$F"/m3 "$F"/m4
python3 -c 'raise SystemExit' >/dev/null 2>&1; NOTRAN=$(marks)
p3() { echo "$1" | grep -q 'm1=1 m2=1 m3=1 m4=1'; }
if p3 "$RAN" && ! p3 "$NOTRAN"; then
  printf '%-10s markers after a real run: %-30s after a run that never happened: %-30s -> row PASS, row FAIL as it must\n' "dbg3" "$RAN" "$NOTRAN"
else
  BAD=1; printf 'dbg3 predicate does not discriminate: ran=<%s> notran=<%s>\n' "$RAN" "$NOTRAN"
fi

echo "SELFTEST: $([ "$BAD" = 0 ] && echo 'all four states behave as the rows expect' || echo FAIL)"
exit $BAD

#!/usr/bin/env bash
# Checks the F18 predicate in bracket_rows.sh without a device. The same function the four rows judge with is fed
# the logcat shapes a passing build, a build whose chord never reaches the editor, a build that jumps inside a
# string and a build that lands on the wrong column would produce. Usage: bracket_selftest.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
BRACKET_ROWS_LIB=1 . "$HERE/bracket_rows.sh"

P=0; F=0
ok() { # name want got
  if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else F=$((F+1)); echo "FAIL $1: want <$2> got <$3>"; fi
}
bad() { # name pattern got : the verdict must fail and say why
  case "$3" in *"$2"*) P=$((P+1)); echo "PASS $1 ($3)";; *) F=$((F+1)); echo "FAIL $1: want a failure mentioning <$2>, got <$3>";; esac
}
L() { echo "I/KeyPortLsp( 4242): $1"; }

J=$(L 'op=bracket result=jumped caret0=8:5 word=- uri=file:///sdcard/Documents/kpproj/br.js detail=at=9:9')
N=$(L 'op=bracket result=none caret0=9:6 word=- uri=file:///sdcard/Documents/kpproj/br.js')

# 1. a build that jumps: the row passes
ok "same-line match passes" ok "$(f18_verdict 0 1 "$J" jumped at=9:9)"
# 2. no bracket at the caret: result=none is a pass for cases 2, 3 and 4
ok "none is a pass where none is wanted" ok "$(f18_verdict 4 5 "$N" none -)"
# 3. the chord never reached the editor: no new line, so no verdict can be read
bad "dead chord is caught" chord-never-arrived "$(f18_verdict 7 7 "$J" jumped at=9:9)"
# 4. a build that jumps inside a string: case 2 must go red
bad "string-jumping build fails case 2" "want result=none" "$(f18_verdict 0 1 "$J" none -)"
# 5. a build that never jumps: case 1 must go red
bad "never-jumping build fails case 1" "want result=jumped" "$(f18_verdict 0 1 "$N" jumped at=9:9)"
# 6. right result, wrong landing column
bad "wrong column is caught" "want detail=at=9:10" "$(f18_verdict 0 1 "$J" jumped at=9:10)"
# 7. the detail anchor: a field after the detail means the line is not the shape the row was written for
bad "detail must be the last field" "want detail=at=9:9" "$(f18_verdict 0 1 "$(L 'op=bracket result=jumped caret0=8:5 word=- uri=file:///x detail=at=9:9 extra=1')" jumped at=9:9)"
# 8. the result boundary: result=nonewhere is not result=none
bad "result is matched as a whole field" "want result=none" "$(f18_verdict 0 1 "$(L 'op=bracket result=nonewhere caret0=9:6 word=- uri=file:///x')" none -)"

echo "bracket_selftest: $((P+F)) checks, $P PASS / $F FAIL"
[ "$F" = 0 ]

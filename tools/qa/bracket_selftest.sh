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
# PAYLOAD kind=synthetic assumption="a KeyPortLsp line reaches the reader in threadtime form as 'I/KeyPortLsp( 4242): <body>' and the reader keys on the body's op= and result= fields rather than on the pid or the timestamp, because a pid that changes per device would break a reader that parsed it"
L() { echo "I/KeyPortLsp( 4242): $1"; }

J=$(L 'op=bracket result=jumped caret0=8:5 word=- uri=file:///sdcard/Documents/kpproj/br.js detail=at=9:9')
N=$(L 'op=bracket result=none caret0=9:6 word=- uri=file:///sdcard/Documents/kpproj/br.js')

# 1. a build that jumps: the row passes
# SABOTAGE=1 flips this case's expectation, so mutation_harness.py can prove the file is able to fail. A self-test
# that cannot be made to fail is not testing anything, and this file is asked the question on every host run.
WANT_BRACKET=ok; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_BRACKET=__sabotaged__; fi
ok "same-line match passes" "$WANT_BRACKET" "$(f18_verdict 0 1 "$J" jumped at=9:9)"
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

# 9. the caret the app reports is part of the verdict: a case that pressed one line and judged another reds here,
#    and the failure names the line that was actually pressed and what was on it.
FX=/tmp/f18fx.$$; : > "$FX"; i=1
while [ $i -le 10 ]; do
  case $i in 8) echo 'sX(p[q]r)' >> "$FX";; 9) echo 'tX = "a(b"' >> "$FX";; *) echo "filler $i" >> "$FX";; esac
  i=$((i+1))
done
bad "a press that landed on another line is caught" 'pressed at caret0=8:8, not 7:8 (the line pressed is 9 <tX = "a(b">)' \
  "$(f18_verdict 0 1 "$(L 'op=bracket result=none caret0=8:8 word=- uri=file:///x')" none - 7:8 "$FX")"
ok "a press on the addressed line passes" ok \
  "$(f18_verdict 0 1 "$(L 'op=bracket result=jumped caret0=7:8 word=- uri=file:///x detail=at=8:12')" jumped at=8:12 7:8 "$FX")"
# 10. the line is found by content, so a fixture that gained or lost a line cannot silently shift the press
ok "lineof finds the addressed line" 8 "$(lineof "^sX(p\[q\]r)\$" "$FX")"
ok "lineof is empty for a token that is not there" "" "$(lineof "^zzznothere\$" "$FX")"
# 11. a token that is not in the fixture is a failure of the row with its own message, never a skip and never a pass
OUT=/tmp
f18_case '^zzznothere$' 0 none -
ok "a missing token reds the case" 0 "$FC_OK"
bad "a missing token says so" fixture-line-not-found "$FC_V"
# 12. the rows that press a fixture line by NUMBER check first that the line still holds what their text says, so a
#     fixture edit that adds or removes a line above them reds them with the line they actually read instead of
#     typing into a different line and redding with a message that names the wrong cause.
ATD=/tmp/atlinefx.$$; mkdir -p "$ATD"; OUT=$ATD
printf 'first\nsecond\n\ntarget line\n' > "$OUT/dev-br.js"
AL=1; AV=; aland 4 "^target line\$"
ok "a line that still matches passes the pre-check" 1 "$AL"
ok "and the pre-check says which line it read" "line 4 is <target line>" "$AV"
AL=1; AV=; aland 2 "^target line\$"
ok "a line that moved reds the pre-check" 0 "$AL"
bad "and it names the line it found instead" 'line 2 is <second>, not <^target line$>' "$AV"
AL=1; AV=; aland 3 empty
ok "an empty scratch line passes the empty pre-check" 1 "$AL"
AL=1; AV=; aland 2 empty
ok "a scratch line that is no longer empty reds" 0 "$AL"
bad "and it says what is there" 'line 2 is <second>, expected it empty' "$AV"
AL=1; AV=; aland 9 "^target line\$"
ok "a line past the end of the device copy reds" 0 "$AL"
bad "and it says the line is missing" 'line 9 is past the end of the device copy' "$AV"
AL=1; AV=; aland 4 "^target line\$"; aland 3 empty
ok "two addresses in one row fold into one verdict" 1 "$AL"
ok "and both lines are reported" "line 4 is <target line>; line 3 is still empty" "$AV"
rm -rf "$ATD"
rm -f "$FX"

# 12. the detail a case demands: a dash must stay a dash. Passing it through as at=<line>:- is how the first run of
#     these rows red three cases that had declined correctly, so the conversion is checked on its own.
ok "a dash detail stays a dash" - "$(f18_detail 9 -)"
ok "an empty detail stays a dash" - "$(f18_detail 9 '')"
ok "a column detail names the line it pressed" "at=8:13" "$(f18_detail 8 13)"

# 13. THE GUARD THIS FILE IS NOW ALLOWED TO SKIP IS STILL THE GUARD A LEG GETS. In library mode neither the trap nor
#     device_select_require runs, which is the point; a real leg still has to refuse with one device, and the refusal has
#     to carry the marker mutation_harness.py reads, or a subject with no device is reported as "could not be made to
#     fail" instead of "not measured here" - the collapse that redded the full gate on 40c050b9.
AB=$(env -u ANDROID_SERIAL ADB_BIN=false bash -c '. "$1/lib/device_select.inc.sh"; device_select_require' _ "$HERE" 2>&1)
ok "a leg with no device exits 2" 2 "$?"
bad "and refuses in the sentence a human reads" 'device: REFUSED - no single device' "$AB"
bad "and carries the marker a harness reads" 'SUBJECT-ABSTAINED:' "$AB"

echo "bracket_selftest: $((P+F)) checks, $P PASS / $F FAIL"
[ "$F" = 0 ]

#!/usr/bin/env bash
# Self-test for menubar_seen.py. Usage: menubar_seen_selftest.sh
# Each case is a set of dumps the row could hold: the one it used to hold (two identical dumps, the swipe landing
# under the bar), the one it holds when the swipe works, and a set that is genuinely missing a group. A checker
# that cannot tell those apart cannot tell a bar with eleven groups from a bar with eight.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
EXP=File,Settings,Edit,Search,View,Go,Code,Run,Terminal,Git,Remote
mk() { # file names...
  local f=$1; shift
# PAYLOAD kind=synthetic assumption="the menu bar is one row of nodes whose text is the label and whose bounds share a top edge, and the bar's own y is read from the dump rather than assumed, so a bar drawn at another height still reads (the labels are the app's own list, not a capture)"
  { echo '<hierarchy rotation="0">'
    local x=100
    for n in "$@"; do printf '<node text="%s" bounds="[%d,74][%d,100]" />\n' "$n" $x $((x+60)); x=$((x+70)); done
    echo '</hierarchy>'; } > "$f"
}
P=0; F=0
ck() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "  ok   $1"; else F=$((F+1)); echo "  FAIL $1 (want $2, got $3)"; fi; }
LEFT=(File Settings Edit Search View Go Code Run)
RIGHT=(Terminal Git Remote)
mk "$T/left.xml" "${LEFT[@]}"
cp "$T/left.xml" "$T/left2.xml"                       # the old row: the swipe moved nothing, so both dumps match
mk "$T/right.xml" "${RIGHT[@]}"
mk "$T/short.xml" File Settings Edit Search View Go Code        # Run missing, nothing off screen to supply it

out=$(python3 "$HERE/menubar_seen.py" --expect "$EXP" "$T/left.xml" "$T/left2.xml"); rc=$?
# SABOTAGE=1 flips this case's expectation: mutation_harness.py requires every self-test to be able to fail.
WANT_MENU=1; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_MENU=9; fi
ck "two identical dumps red: the bar's right-hand groups were never reached" "$WANT_MENU" "$rc"
ck "and the red names them" "missing: Terminal Git Remote" "$(printf '%s' "$out" | sed 's/.*; //')"

out=$(python3 "$HERE/menubar_seen.py" --expect "$EXP" "$T/left.xml" "$T/right.xml"); rc=$?
ck "a dump from each end passes" 0 "$rc"
ck "and it counts the union, not one dump" "found 11/11 groups across 2 dump(s)" "$out"

out=$(python3 "$HERE/menubar_seen.py" --expect "$EXP" "$T/short.xml" "$T/right.xml"); rc=$?
ck "a set with one group absent from every dump reds" 1 "$rc"
ck "and names that one" "missing: Run" "$(printf '%s' "$out" | sed 's/.*; //')"

ck "a missing dump file is not a crash" 1 "$(python3 "$HERE/menubar_seen.py" --expect "$EXP" "$T/nope.xml" >/dev/null; echo $?)"
ck "the bar's own y comes out of the dump" 74 "$(python3 "$HERE/menubar_seen.py" --expect "$EXP" --bar-y "$T/left.xml")"
# A welcome screen carries a 'Search' field far below the bar: taking the first matching node swiped at that field.
# PAYLOAD kind=synthetic assumption="a welcome screen carries a 'Search' field far below the bar, so a probe that takes the first node with a matching text swipes at that field instead of the menu - these coordinates are the shape that made the old probe miss"
{ echo '<hierarchy rotation="0">'
  printf '<node text="File" bounds="[153,74][209,100]" />\n'
  printf '<node text="Search" bounds="[20,296][101,340]" />\n'
  printf '<node text="Settings" bounds="[251,74][375,100]" />\n'
  echo '</hierarchy>'; } > "$T/decoy.xml"
ck "a lone match below the bar does not move the swipe" 74 "$(python3 "$HERE/menubar_seen.py" --expect "$EXP" --bar-y "$T/decoy.xml")"
ck "bad usage is its own exit" 2 "$(python3 "$HERE/menubar_seen.py" >/dev/null 2>&1; echo $?)"
echo "menubar_seen_selftest: $((P+F)) checks, $P PASS / $F FAIL"
[ "$F" = 0 ]

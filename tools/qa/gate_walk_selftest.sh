#!/usr/bin/env bash
# W14's JUDGEMENT, WITHOUT A DEVICE.
#
# gate_walk's regression step runs every prior feature's row script on the same build and decides whether any of them
# reported a FAIL. Until GATE 20 the exit code carried that answer, so reading rc was enough. A row script with a FAIL
# row now exits 0 - that is the whole point of the cut, because a mutation leg asks for a FAIL - so rc alone would have
# read a red regression as green. The judgement moved to the ledger, and this drives it.
#
# The case that matters is the second one: a FAIL row on a script that exited 0. That is the shape that would have gone
# green, and nothing in the walk would have said so.
#
# The function is read out of gate_walk.sh rather than sourced: gate_walk.sh is a driver and sourcing it would start a
# walk. If the function is not there, this test exits 2 - a test that reached nothing is not a pass.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
fn=$(awk '/^reg_verdict\(\)/{on=1} on{print} on && /^}$/{exit}' "$HERE/gate_walk.sh")
if [ -z "$fn" ]; then
  echo "gate_walk_selftest: could not read reg_verdict out of gate_walk.sh; the judgement this test exists for is not there"
  exit 2
fi
eval "$fn"
fails=0; checks=0
check() { checks=$((checks+1)); if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (want $3, got $2)"; fails=$((fails+1)); fi; }
v() { reg_verdict "$1" "$2" && echo green || echo red; }

echo "a clean script:"
# SABOTAGE=1 flips this case's expectation: mutation_harness.py requires every self-test to be able to fail.
WANT_GW=green; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_GW=__sabotaged__; fi
check "no FAIL row and rc 0 -> green" "$(v 0 0)" "$WANT_GW"
echo "the case that used to be silent:"
check "a FAIL row on a script that exited 0 -> red" "$(v 1 0)" red
echo "a script that died:"
check "rc 1 with no FAIL row -> red" "$(v 0 1)" red
check "rc 2 with a FAIL row -> red" "$(v 1 2)" red
# THE NODE READERS, WHICH NAME THE QUESTION THEY ASK. W07-NODES was read as a miscount because the row asked for an exact
# text attribute and the reader of its evidence asked whether the dump contained the word - two right answers to two
# different questions. These cases pin the difference: a dump whose only Editor node says "Editor settings" must answer 0 to
# an exact-text call and 1 to a substring call, so a row can never again answer a substring question with an exact match.
for fn in _node_count nodes_text nodes_contains nodes_desc nodes_desc_exact nodes_match; do
  body=$(awk -v f="$fn" '$0 ~ "^" f "\\(\\)" {on=1} on{print} on && /^}$/{exit}' "$HERE/gate_walk.sh")
  if [ -z "$body" ]; then
    echo "gate_walk_selftest: could not read $fn out of gate_walk.sh; the readers this test exists for are not there"
    exit 2
  fi
  eval "$body"
done
T=$(mktemp -d)
printf '%s\n' '<?xml version="1.0"?><hierarchy>' \
  '<node class="android.widget.TextView" text="Editor settings" />' \
  '<node class="android.widget.TextView" content-desc="Editor" text="" />' \
  '<node class="android.widget.TextView" text="Editor" />' \
  '</hierarchy>' > "$T/three.xml"
printf '%s\n' '<?xml version="1.0"?><hierarchy><node class="android.widget.TextView" text="Editor settings" /></hierarchy>' > "$T/one.xml"
# THE SAME DIFFERENCE, ONE ATTRIBUTE OVER, AND IT IS THE ONE THREE ROWS NEEDED. W1B asks about ONE tab's own close button
# and W08 asks for 0 close-settings nodes; a substring call counts a tab named "Close tab Welcome back" for the first and a
# sheet labelled "Close settings and more" for the second. The exact-desc reader is the call those rows' words always meant.
printf '%s\n' '<?xml version="1.0"?><hierarchy>' \
  '<node class="android.widget.TextView" content-desc="Close tab Welcome" />' \
  '<node class="android.widget.TextView" content-desc="Close tab Welcome back" />' \
  '</hierarchy>' > "$T/descs.xml"
echo "the node readers:"
OUT=$T
check "an exact-text call counts only the node whose text is exactly Editor" "$(nodes_text three Editor)" 1
check "a substring call counts every node whose text contains Editor"      "$(nodes_contains three Editor)" 2
check "a content-desc call counts the node that carries it there"          "$(nodes_desc three Editor)" 1
check "an exact-text call answers 0 on a dump whose only Editor is a longer string" "$(nodes_text one Editor)" 0
check "the same dump answers 1 to the substring call"                      "$(nodes_contains one Editor)" 1
# THE REGEX READER IS THE FOURTH QUESTION, AND IT IS THE ONE A BARE nodes() WAS ALREADY ANSWERING WITHOUT SAYING SO. A row
# that wants "the text matches Ln <n>, Col <n>" is not asking for a substring and not for an exact value; naming it keeps
# the two literal readers from being used where a pattern is meant.
check "a regex call matches a shape the exact and substring calls do not"  "$(nodes_match three '^Editor$')" 1
check "the same regex call answers 0 where the text is longer"             "$(nodes_match one '^Editor$')" 0
check "a regex call finds a status-line shape"                            "$(nodes_match three 'Edi[a-z]+ settings')" 1
echo "the exact content-desc, which three rows needed:"
check "an exact-desc call counts the tab whose desc is exactly that"       "$(nodes_desc_exact descs 'Close tab Welcome')" 1
check "and counts the longer name only when it is the whole desc"         "$(nodes_desc_exact descs 'Close tab Welcome back')" 1
check "a substring desc call counts both, which is the question it asks"   "$(nodes_desc descs 'Close tab Welcome')" 2
rm -rf "$T"
echo "gate_walk_selftest: $checks checks, $fails failed"
[ "$fails" = 0 ]

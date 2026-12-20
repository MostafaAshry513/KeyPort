#!/usr/bin/env bash
# Device-free self-test for tools/qa/lib/term_applets.inc.sh. Run: bash tools/qa/term_applets_selftest.sh
set -u
. "$(dirname "$0")/lib/term_applets.inc.sh"
bad=0; n=0
# SABOTAGE=1 FLIPS ONE CASE'S EXPECTATION, and that is the point: tools/qa/mutation_harness.py runs every self-test with
# the switch and requires it to fail. A self-test that cannot be made to fail has not been shown to test anything - it
# passes whether or not the predicate works.
WANT=1; if [ "${SABOTAGE:-0}" = 1 ]; then WANT=0; fi
ck() { n=$((n+1)); if [ "$2" = "$3" ]; then printf '%-50s expect %s got %s  PASS\n' "$1" "$2" "$3"; else printf '%-50s expect %s got %s  FAIL\n' "$1" "$2" "$3"; bad=$((bad+1)); fi; }

# PAYLOAD kind=synthetic assumption="the app shell prompt is keyport$ with a trailing space, and the core fixture prints APPLET-CORE-OK then APPLET-GONE once mkdir/cp/mv/rm/ls have run - the two markers ta_core_ok reads"
CORE=$'keyport$ sh kp_core.sh\nAPPLET-CORE-OK\nAPPLET-GONE\nkeyport$ '
# PAYLOAD kind=synthetic assumption="the same prompt with the removal marker absent, which is what a run that created the file and failed to remove the directory prints"
CORE_HALF=$'keyport$ sh kp_core.sh\nAPPLET-CORE-OK\nkeyport$ '
# PAYLOAD kind=synthetic assumption="sort piped to uniq -c prints its counts right-aligned in a fixed field, as the device coreutils does, and echo TEXT-OK prints the marker the hash row reads"
TEXT=$'keyport$ printf "b\\na\\nb\\n" | sort | uniq -c\n      1 a\n      2 b\nkeyport$ echo TEXT-OK\nTEXT-OK\nkeyport$ '
# PAYLOAD kind=synthetic assumption="a command the image does not carry prints /system/bin/sh: ls: not found and nothing else, which is the PATH failure ta_absent_ok names"
NOPATH=$'keyport$ ls\n/system/bin/sh: ls: not found\nkeyport$ '

ck "core: both markers present"          "$WANT" "$(ta_core_ok "$CORE")"
ck "core: the removal did not happen"    0 "$(ta_core_ok "$CORE_HALF")"
ck "text: sort|uniq counted the fixture" 1 "$(ta_text_ok "$TEXT")"
ck "text: an unrun pipeline says nothing" 0 "$(ta_text_ok "$NOPATH")"
ck "hash: the digest is in the node"     1 "$(ta_hash_ok "$TEXT" 'TEXT-OK')"
ck "hash: a missing digest is not a pass" 0 "$(ta_hash_ok "$TEXT" 'deadbeef')"
ck "absent: names the PATH failure"      1 "$(ta_absent_ok "$NOPATH")"
ck "absent: not on a working shell"      0 "$(ta_absent_ok "$CORE")"

echo "checks $n, failed $bad"
[ "$bad" = 0 ]

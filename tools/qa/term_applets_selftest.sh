#!/usr/bin/env bash
# Device-free self-test for tools/qa/lib/term_applets.inc.sh. Run: bash tools/qa/term_applets_selftest.sh
set -u
. "$(dirname "$0")/lib/term_applets.inc.sh"
bad=0; n=0
ck() { n=$((n+1)); if [ "$2" = "$3" ]; then printf '%-50s expect %s got %s  PASS\n' "$1" "$2" "$3"; else printf '%-50s expect %s got %s  FAIL\n' "$1" "$2" "$3"; bad=$((bad+1)); fi; }

CORE=$'keyport$ sh kp_core.sh\nAPPLET-CORE-OK\nAPPLET-GONE\nkeyport$ '
CORE_HALF=$'keyport$ sh kp_core.sh\nAPPLET-CORE-OK\nkeyport$ '
TEXT=$'keyport$ printf "b\\na\\nb\\n" | sort | uniq -c\n      1 a\n      2 b\nkeyport$ echo TEXT-OK\nTEXT-OK\nkeyport$ '
NOPATH=$'keyport$ ls\n/system/bin/sh: ls: not found\nkeyport$ '

ck "core: both markers present"          1 "$(ta_core_ok "$CORE")"
ck "core: the removal did not happen"    0 "$(ta_core_ok "$CORE_HALF")"
ck "text: sort|uniq counted the fixture" 1 "$(ta_text_ok "$TEXT")"
ck "text: an unrun pipeline says nothing" 0 "$(ta_text_ok "$NOPATH")"
ck "hash: the digest is in the node"     1 "$(ta_hash_ok "$TEXT" 'TEXT-OK')"
ck "hash: a missing digest is not a pass" 0 "$(ta_hash_ok "$TEXT" 'deadbeef')"
ck "absent: names the PATH failure"      1 "$(ta_absent_ok "$NOPATH")"
ck "absent: not on a working shell"      0 "$(ta_absent_ok "$CORE")"

echo "checks $n, failed $bad"
[ "$bad" = 0 ]

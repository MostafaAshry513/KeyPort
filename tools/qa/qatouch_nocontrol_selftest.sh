#!/usr/bin/env bash
# Self-test for the qa_touch verdict predicates. Usage: qatouch_nocontrol_selftest.sh
# Every case removes one fact from a passing set and requires a red, so a predicate that has stopped reading one
# of its facts fails here instead of passing rows on the device. SABOTAGE=1 makes every predicate pass, which must
# turn the "red" cases green - that is what shows this selftest can itself go red.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
P=0; F=0
ck() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "  ok   $1"; else F=$((F+1)); echo "  FAIL $1 (want $2, got $3)"; fi; }
if [ "${SABOTAGE:-0}" = 1 ]; then
  echo "SABOTAGE=1: every predicate passes"
  tv_recents_ok() { return 0; }; guest_ok() { return 0; }
  term_menu_ok() { return 0; }; term_close_ok() { return 0; }; chooser_verdict() { echo PASS; }
  link_verdict() { echo PASS; }
else . "$HERE/qatouch_pred.sh"; fi
yn() { if "$@" >/dev/null 2>&1; then echo 1; else echo 0; fi; }

# LINK2-LINK7, LINK10: the guard is that the in-app loopback self-test ran, the assertion is that area's own marker.
# A missing marker while the self-test ran has to be a FAIL - the row's whole job is to say the feature broke - and
# MANUAL is kept for the case that measured nothing at all. Under the shape this replaces, every FAIL case below was
# a MANUAL, which is how seven rows could never report a regression.
ck "LINK row, self-test ran, marker logged: PASS"      PASS   "$(link_verdict 1 3)"
ck "LINK row, self-test ran, marker missing: FAIL"     FAIL   "$(link_verdict 0 2)"
ck "LINK row, self-test never ran: MANUAL, not a pass" MANUAL "$(link_verdict 0 0)"
ck "LINK row, marker logged repeatedly: PASS"          PASS   "$(link_verdict 4 4)"
ck "LINK row, a count that is not a number: no pass"   MANUAL "$(link_verdict REFUSED REFUSED)"

# TV5: tab named the file, panel shown, name listed, no numeric id
ck "TV5 all four facts: pass"          1 "$(yn tv_recents_ok 1 1 1 0)"
ck "TV5 no tab named the file: red"    0 "$(yn tv_recents_ok 0 1 1 0)"
ck "TV5 no Recents panel: red"         0 "$(yn tv_recents_ok 1 0 1 0)"
ck "TV5 panel but the file is not in it: red" 0 "$(yn tv_recents_ok 1 1 0 0)"
ck "TV5 listed by numeric content id: red"    0 "$(yn tv_recents_ok 1 1 1 2)"

# GUEST1: the menu offers Join as Guest and tapping it opens the guest screen
ck "GUEST1 both facts: pass"           1 "$(yn guest_ok 1 1)"
ck "GUEST1 menu item absent: red"      0 "$(yn guest_ok 0 1)"
ck "GUEST1 item present, screen never opened: red" 0 "$(yn guest_ok 1 0)"

# MB3: New Terminal opens the panel, the header + adds one
ck "MB3 all four facts: pass"          1 "$(yn term_menu_ok 'Terminal 1/1' 'Terminal 2/2' 1 1)"
ck "MB3 panel never opened: red"       0 "$(yn term_menu_ok none 'Terminal 2/2' 1 1)"
ck "MB3 + did not add one: red"        0 "$(yn term_menu_ok 'Terminal 1/1' 'Terminal 1/1' 1 1)"
ck "MB3 + never tapped: red"           0 "$(yn term_menu_ok 'Terminal 1/1' 'Terminal 2/2' 0 1)"
ck "MB3 Terminal menu never opened: red" 0 "$(yn term_menu_ok 'Terminal 1/1' 'Terminal 2/2' 1 0)"
# The row's verdict expression, written the way the row writes it. This is the shape that broke: a command
# substitution wrapped in another one runs "1" as a program and the row reds with its facts satisfied.
ck "MB3 row expression, facts hold: 1" 1 "$(term_menu_ok 'Terminal 1/1' 'Terminal 2/2' 1 1 && echo 1 || echo 0)"
ck "MB3 row expression, menu never opened: 0" 0 "$(term_menu_ok 'Terminal 1/1' 'Terminal 2/2' 1 0 && echo 1 || echo 0)"

# MB3 second row: x closes down to a hidden panel
ck "MB3 close both x: pass"            1 "$(yn term_close_ok 'Terminal 1/1' '' 1 1)"
ck "MB3 first x did nothing: red"      0 "$(yn term_close_ok 'Terminal 2/2' '' 1 1)"
ck "MB3 panel still shown after the 2nd x: red" 0 "$(yn term_close_ok 'Terminal 1/1' 'Terminal 1/1' 1 1)"
ck "MB3 x taps missed: red"            0 "$(yn term_close_ok 'Terminal 1/1' '' 0 1)"
# TV1/TV5: the chooser verdict. A tap on the resolver's "Just once" button does nothing while it is enabled="false",
# so "the app was never asked" and "the app was asked and died" must not share a verdict: the first is a NO-SIGNAL
# (MANUAL, never a pass), the second is a product FAIL that the alive/crash probe must still be able to catch.
ck "TV1 tab active: pass"                       PASS   "$(chooser_verdict 1 0 1)"
ck "TV1 tab active while the chooser was stuck: pass" PASS "$(chooser_verdict 1 1 0)"
ck "TV1 chooser dismissed, no tab: fail"        FAIL   "$(chooser_verdict 0 0 1)"
ck "TV1 chooser stuck, launch observed then dead: fail" FAIL "$(chooser_verdict 0 1 1)"
ck "TV1 chooser stuck, no launch ever: manual"  MANUAL "$(chooser_verdict 0 1 0)"

echo "qatouch_nocontrol_selftest: $((P+F)) checks, $P PASS / $F FAIL"
[ "$F" = 0 ]

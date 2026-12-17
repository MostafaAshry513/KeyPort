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
  chooser_up() { return 1; }; keyport_front() { echo 0; }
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
# AN AREA THAT NEVER REPORTED IS NOT A VERDICT ON THE APP. The self-test runs its areas in sequence and stops on the
# first abort, so the areas behind it log neither their ok line nor their own FAILED line. That is the shape run
# 49984135673 wrote as two FAILs (LINK5, LINK7) for areas the app never reached.
ck "LINK row, the area never reported while the self-test ran: NO-SIGNAL" NO-SIGNAL "$(link_verdict 0 7 0)"
ck "LINK row, the area reported its own FAILED line: FAIL"     FAIL   "$(link_verdict 0 7 1)"
ck "LINK row, two arguments keep the FAIL they always had"     FAIL   "$(link_verdict 0 2)"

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
ck "app launched by VIEW, no tab: fail"         FAIL   "$(chooser_verdict 0 0 1)"
ck "chooser still on screen, no VIEW launch: manual" MANUAL "$(chooser_verdict 0 1 0)"
ck "bare am start -n inside the window, chooser still up: manual" MANUAL "$(chooser_verdict 0 1 0)"
ck "bare am start -n inside the window, chooser gone, no tab: manual" MANUAL "$(chooser_verdict 0 0 0)"
ck "chooser still on screen even with a VIEW launch recorded: manual" MANUAL "$(chooser_verdict 0 1 1)"

# THE MANUAL BRANCH HAS TO BE REACHABLE, NOT ONLY CORRECT. chooser_up replaces a probe that grepped a uiautomator dump for a
# line that was exactly "Open with". A dump is one long line, so that pattern could never match: CHOOSER_STUCK was 0 in every
# run the script ever had, and the MANUAL branch below was never executed once - a rule that was written, correct, and dead.
# So the probe is run here against dumps shaped like the screens it has to tell apart, and the branch is driven from the probe's
# answer, not from a constant. The anchored-pattern case is the witness for why the old probe was quiet.
FIX=$(mktemp -d); trap 'rm -rf "$FIX"' EXIT
# PAYLOAD kind=synthetic assumption="the resolver screen is the system package 'android' showing a chooser node with empty text, which is the fact the probe must read as the chooser"
printf '%s\n' '<hierarchy rotation="0"><node index="0" text="" resource-id="" class="android.widget.FrameLayout" package="android" content-desc="" checkable="false" checked="false" clickable="false" enabled="true" bounds="[0,0][1080,2400]"><node index="0" text="Open with" class="android.widget.TextView" package="android" enabled="true" bounds="[40,300][1040,360]" /><node index="1" text="KeyPort" class="android.widget.TextView" package="android" enabled="true" bounds="[40,420][1040,480]" /><node index="2" text="Just once" class="android.widget.Button" package="android" enabled="true" bounds="[560,2200][780,2280]" /><node index="3" text="Always" class="android.widget.Button" package="android" enabled="true" bounds="[800,2200][1040,2280]" /></node></hierarchy>' > "$FIX/chooser.xml"
# PAYLOAD kind=synthetic assumption="KeyPort's own window is package app.keyport.ide with no chooser node, the screen the probe must not call a chooser"
printf '%s\n' '<hierarchy rotation="0"><node index="0" text="" resource-id="" class="android.widget.FrameLayout" package="app.keyport.ide" enabled="true" bounds="[0,0][1080,2400]"><node index="0" text="ta.txt" class="android.widget.TextView" package="app.keyport.ide" enabled="true" bounds="[0,0][300,120]" /></node></hierarchy>' > "$FIX/app.xml"
# PAYLOAD kind=synthetic assumption="the document picker is package com.android.documentsui, the third screen the probe must not call a chooser; the three package names are the whole discrimination and no capture of them exists in the tree"
printf '%s\n' '<hierarchy rotation="0"><node index="0" text="" resource-id="" class="android.widget.FrameLayout" package="com.android.documentsui" enabled="true" bounds="[0,0][1080,2400]"><node index="0" text="Open with" class="android.widget.TextView" package="com.android.documentsui" enabled="true" bounds="[40,300][1040,360]" /></node></hierarchy>' > "$FIX/picker.xml"
ck "chooser_up: the resolver screen is the chooser"        1 "$(yn chooser_up "$FIX/chooser.xml")"
ck "chooser_up: KeyPort's own window is not"               0 "$(yn chooser_up "$FIX/app.xml")"
ck "chooser_up: a picker titled Open with is not"          0 "$(yn chooser_up "$FIX/picker.xml")"
ck "chooser_up: a dump that is not there is not a chooser" 0 "$(yn chooser_up "$FIX/absent.xml")"
ck "the anchored probe this replaced cannot see a one-line dump" 0 "$(grep -qi '^open with$' "$FIX/chooser.xml" && echo 1 || echo 0)"
ck "keyport_front: KeyPort's window"                       1 "$(keyport_front "$FIX/app.xml")"
ck "keyport_front: the resolver screen"                    0 "$(keyport_front "$FIX/chooser.xml")"
ck "TV1 with the chooser up on disk: NO-SIGNAL, not FAIL"  MANUAL "$(chooser_verdict 0 "$(yn chooser_up "$FIX/chooser.xml")" 0)"
ck "TV1 with the chooser up on disk, a VIEW launch recorded: still NO-SIGNAL" MANUAL "$(chooser_verdict 0 "$(yn chooser_up "$FIX/chooser.xml")" 1)"
ck "TV1 with the app on screen and a VIEW launch, no tab: FAIL" FAIL "$(chooser_verdict 0 "$(yn chooser_up "$FIX/app.xml")" 1)"

echo "qatouch_nocontrol_selftest: $((P+F)) checks, $P PASS / $F FAIL"
[ "$F" = 0 ]

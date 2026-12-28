#!/usr/bin/env bash
# ux1_welcome_selftest.sh - prove the Welcome row names a read that failed, instead of reading it as zero.
#
# WHY THIS EXISTS
#   The row shipped with six reads written `WEL0=$(grep -c ... 2>/dev/null); WEL0=${WEL0:-0}`. grep exits 1 when the
#   pattern is absent, which is a reading, and 2 when the file could not be read, which is not one - the default turned
#   both into zero, and the row then compared that zero and reported a verdict about the product. It was doing the thing
#   it exists to catch. The fix keeps the exit status (lib/welcome_tree.inc.sh rd()) and has every branch say which read
#   failed. Nothing on a green run shows whether that still holds, so this test drives the same file the row sources
#   against fixtures and asserts the decision, including the case the defect lived in.
#
#   No device is needed and none is stubbed: the library takes the three files the row took, so the fixtures ARE the
#   dumps and the logcat capture.
#
# USAGE
#   bash tools/qa/ux1_welcome_selftest.sh        exit 0 when every case behaves, 1 when one does not
#   SABOTAGE=1 bash tools/qa/ux1_welcome_selftest.sh   the pre-fix rd() is put back; the read case must red
set -u

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
INC=tools/qa/lib/welcome_tree.inc.sh
ROW=tools/qa/ux1_rows.sh
[ -f "$INC" ] || { echo "ux1_welcome_selftest: $INC is missing"; exit 2; }

# PAYLOAD kind=synthetic assumption="a uiautomator dump carries one text attribute per node, so the Welcome page is the node whose text is Welcome and the chord is printed beside it"
WEL='<hierarchy rotation="0"><node text="Welcome" bounds="[0,0][1080,200]"/><node text="Ctrl+B File tree" bounds="[0,300][1080,400]"/></hierarchy>'
# PAYLOAD kind=synthetic assumption="the file tree header is the node whose text is No folder, and its prompt names the folder chord"
TREE='<hierarchy rotation="0"><node text="No folder" bounds="[0,0][600,80]"/><node text="Ctrl+Shift+O to open a folder"/></hierarchy>'
CLOSED='12-12 02:35:00.000  900  900 I KeyPort: welcome.close reason=tree'

# THE LIBRARY READS AND DECIDES, AND WRITES NO ROW: it hands back WT_STATE (verdict or abstain), WT_OK, and either the
# evidence or the reason. The row writes its own ids with them, which is why this test asserts the decision rather than a
# table row - and why no emitter is copied into any file.

pass=0; fail=0
run() { # name snippet
  local name=$1
  OUT=$tmp/out-$name; mkdir -p "$OUT"
  (
    # THE PATH IS LITERAL SO source_path_check RESOLVES IT instead of recording one more dynamic source in the tree.
    . tools/qa/lib/welcome_tree.inc.sh
    # SABOTAGE=1 PUTS THE PRE-FIX rd() BACK: 2>/dev/null then a default, which is the shape the six findings were. It is
    # defined after the library is sourced, so every read in the file goes through it.
    if [ "${SABOTAGE:-0}" = 1 ]; then
      rd() { RD_N=$(grep -c -- "$2" "$1" 2>/dev/null); RD_N=${RD_N:-0}; }
    fi
    eval "$2"
  ) > "$OUT/printed.txt" 2>&1
  rc=$?
  PRINTED=$(cat "$OUT/printed.txt" 2>/dev/null)
}
check() { # name condition
  if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1));
    echo "     rc=$rc"; echo "     printed=$(printf '%s' "$PRINTED" | head -c 400)"; fi
}

# THE POSITIVE CASE, and the only one that may PASS: the page is up, the chord closed it, the drawer is drawn, the app
# logged the close it caused, and the control's cold start left the page where it was.
d=$tmp/good; mkdir -p "$d"
printf '%s\n' "$WEL" > "$d/before.xml"; printf '%s\n' "$TREE" > "$d/after.xml"; printf '%s\n' "$CLOSED" > "$d/log.txt"; printf '%s\n' "$WEL" > "$d/ctl.xml"
run good "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE ok=\$WT_OK control=\$WT_RAN_CONTROL\"; welcome_tree_control_read '$d/ctl.xml' '$d/log.txt' \"\$WT_TREELOG\"; echo \"ctl=\$WT_CTL_STATE \$WT_CTL_OK\""
check 'a page that closed on the chord, with the drawer drawn and the app naming the tree, decides a pass' \
  'grep -q "state=verdict ok=1" <<< "$PRINTED"'
check 'and the control, which saw the page still there and no new close line, decides a pass too' \
  'grep -q "ctl=verdict 1" <<< "$PRINTED"'
check 'the row measured, so it asked for the control' 'grep -q "control=1" <<< "$PRINTED"'

# THE NEGATIVE CASE: the chord did nothing, the page is still on screen after it. Same files, one node left behind.
d=$tmp/stillopen; mkdir -p "$d"
printf '%s\n' "$WEL" > "$d/before.xml"; printf '%s\n' "$WEL" > "$d/after.xml"; printf '%s\n' "$CLOSED" > "$d/log.txt"
run stillopen "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE ok=\$WT_OK\""
check 'a page still on screen after the chord decides a fail, not a pass on the drawer alone' \
  'grep -q "state=verdict ok=0" <<< "$PRINTED"'

# THE DRAWER LEG ON ITS OWN: the page closed on the chord and the app named the tree, but no tree header was drawn, so
# the chord reached something and nothing came up to show for it. No other case leaves this leg alone - stillopen reds
# on the page node and good has all three - which is why deleting the header conjunct from WT_OK left this file green.
# PAYLOAD kind=synthetic assumption="a screen with no file tree header carries no No-folder node, and a prompt on it is still not a tree"
d=$tmp/nodrawer; mkdir -p "$d"
printf '%s\n' "$WEL" > "$d/before.xml"; printf '%s\n' '<hierarchy rotation="0"><node text="Ctrl+Shift+O to open a folder" bounds="[0,0][600,80]"/></hierarchy>' > "$d/after.xml"; printf '%s\n' "$CLOSED" > "$d/log.txt"
run nodrawer "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE ok=\$WT_OK\""
check 'a page that closed with no tree drawn decides a fail, not a pass on the close alone' \
  'grep -q "state=verdict ok=0" <<< "$PRINTED"'

# THE LOG LEG ON ITS OWN: the page closed and the drawer is drawn, but the app's own line attributes the close to another
# reason. The screen cannot tell that from the repair, which is the whole reason the row reads the log beside it.
# PAYLOAD kind=synthetic assumption="the app's close line carries its reason, so a close for another reason is the same tag with a different reason"
d=$tmp/nolog; mkdir -p "$d"
printf '%s\n' "$WEL" > "$d/before.xml"; printf '%s\n' "$TREE" > "$d/after.xml"; printf '%s\n' '12-12 02:35:00.000  900  900 I KeyPort: welcome.close reason=tab' > "$d/log.txt"
run nolog "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE ok=\$WT_OK\""
check 'a close the app attributes to another reason decides a fail, not a pass on the screen' \
  'grep -q "state=verdict ok=0" <<< "$PRINTED"'

# THE CONTROL'S OWN NEGATIVE: the page stayed, but a tree close the row never caused happened while it ran. The count
# the control compares against is the one the row read, so a second close line has to red the control and not the row.
d=$tmp/selfclose; mkdir -p "$d"
printf '%s\n' "$WEL" > "$d/before.xml"; printf '%s\n' "$TREE" > "$d/after.xml"; printf '%s\n' "$CLOSED" > "$d/log.txt"
{ printf '%s\n' "$CLOSED"; printf '%s\n' "$CLOSED"; } > "$d/log2.txt"; printf '%s\n' "$WEL" > "$d/ctl.xml"
run selfclose "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"row=\$WT_OK\"; welcome_tree_control_read '$d/ctl.xml' '$d/log2.txt' \"\$WT_TREELOG\"; echo \"ctl=\$WT_CTL_STATE \$WT_CTL_OK\""
check 'a second tree close during the control reds the control, not the row' \
  'grep -q "row=1" <<< "$PRINTED" && grep -q "ctl=verdict 0" <<< "$PRINTED"'

# THE CASE THE DEFECT LIVED IN. The file the row judges with exists and is not empty - so the empty-dump branch cannot
# stand in for this - but grep cannot read it. It exits 2, and the row has to say so and name the file. SABOTAGE=1 puts
# the default back, the read becomes a zero, and this case reds.
d=$tmp/unreadable; mkdir -p "$d/after.xml"; printf '%s\n' "$WEL" > "$d/before.xml"; printf '%s\n' "$CLOSED" > "$d/log.txt"
run unreadable "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE\"; echo \"why=\$WT_WHY\""
check 'a read that failed abstains naming the file, never a zero the row then judges' \
  '[ "${SABOTAGE:-0}" != 1 ] && grep -q "state=abstain" <<< "$PRINTED" && grep -q "could not be read from $d/after.xml" <<< "$PRINTED" && ! grep -q "state=verdict" <<< "$PRINTED"'

# THE LOG IS A READ TOO, and the same rule applies to it: a logcat capture that could not be read is not "the app never
# logged the close".
d=$tmp/logdir; mkdir -p "$d/log.txt"
printf '%s\n' "$WEL" > "$d/before.xml"; printf '%s\n' "$TREE" > "$d/after.xml"
run logdir "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE\"; echo \"why=\$WT_WHY\""
check 'a log capture that could not be read abstains naming it, rather than reporting that the app logged nothing' \
  'grep -q "state=abstain" <<< "$PRINTED" && grep -q "could not be read from $d/log.txt" <<< "$PRINTED"'

# A DUMP THAT WAS NEVER TAKEN. An empty file is a real reading (no nodes) but not a screen, and the row says which file.
d=$tmp/empty; mkdir -p "$d"
printf '%s\n' "$WEL" > "$d/before.xml"; : > "$d/after.xml"; printf '%s\n' "$CLOSED" > "$d/log.txt"
run empty "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE control=\$WT_RAN_CONTROL\"; echo \"why=\$WT_WHY\""
check 'an empty dump abstains naming the file, and does not ask for a control on a screen it never saw' \
  'grep -q "state=abstain control=0" <<< "$PRINTED" && grep -q "$d/after.xml" <<< "$PRINTED"'

# THE PAGE HAS TO BE THERE FIRST, or a chord that did nothing looks like one that closed a page nobody opened.
d=$tmp/nopage; mkdir -p "$d"
printf '%s\n' "$TREE" > "$d/before.xml"; printf '%s\n' "$TREE" > "$d/after.xml"; printf '%s\n' "$CLOSED" > "$d/log.txt"
run nopage "welcome_tree_read '$d/before.xml' '$d/after.xml' '$d/log.txt'; echo \"state=\$WT_STATE\"; echo \"why=\$WT_WHY\""
check 'a start screen with no Welcome page abstains instead of passing a chord that closed nothing' \
  'grep -q "state=abstain" <<< "$PRINTED" && grep -q "was not on screen before the chord" <<< "$PRINTED"'

# THE WELCOME ROW'S OWN SIX COUNTS, WHICH HAD THE SAME DEFECT. welcome_counts() reads the four dumps the row takes and
# keeps each grep's status, so a dump this run never wrote abstains the row instead of counting as a screen with no
# Welcome tab.
d=$tmp/counts; mkdir -p "$d"
# PAYLOAD kind=synthetic assumption="the second of the four dumps the Welcome row takes is the same window with a single Editor node, which is what a launch after the Welcome tab has closed draws"
printf '%s\n' "$WEL" > "$d/uw0.xml"; printf '%s\n' '<hierarchy><node text="Editor"/></hierarchy>' > "$d/uw1.xml"
# PAYLOAD kind=synthetic assumption="the third dump is that Editor-only window again and the fourth is the Welcome page back, so the four counts read one launch that lost the tab and one that still has it"
printf '%s\n' '<hierarchy><node text="Editor"/></hierarchy>' > "$d/uw2.xml"; printf '%s\n' "$WEL" > "$d/uw3.xml"
run counts "welcome_counts '$d/uw0.xml' '$d/uw1.xml' '$d/uw2.xml' '$d/uw3.xml'; echo \"state=\$WC_STATE w0=\$WC_W0 t1=\$WC_T1 u1=\$WC_U1 t2=\$WC_T2 t3=\$WC_T3\""
check 'four readable dumps decide a verdict, and the counts are the nodes in them' \
  '[ "${SABOTAGE:-0}" != 1 ] && grep -q "state=verdict w0=1 t1=0 u1=0 t2=0 t3=1" <<< "$PRINTED"'

# A DUMP THIS RUN NEVER WROTE. grep exits 2, and that is not "the second launch showed no Welcome tab".
d=$tmp/nodump; mkdir -p "$d"
printf '%s\n' "$WEL" > "$d/uw0.xml"; printf '%s\n' "$WEL" > "$d/uw1.xml"; printf '%s\n' "$WEL" > "$d/uw3.xml"
run nodump "welcome_counts '$d/uw0.xml' '$d/uw1.xml' '$d/uw2.xml' '$d/uw3.xml'; echo \"state=\$WC_STATE\"; echo \"why=\$WC_WHY\""
check 'a dump that was never written abstains naming it, not zero Welcome tabs on the second launch' \
  'grep -q "state=abstain" <<< "$PRINTED" && grep -q "could not be read from $d/uw2.xml" <<< "$PRINTED"'

# THE CASE THE DEFECT LIVED IN: the dump exists and is not empty, so the empty-dump branch cannot stand in for this, but
# grep cannot read it. SABOTAGE=1 puts the default back, the read becomes a zero, and this case reds.
d=$tmp/countdir; mkdir -p "$d/uw2.xml"
printf '%s\n' "$WEL" > "$d/uw0.xml"; printf '%s\n' "$WEL" > "$d/uw1.xml"; printf '%s\n' "$WEL" > "$d/uw3.xml"
run countdir "welcome_counts '$d/uw0.xml' '$d/uw1.xml' '$d/uw2.xml' '$d/uw3.xml'; echo \"state=\$WC_STATE\"; echo \"why=\$WC_WHY\""
check 'a count the row could not read abstains naming the file, never a zero it then judges' \
  '[ "${SABOTAGE:-0}" != 1 ] && grep -q "state=abstain" <<< "$PRINTED" && grep -q "could not be read from $d/uw2.xml" <<< "$PRINTED"'

# CODE LINES ONLY: the row's own comment quotes the defect (`${W0:-0}`, `${T1:-1}`) to explain it, and a check that read
# comments would red on the explanation of the bug rather than on the bug.
check 'the Welcome row takes its six counts from welcome_counts and keeps no defaulted value' \
  'grep -q "welcome_counts" "$ROW" && ! grep -v "^[[:space:]]*#" "$ROW" | grep -q -e "\${W0:-0}" -e "\${T1:-1}" -e "\${T3:-0}" -e "\${U1:-0}"'

# THE ROW RUNS THIS FILE, NOT A COPY OF IT, and it keeps its own ids: a library the row stops sourcing is a test of code
# nobody runs, a second rd() in the row is the drift this file exists to prevent, and an id that moves into a library
# leaves ROW_INDEX - which is derived from the row scripts - without a row.
check 'ux1_rows.sh sources this library, carries no rd() of its own, and still writes both ids' \
  'grep -q "lib/welcome_tree.inc.sh" "$ROW" && grep -q "welcome_tree_read" "$ROW" && ! grep -q "^rd()" "$ROW" && grep -q "UX1-WELCOME-TREE-CTL" "$ROW"'

echo "ux1_welcome_selftest: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
exit 0

#!/usr/bin/env bash
# device_wedged_selftest.sh - the device-health gate, measured on the host. No device, no adb.
#
# THE PROPERTY. The first null root node from uiautomator marks the leg's device wedged. From that moment the walk takes no
# new rows, and every row after it is recorded NOT-RUN with the device's own sentence - NOT-RUN and not NO-SIGNAL, because
# NO-SIGNAL says the row tried and saw nothing, and these rows never tried. A wedged device costs one row, not eleven.
#
# WHY THE SUBJECT IS THE EMITTER AND NOT A MOCK OF IT. The row writers are where the verdict is decided, so the case drives
# the real res() from lib/row_cells.inc.sh against a real OUT directory and reads the ledger it wrote.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

. tools/qa/lib/device_mark.inc.sh
. tools/qa/lib/row_cells.inc.sh

n=0; bad=0
check() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; else echo "  ok   $1"; fi; }

tmp=$(mktemp -d)
OUT=$tmp
export OUT

# ---- 1. no marker, so a row is taken normally ---------------------------------------------------------------
: > "$tmp/results.md"
res R1 "a row with an unmarked device" 1 "gwboot.xml"
# The row is TAKEN - it reaches the normal writer and gets a verdict of its own. On a host with no device that verdict is
# NO-SIGNAL for the device's absence, which is the writer working, so the property here is "not NOT-RUN".
check 'with no marker the row is taken, not NOT-RUN'  "grep -q '| R1 |' '$tmp/results.md' && ! grep -q '| R1 |.*| NOT-RUN |' '$tmp/results.md'"
check 'and no NOT-RUN row is written'                 "! grep -q 'NOT-RUN' '$tmp/results.md'"

# ---- 2. the first null root marks the leg -------------------------------------------------------------------
device_wedged_write 'the dump wrote nothing to /sdcard/u.xml and still exited 0: ERROR: null root node returned by UiTestAutomationBridge'
check 'the marker is written'                         "[ -s '$tmp/device-wedged.txt' ]"
check 'and device_wedged answers true'                'device_wedged'
check 'and it carries the dump helper own sentence'   'case "$DEVICE_WEDGED_REASON" in *"null root node returned by UiTestAutomationBridge"*) true;; *) false;; esac'

# ---- 3. every row after it is NOT-RUN, with the reason ------------------------------------------------------
: > "$tmp/results.md"
res R2 "a row after the wedge" 1 "gwboot.xml"
res R3 "another row after the wedge" 1 "gwboot.xml"
check 'the first row after the wedge is NOT-RUN'      "grep -q '| R2 |.*| NOT-RUN |' '$tmp/results.md'"
check 'the second row after the wedge is NOT-RUN too' "grep -q '| R3 |.*| NOT-RUN |' '$tmp/results.md'"
check 'and neither is NO-SIGNAL'                      "! grep -q 'NO-SIGNAL' '$tmp/results.md'"
check 'and each cell carries the device reason'       "grep -q 'null root node returned by UiTestAutomationBridge' '$tmp/results.md'"
check 'and the cell says the row was not taken'       "grep -q 'this row was not taken' '$tmp/results.md'"

# ---- 4. the marker is once, and the first reason is the one kept ---------------------------------------------
device_wedged_write 'a later, different reason'
check 'a second write does not overwrite the first'   "grep -q 'null root node' '$tmp/device-wedged.txt' && ! grep -q 'a later, different reason' '$tmp/device-wedged.txt'"

# ---- 5. a different leg does not inherit the wedge -----------------------------------------------------------
rm -f "$tmp/device-wedged.txt"
check 'with the marker gone the gate is open again'   '! device_wedged'
: > "$tmp/results.md"
res R4 "a row on a healthy leg" 1 "gwboot.xml"
check 'and rows are taken again'                      "grep -q '| R4 |' '$tmp/results.md' && ! grep -q '| R4 |.*| NOT-RUN |' '$tmp/results.md'"

rm -rf "$tmp"
echo "device wedged selftest: $((n-bad)) passed, $bad failed"
[ "$bad" = 0 ]

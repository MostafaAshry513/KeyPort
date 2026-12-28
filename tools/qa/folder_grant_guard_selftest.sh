#!/usr/bin/env bash
# The tree rows in folder_open_rows.sh must abstain when the folder grant did not land.
#
# Run fo-main (build c2d8e8b2) reported F03-TREE-KB-SHOW / -FOCUS / -HIDE, F03-RESTART-WELCOME-DOOR and -NEVER as FAIL
# with the tree's rows ''. The dumps it cites still hold the system picker: tk-show-after.xml / tk-focus-neg.xml carry
# "USE THIS FOLDER" and Android's "To protect your privacy, choose another folder" - the picker refused the grant and the
# app never got a folder, so there was no tree to read. The rows were judging a screen the harness never reached.
#
# This test reads the guard block out of folder_open_rows.sh and drives it: GRANT_OK=0 must emit NO-SIGNAL for every
# tree-dependent row and stop; GRANT_OK=1 must emit none of them.
# Usage: bash tools/qa/folder_grant_guard_selftest.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${1:-$HERE/folder_open_rows.sh}
SABOTAGE=${SABOTAGE:-no}   # "no" and not 0: this is a switch, not a count, and a defaulted counter here reads as a reading
# THE SOURCE IS READ, SO SAY SO BEFORE READING IT. A tolerant read of a missing file gives an empty block and
# the test then says the block "is not in" the script, which is a statement about the file it never opened.
[ -s "$SRC" ] || { echo "FAIL: $SRC is not readable, so no block was driven"; exit 2; }

guard=$(sed -n '/^if \[ "\$GRANT_OK" != 1 \]; then$/,/^fi$/p' "$SRC") || { echo "FAIL: could not read $SRC"; exit 2; }
[ -n "$guard" ] || { echo "FAIL: the GRANT_OK guard is not in $SRC"; exit 2; }

run_guard() { # GRANT_OK
  bash -c '
    GRANT_OK=$1; PICK_WHY="the picker still holds the screen after USE THIS FOLDER"; WELCOME_UP=1; FOLDER=kp_saf_split
    OUT=$(mktemp -d); LCPID=""
    resn() { echo "$1"; }
    # THE STOP IS STUBBED HERE AND DRIVEN FOR REAL ELSEWHERE. The guard names the eight rows and stops, so this test
    # wants the names; the library that writes them, counts the ledger and answers 2 is driven by grant_stop_selftest.sh,
    # which needs no device. Without this stub the call was "command not found" and the case read as the guard emitting
    # nothing - a red about the fixture wearing the shape of a red about the leg.
    grant_stop() { shift 2 2>/dev/null || shift $#; printf "%s\n" "$@"; }
    kill() { :; }
    cat() { :; }
    '"$guard"'
  ' _ "$1"
}

got0=$(run_guard 0 | sort | tr '\n' ' ')
want0="F03-RESTART-WELCOME-DOOR F03-RESTART-WELCOME-NEVER F03-TREE-KB-ENTER F03-TREE-KB-EXPAND F03-TREE-KB-FOCUS F03-TREE-KB-HIDE F03-TREE-KB-MOVE F03-TREE-KB-SHOW "
got1=$(run_guard 1 | sort | tr '\n' ' ')

P=0; F=0
ok() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else F=$((F+1)); echo "FAIL $1: want <$2> got <$3>"; fi; }
if [ "$SABOTAGE" = 1 ]; then ok "sabotage: the no-grant case is expected to emit nothing (flipped on purpose, so this run reds)" "" "$got0"; else
  ok "no grant: all eight tree-dependent rows abstain" "$want0" "$got0"
  ok "grant landed: the guard emits nothing" "" "$got1"
fi
echo "folder grant guard: $P passed, $F failed"
[ "$F" = 0 ]

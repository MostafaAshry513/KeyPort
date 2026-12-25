#!/bin/sh
# THE DEVICE LEAVING IS NOT THE APP DYING, AND THE TWO MUST NOT BE WRITTEN THE SAME WAY.
#
# DEVICE GONE IS NO-SIGNAL. The emulator died, adb lost the transport, the box went away: the row measured nothing and
# says so in the Result column, with a count of how many rows it covered, because a run that silently drops six rows
# reads as a green run of fewer rows.
#
# APP DEAD IS A FAIL. The app crashed. That is a product defect and it is exactly what these rows exist to catch.
#
# So this asks adb for the TRANSPORT and never alive() for the process. A guard that wrote NO-SIGNAL when the app was
# gone would swallow every crash the suite is looking for, silently, in every script that sourced it - which is worse
# than having no guard at all. Where adb cannot answer, the rows say the device was gone rather than picking the
# comfortable answer: an unknown device is not an alive app.
#
# USAGE, at the top of a row loop rather than per row:
#   device_guard_rows "the feature these rows measure" ROW-ID ROW-ID ... || :   # 0 = it wrote them, 1 = device is here
#
# It writes one NO-SIGNAL row per id and returns 0 when the device is gone, so a script can `continue`/`exit` after it;
# it returns 1 and writes nothing when the device is there, and the rows then run and a dead app still FAILs.

device_gone() {
    # THE TRANSPORT, NOT THE PROCESS. `adb get-state` fails when the device is not there; `alive` is a pidof of the
    # app and is asked by the emitters, not here.
    ! adb get-state >/dev/null 2>&1
}

device_guard_rows() {
    local feature="$1"; shift
    device_gone || return 1
    local n=$# id
    for id in "$@"; do
        resn "$id" "$feature" "the device was gone before this row ran: adb could not reach it, so the row measured nothing ($n row(s) skipped by the device guard)"
    done
    return 0
}
#
# HOW THIS LINE GETS INSERTED WRONG, BECAUSE IT DID. Thirteen scripts were given
#   . . "$(dirname "$0")/lib/device_guard.inc.sh"
# by a mechanical insert that prefixed a dot to a line already beginning with one. That line passes bash -n, and it sources
# nothing: the dot is read as the filename, the source fails, device_guard_rows stays undefined, the call returns 127 and
# `&& exit 0` does not fire on 127 - so the script runs its rows with a guard that parsed, ran and did nothing. If you add
# this source line to a script, read the line you just wrote: exactly one leading dot, and a path that exists.

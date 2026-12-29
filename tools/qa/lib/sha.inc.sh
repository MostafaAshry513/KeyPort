# sha.inc.sh - the twelve characters that identify a screen, and the only copy of how they are taken.
#
# WHY THIS IS AN INCLUDE. `sha()` was defined in 28 drivers and all 29 definitions were the same line:
#
#     sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
#
# A frame's identity is a fact about the device, so a copy that drifts - a different cut length, a pipe that
# swallows a failure, an adb that carries arguments in one driver and not another - would make two rows disagree
# about whether the screen changed without either of them being wrong. This is the cheapest name in the census to
# make one thing: no variant of it exists, so there is no decision to make and nothing to preserve.
#
# WHAT IT NEEDS: a working adb. The body is the one every driver had, bare `adb` and not ${ADB:-adb}, so that
# this commit changes where the function lives and nothing about what it does. A driver that carries ADB as a
# command plus its arguments (lib/adb_argv.inc.sh) still gets the bare call it had before; making that
# ${ADB:-adb} is a separate change with its own evidence, not a side effect of an extraction.

sha() { adb exec-out screencap -p | sha1sum | cut -c1-12; }

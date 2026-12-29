# type_text.inc.sh - type a string into the app, and the one place that knows how.
#
# ON THE FILE NAME. The file is called type_text because thirteen drivers define a function called type_text()
# that wraps this one; the function it exports is txt(). Naming it txt.inc.sh would read better and would put a
# second name on a patch that is already counted, so the name stays and this line explains it instead.
#
# WHY THIS IS AN INCLUDE. txt() was defined in 85 drivers in eight shapes, and the differences were not decisions:
# whether the call goes through adb, $ADB or ${ADB:-adb}; whether the apostrophe is stripped; and how long it waits
# after the text lands - 0.8 in most, 0.7 in nine, nothing at all in two. The wait is the one that matters: a driver
# that waits four seconds because its screen is slow must not silently become a driver that waits one, because that
# failure looks exactly like a product defect on a slow device.
#
# SO THE NUMBER STAYS AT THE CALL SITE. A driver sets TXT_WAIT to the number it used to have and the lib reads it:
#
#     TXT_WAIT=0.7          # this screen takes a moment longer to accept the text
#     . "$(dirname "$0")/lib/type_text.inc.sh"
#
# Nothing else moves. A driver that never sets TXT_WAIT gets 0.8, which is what most of them had, so a driver whose
# number was the default does not carry a line at all and the ones that differ are the ones you can grep for.
#
# WHAT THIS DOES NOT COVER, on purpose: four drivers type with a behaviour this lib does not have and they keep their
# own definitions - caret_rows.sh captures the command's stderr and exit status, gitcmd_rows.sh calls wake||nowake
# first, and qa_matrix.sh and qa_release.sh type without stripping the apostrophe. Each is a decision visible in its
# own file; folding them in would hide it here.
#
# NEEDS: $OUT is not read here. ADB is taken from ${ADB:-adb}, so a driver that carries ADB as a command plus its
# arguments (lib/adb_argv.inc.sh) keeps working and a driver that carries nothing still calls plain adb.

txt() { # the text, with the apostrophe stripped and the spaces escaped for the device shell
  local t="${1// /%s}"; t="${t//\'/}"
  local a="${ADB:-adb}"
  $a shell "input text '$t'"
  sleep "${TXT_WAIT-0.8}"
}

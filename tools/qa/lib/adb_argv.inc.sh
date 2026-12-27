# adb_argv.inc.sh - ADB is a command AND its arguments, so it is split into words before it is called, never quoted whole.
#
# WHY THIS FILE EXISTS. lib/device_select.inc.sh sets ADB="adb -s <serial>" and exports it, so that every leg names the
# device it measured. A quoted "$ADB" then asks the shell for a program whose name is "adb -s emulator-5554": on
# 2026-12-26 folder_open_rows.sh on cbdf32f0 wrote `PRECONDITION: adb could not be run for the boot read (exit 127)` and
# exited before its first row, and the thirteen rows behind it came out as "not run: the script exited before this row
# ran". ENV-KVM PASSed, ENV-ADB read MANUAL, and the leg measured nothing while looking like a device that never booted.
# The unquoted $ADB that every other call site in the tree uses splits on the space and works, which is why one quoted
# site in a lib could stop a whole leg while nine hundred others were fine.
#
# WHAT IT DOES. adb_argv NAME fills the caller's array NAME with the words of ${ADB:-adb}, so "${NAME[@]}" is the call and
# every word stays a word. A one-word ADB fills one element, so a leg that never set a serial behaves exactly as before.
#
# SABOTAGE=1 PUTS THE OLD SHAPE BACK - one element holding the whole string, which is the defect itself - so the case in
# adb_argv_selftest.sh that reads a two-word ADB can be made to fail, and a green there is not a case that cannot fail.
adb_argv() { # <array name> -> fills that array with the words of ${ADB:-adb}
  local -n _adb_argv_out=$1
  if [ "${SABOTAGE:-0}" = 1 ]; then
    _adb_argv_out=("${ADB:-adb}")
  else
    read -r -a _adb_argv_out <<< "${ADB:-adb}"
  fi
}

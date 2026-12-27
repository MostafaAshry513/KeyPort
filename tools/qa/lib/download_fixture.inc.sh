# download_fixture.inc.sh - a fixture pushed into /sdcard/Download is removed when the script exits, however it exits.
#
# WHY THIS FILE EXISTS. /sdcard/Download is where the platform folder picker opens, so anything sitting there is a
# candidate for USE THIS FOLDER. Seventeen scripts push fixtures into it and most never removed them: the picker returned
# result=path:primary:Download/kp_saf_split on three consecutive attempts while the app opened a project that was not the
# one the row had made, and a leftover fences2.md made the device box read a dialog as a pass. A push overwrites its own
# name, so the count does not grow - the PRESENCE is the harm, and it is there between every run.
#
# WHY A TRAP AND NOT AN rm AT THE END. An rm on the last line is skipped in exactly the case that leaves the fixture
# behind: the script exits early - a failed precondition, a killed signal - before it reaches the line. land_keyboard_flow
# already wrote a header-only ledger that way. The trap runs on every exit path, and it CHAINS: a script that installed
# its own EXIT handler keeps it, because bash has one trap per signal and the second assignment replaces the first.
#
# WHAT IT REMOVES IS WHAT THIS RUN PUSHED, recorded one path per line, so a script cannot delete a fixture another script
# or a person put there.
DF_LIST="${TMPDIR:-/tmp}/kp-download-fixtures.$$"

fixture_push() { # <src> <name> -> push to /sdcard/Download/<name> and remember it for cleanup
  local src=$1 name=$2 dest
  dest="/sdcard/Download/$name"
  ${ADB:-adb} push "$src" "$dest" >/dev/null 2>&1 || return 1
  printf '%s\n' "$dest" >> "$DF_LIST"
  fixture_install_cleanup
}

fixture_install_cleanup() {
  [ -n "${DF_INSTALLED:-}" ] && return 0
  DF_INSTALLED=1
  local prev
  prev=$(trap -p EXIT 2>/dev/null | sed -n "s/^trap -- '\(.*\)' EXIT$/\1/p")
  if [ -n "$prev" ]; then trap "fixture_cleanup; $prev" EXIT; else trap fixture_cleanup EXIT; fi
}

fixture_cleanup() {
  [ -f "$DF_LIST" ] || return 0
  local p
  while IFS= read -r p; do
    [ -n "$p" ] && ${ADB:-adb} shell rm -rf "$p" >/dev/null 2>&1
  done < "$DF_LIST"
  rm -f "$DF_LIST"
}

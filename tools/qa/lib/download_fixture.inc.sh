# download_fixture.inc.sh - a fixture pushed onto the device is removed when the script exits, however it exits.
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

# THE ROOT IS A PARAMETER, AND ITS DEFAULT IS THE OLD LITERAL. Android 11+ refuses /sdcard/Download, /sdcard/Documents
# and the root of internal storage as a tree: the picker draws "Can't use this folder" where the contents would be, so a
# leg that opens its fixture THROUGH THE PICKER cannot reach anything sitting in Download - on 2026-12-28 the nine
# F16-PREVIEW rows abstained for exactly that reason, with opened=0 and an empty status line, and the renderer was never
# asked. A leg like that passes the root it grants (DCIM, or wherever the image grants) as the third argument or in
# DF_ROOT. Every existing caller passes neither and keeps pushing to /sdcard/Download, byte for byte: a library that moved
# its default would move what sixteen legs measure, including the ones with no picker in them.
DF_ROOT=${DF_ROOT:-/sdcard/Download}

fixture_push() { # <src> <name> [root] -> push to <root>/<name> and remember it for cleanup
  local src=$1 name=$2 root=${3:-$DF_ROOT} dest
  dest="$root/$name"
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

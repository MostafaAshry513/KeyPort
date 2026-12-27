# apk_identity.inc.sh - a row measures the binary it was handed, not whatever happens to be installed.
#
# WHY THIS EXISTS: on 2026-12-22 this harness sent keycode 131 while its label said F5, and keycode 39 while its label
# said j. A row that can be wrong about its own input can be wrong about its own binary: a stale install names a head the
# device is not running, and the cell reads as a verdict on code that was never there. One hash on each side is cheap
# enough for every row that installs an APK.
#
# WHAT IT PROVES: the bytes on the device are the bytes this row was handed. It does not prove they came from the build
# run the cell names - that claim belongs to whoever downloaded the artifact, and the provenance line still carries it.
#
# USAGE, after the install and before anything is measured:
#   . "$(dirname "$0")/lib/apk_identity.inc.sh"
#   apk_identity_or_nosignal "$APK" TERM-F5-LOCAL "$OUT" || exit 2
apk_identity_or_nosignal() { # $1 apk path, $2 row name, $3 out dir
  local apk=${1:?apk} row=${2:?row} out=${3:?out} pkg=${PKG:-app.keyport.ide} want have path size
  if [ ! -f "$apk" ]; then
    echo "| $row | the row measures the binary it was handed | NO-SIGNAL: there is no APK at $apk, so nothing was installed or measured | identity.txt |" >> "$out/results.md"
    return 1
  fi
  want=$(sha256sum "$apk" | awk '{print $1}'); size=$(stat -c %s "$apk")
  path=$(adb shell pm path "$pkg" 2>/dev/null | sed -n 's/^package://p' | head -1 | tr -d '\r')
  have=""
  [ -n "$path" ] && have=$(adb exec-out cat "$path" 2>/dev/null | sha256sum | awk '{print $1}')
  printf 'apk: %s\napk sha256: %s\napk bytes: %s\ninstalled path: %s\ninstalled sha256: %s\nmatch: %s\n' \
    "$apk" "$want" "$size" "${path:-none}" "${have:-unreadable}" "$([ "$want" = "${have:-}" ] && echo yes || echo no)" >> "$out/identity.txt"
  [ "$want" = "${have:-}" ] && return 0
  echo "| $row | the row measures the binary it was handed | NO-SIGNAL: apk sha256 $want ($size bytes) is not the installed ${path:-none} sha256 ${have:-unreadable}, so nothing was measured | identity.txt |" >> "$out/results.md"
  return 1
}

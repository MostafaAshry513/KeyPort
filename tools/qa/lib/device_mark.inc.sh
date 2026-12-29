# device_mark.inc.sh - "this device could not be read" is one fact for the whole leg, not one fact per script.
#
# WHY THIS EXISTS. On the MB2 leg (2026-12-29) uiautomator answered "ERROR: null root node returned by UiTestAutomationBridge"
# and exited 0 for the whole leg. lib/dump.inc.sh named it every time - 32 rows carry its sentence, and the sentence is the
# best in this suite - and nothing above a single script read it: 20 scripts installed the APK on entry, ran a leg of rows,
# and every one of them abstained for the same cause. Twenty installs over 33 minutes for a device that installs fine and
# cannot dump, and no line anywhere said so once.
#
# WHAT THIS IS. One file, written when the dump helper exhausts its attempts, read by the install stop before it installs.
# Present, from this leg, and the device still unreadable when re-checked -> the stop names the device condition and exits 2,
# exactly as a failed install does, and the leg ends with one sentence instead of N installs. The sentence it prints is the
# helper's own, quoted, not a new one.
#
# THE LEG IS THE RESET, NOT A CLOCK. A marker left by the previous leg would stop a leg whose device is fine, and that
# failure would look exactly like the one it reports. So the marker carries the leg it belongs to - GITHUB_RUN_ID and
# GITHUB_JOB where CI sets them, "local" otherwise - and a marker from another leg is deleted the moment it is read. That
# is the leg's own start doing the reset, with no age to tune. An age bound remains as a second gate for local runs, where
# every leg is called "local": it is longer than any leg this suite runs (default 7200s), and when it expires a marker the
# stop it would have written is not silent - the reason it did not stop is the age, printed by whoever asks.
#
# WHAT IT CANNOT SEE. A device that cannot dump and a device that is gone look the same from here, so the stop quotes what
# the dump reported rather than naming a cause of its own. And the marker is written on an EXHAUSTED dump, not on the first
# bad one: one bad dump on a 12 MB screen is a fact about that screen, five in a row is a fact about the device.

_device_leg() { printf '%s:%s' "${GITHUB_RUN_ID:-local}" "${GITHUB_JOB:-local}"; }

device_mark_path() { printf '%s' "${DEVICE_MARK:-${OUT:-}/device-cannot-dump.txt}"; }

# device_mark_write NAME   (reads DUMP_REASON, DUMP_ATTEMPTS, DUMP_SETTLE, ADB, OUT)
#   Records the window as well as the reason: the next person to see a stop can tell from attempts= and settle= whether the
#   helper's window was too short for this device or the device never answered at all.
device_mark_write() {
  local f
  [ -n "${OUT:-}" ] || return 0
  f=$(device_mark_path)
  mkdir -p "$(dirname "$f")" 2>/dev/null || true
  { printf 'leg=%s\ndevice=%s\ndump=%s\nattempts=%s\nsettle=%s\ntimeout=%s\nat=%s\nreason=%s\n' \
      "$(_device_leg)" "${ADB:-adb}" "$1" "${DUMP_ATTEMPTS:-?}" "${DUMP_SETTLE:-?}" "${DUMP_TIMEOUT:-?}" "$(date +%s)" \
      "$(printf '%s' "${DUMP_REASON:-}" | tr '\n' ' ')" > "$f"; } 2>/dev/null || true
}

device_mark_clear() { rm -f "$(device_mark_path)" 2>/dev/null || true; }

# device_mark_read -> 0 when an earlier script in THIS leg found the device unreadable, and the marker is still inside its
# age bound. Sets DEVICE_MARK_REASON, _NAME, _ATTEMPTS, _SETTLE, _AGE. A marker from another leg, or one too old, is
# deleted and answers 1 - the leg's start is the reset.
device_mark_read() {
  local f leg at age max
  DEVICE_MARK_REASON=; DEVICE_MARK_NAME=; DEVICE_MARK_ATTEMPTS=; DEVICE_MARK_SETTLE=; DEVICE_MARK_AGE=; DEVICE_MARK_TIMEOUT=
  [ -n "${OUT:-}" ] || return 1
  f=$(device_mark_path)
  [ -s "$f" ] || return 1
  leg=$(sed -n 's/^leg=//p' "$f" 2>/dev/null | head -1)
  if [ "${leg:-}" != "$(_device_leg)" ]; then device_mark_clear; return 1; fi
  at=$(sed -n 's/^at=//p' "$f" 2>/dev/null | head -1)
  case "${at:-}" in ''|*[!0-9]*) device_mark_clear; return 1 ;; esac
  max=${DEVICE_MARK_MAX_AGE:-7200}
  age=$(( $(date +%s) - at ))
  if [ "$age" -gt "$max" ] || [ "$age" -lt -60 ]; then device_mark_clear; return 1; fi
  DEVICE_MARK_NAME=$(sed -n 's/^dump=//p' "$f" 2>/dev/null | head -1)
  DEVICE_MARK_ATTEMPTS=$(sed -n 's/^attempts=//p' "$f" 2>/dev/null | head -1)
  DEVICE_MARK_SETTLE=$(sed -n 's/^settle=//p' "$f" 2>/dev/null | head -1)
  DEVICE_MARK_TIMEOUT=$(sed -n 's/^timeout=//p' "$f" 2>/dev/null | head -1)
  DEVICE_MARK_REASON=$(sed -n 's/^reason=//p' "$f" 2>/dev/null | head -1)
  DEVICE_MARK_AGE=$age
  [ -n "$DEVICE_MARK_REASON" ] || return 1
  return 0
}

# ---- WEDGED: THE FIRST NULL ROOT IS THE WHOLE LEG'S FACT, AND IT COSTS ONE ROW -------------------------------
# The exhausted-dump marker above stops the NEXT script's install. That is still one install per script before the stop
# reads it, and every row in between abstains for the same cause. On the MB2 leg that was 32 rows and 20 installs.
# A null root node from UiTestAutomationBridge is not a row that saw nothing - it is a device that cannot be read at all,
# and the first one proves it. So the first null root writes this marker, every row writer checks it before writing, and
# the rows after it are recorded NOT-RUN with the device's own sentence. NOT-RUN, not NO-SIGNAL: NO-SIGNAL says the row
# tried and saw nothing, and these rows never tried.
device_wedged_path() { printf '%s' "${DEVICE_WEDGED:-${OUT:-}/device-wedged.txt}"; }

# device_wedged_write REASON   -> marks the device wedged for the rest of this leg, once
device_wedged_write() {
  local f
  [ -n "${OUT:-}" ] || return 0
  f=$(device_wedged_path)
  [ -s "$f" ] && return 0            # the first one is the fact; later ones add nothing
  mkdir -p "$(dirname "$f")" 2>/dev/null || true
  { printf 'leg=%s\ndevice=%s\nat=%s\nreason=%s\n' \
      "$(_device_leg)" "${ADB:-adb}" "$(date +%s)" "$(printf '%s' "$1" | tr '\n' ' ')" > "$f"; } 2>/dev/null || true
}

# device_wedged -> 0 when this leg's device has been marked unreadable, and sets DEVICE_WEDGED_REASON
DEVICE_WEDGED_REASON=""
device_wedged() {
  local f
  DEVICE_WEDGED_REASON=""
  [ -n "${OUT:-}" ] || return 1
  f=$(device_wedged_path)
  [ -s "$f" ] || return 1
  DEVICE_WEDGED_REASON=$(sed -n 's/^reason=//p' "$f" 2>/dev/null | head -1)
  [ -n "$DEVICE_WEDGED_REASON" ] || DEVICE_WEDGED_REASON="the device could not be read (marked wedged by an earlier dump)"
  return 0
}

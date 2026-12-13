# panel.inc.sh - Ctrl+J IS A TOGGLE, SO A CHORD IS NOT A STATE CHANGE.
#
# MainActivity.togglePanel (MainActivity.kt:2678) flips termOpen and nothing else, and keycode 38 is J, so every `ctrl 38`
# depends on the panel being in the opposite state to the last press. A script that presses it three times - open, close
# for the switch, open again - is a chain of assumptions: one dropped chord inverts the rest, the dump then has no
# TerminalPane node, and the row stops with a sentence about the panel instead of about the toggle. Runs 49086687881,
# 49087537160, 49088257596, 49088923827 and 49089878220 all stopped inside that chain at one point or another.
#
# These two are idempotent: each reads the screen first and presses Ctrl+J only when the state is wrong, so a dropped chord
# is recovered at the next check. Both record what they FOUND rather than what they assumed, in $OUT/panel.txt.
#
# Needs: OUT, dump (lib/dump.inc.sh), pane_state (lib/term_verified.inc.sh), adb.
panel_up() { # name : 0 when the dump carries a TerminalPane node
  # TWO READERS, ONE ANSWER. A script that already sources lib/dump.inc.sh gets the freshness-checked dump; one that does
  # not falls back to a plain uiautomator dump, which is enough for a state probe that is retried anyway. Both answer the
  # same question - is a terminal on this screen - by looking for the pane node rather than by asking what the last chord
  # was supposed to do.
  if declare -F dump >/dev/null 2>&1; then
    dump "$1" >/dev/null 2>&1
  else
    adb shell rm -f /sdcard/panel.xml >/dev/null 2>&1
    adb shell uiautomator dump /sdcard/panel.xml >/dev/null 2>&1
    adb exec-out cat /sdcard/panel.xml > "$OUT/$1.xml" 2>/dev/null
  fi
  grep -q 'TerminalPane' "$OUT/$1.xml" 2>/dev/null
}
ensure_panel() { # name [tries] : 0 when the terminal panel is on screen
  local name=$1 tries=${2:-4} i=0
  while [ "$i" -lt "$tries" ]; do
    i=$((i+1))
    if panel_up "$name"; then printf 'panel: up on check %s (no chord pressed)\n' "$i" >> "$OUT/panel.txt"; return 0; fi
    printf 'panel: not on screen on check %s, pressing Ctrl+J\n' "$i" >> "$OUT/panel.txt"
    adb shell input keycombination 113 38
    sleep 2
  done
  printf 'panel: still not on screen after %s checks\n' "$tries" >> "$OUT/panel.txt"
  return 1
}
ensure_hidden() { # name [tries] : 0 when no TerminalPane node is on screen
  local name=$1 tries=${2:-4} i=0
  while [ "$i" -lt "$tries" ]; do
    i=$((i+1))
    if ! panel_up "$name"; then printf 'panel: hidden on check %s (no chord pressed)\n' "$i" >> "$OUT/panel.txt"; return 0; fi
    printf 'panel: on screen on check %s, pressing Ctrl+J to hide it\n' "$i" >> "$OUT/panel.txt"
    adb shell input keycombination 113 38
    sleep 2
  done
  printf 'panel: still on screen after %s checks\n' "$tries" >> "$OUT/panel.txt"
  return 1
}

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
#
# CHORDS ARE NAMED, NEVER TYPED. A keycode written as a number is a key nobody can read, and keycode_check counts it
# against a baseline keyed path:line:code - so a line that moves by seven makes the same chord read as a new finding and
# its old entry read as deleted, which is a manual edit somebody has to make twice. The map is namespaced because this
# file is sourced by every panel row in the suite: a bare K here would clobber the caller's own map, and r11a_hunk_rows.sh
# has one. This is the file the next person copies from, so the rule lives here and not only in that script.
declare -A PANEL_K=([ctrl]=113 [j]=38)
panel_state3() { # name : 0 the panel is up, 1 it is not, 2 the screen could not be read
  # THREE ANSWERS, BECAUSE TWO MERGE A HOLE INTO A FACT. A dump that failed or was killed leaves no file, and a grep over a
  # missing file answers "no pane" - identical to a genuinely hidden panel. In the ensure_hidden direction that would return
  # success without having read a screen, and the caller would then drive the picker over a panel that may still be up. This
  # is the same three-answer shape tv_term_idle uses for the shell's input line.
  if declare -F dump >/dev/null 2>&1; then
    dump "$1" >/dev/null 2>&1
  else
    adb shell rm -f /sdcard/panel.xml >/dev/null 2>&1
    adb shell uiautomator dump /sdcard/panel.xml >/dev/null 2>&1
    adb exec-out cat /sdcard/panel.xml > "$OUT/$1.xml" 2>/dev/null
  fi
  [ -s "$OUT/$1.xml" ] || return 2
  grep -q '<hierarchy' "$OUT/$1.xml" 2>/dev/null || return 2
  grep -q 'TerminalPane' "$OUT/$1.xml" 2>/dev/null && return 0
  # THE HEADER IS THE SECOND READING, AND ON A SPLIT SCREEN IT IS THE ONLY ONE. 48445505345's 27t.xml carries no TerminalPane
  # node while a terminal is plainly on screen, and a state reader that can only see the node calls that "not up" - in
  # ensure_panel it presses Ctrl+J, which CLOSES the terminal that was already there, and the loop then oscillates. The pane
  # header ("Terminal 1/1  shell (ash)") is drawn exactly when a terminal is on screen and is absent when the panel is hidden
  # (run 49090027599: pane-open.xml 1/1, pane-new.xml 2/2, pane-hidden.xml none), so it answers the same question.
  grep -q 'Terminal [0-9][0-9]*/[0-9][0-9]*' "$OUT/$1.xml" 2>/dev/null && return 0
  return 1
}
PANEL_LAST=""; PANEL_WHY=""
panel_up() { panel_state3 "$1" && return 0; return 1; }
ensure_panel() { # name [tries] : 0 when the terminal panel is on screen
  local name=$1 tries=${2:-4} i=0 rc
  while [ "$i" -lt "$tries" ]; do
    i=$((i+1))
    panel_state3 "$name"; rc=$?
    case "$rc" in
      0) PANEL_LAST=up; printf 'panel: up on check %s (no chord pressed)\n' "$i" >> "$OUT/panel.txt"; return 0 ;;
      2) PANEL_LAST=unreadable; printf 'panel: screen unreadable on check %s\n' "$i" >> "$OUT/panel.txt" ;;
      *) PANEL_LAST=not-up; printf 'panel: not on screen on check %s, pressing Ctrl+J\n' "$i" >> "$OUT/panel.txt"
         adb shell input keycombination ${PANEL_K[ctrl]} ${PANEL_K[j]}; sleep 2 ;;
    esac
    sleep 1
  done
  printf 'panel: not up after %s checks\n' "$tries" >> "$OUT/panel.txt"
  PANEL_WHY="not up after $tries checks (last read: ${PANEL_LAST:-unknown})"
  return 1
}
ensure_hidden() { # name [tries] : 0 when the panel is provably not on screen
  local name=$1 tries=${2:-4} i=0 rc
  while [ "$i" -lt "$tries" ]; do
    i=$((i+1))
    panel_state3 "$name"; rc=$?
    case "$rc" in
      1) PANEL_LAST=hidden; printf 'panel: hidden on check %s (no chord pressed)\n' "$i" >> "$OUT/panel.txt"; return 0 ;;
      2) PANEL_LAST=unreadable; printf 'panel: screen unreadable on check %s, so the panel state is unknown\n' "$i" >> "$OUT/panel.txt" ;;
      *) PANEL_LAST=up; printf 'panel: on screen on check %s, pressing Ctrl+J to hide it\n' "$i" >> "$OUT/panel.txt"
         adb shell input keycombination ${PANEL_K[ctrl]} ${PANEL_K[j]}; sleep 2 ;;
    esac
    sleep 1
  done
  printf 'panel: could not be hidden after %s checks\n' "$tries" >> "$OUT/panel.txt"
  PANEL_WHY="not proven hidden after $tries checks (last read: ${PANEL_LAST:-unknown})"
  return 1
}

# THE GIT PANEL'S ROWS ARRIVE AFTER IT OPENS, AND A CHORD SENT BEFORE THEY DO INVOKES NOTHING. GitPanel composes
# "Refresh" unconditionally (MainActivity.kt:2009) and composes "Commit staged..." and the file rows only once its
# status read returns (:2013-2038); panelKey clamps the selection to the rows it has (:277-283), and Refresh's second
# action is null, so j/j/Ctrl+Enter against a one-row panel calls nothing at all. Measured three times today, in three
# scripts, as a pane that never opens. So every route that presses Ctrl+Enter on a panel row waits for the row it means
# to press it on, and records how long the panel took to show it.
# The predicate is the CALLER's: only the script knows what its own file's row looks like in a dump.
wait_panel_row() { # dumpname predicate-fn : 0 when the predicate passes on a fresh dump, 1 after 20s; sets ROWWAIT
  ROWWAIT=0
  while [ "$ROWWAIT" -lt 20 ]; do
    sleep 2; ROWWAIT=$((ROWWAIT + 2)); dump "$1"
    "$2" "$1" && return 0
  done
  return 1
}

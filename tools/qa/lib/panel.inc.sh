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
# Needs: OUT, pane_state (lib/term_verified.inc.sh), adb. It loads the reader itself, below.
#
# CHORDS ARE NAMED, NEVER TYPED. A keycode written as a number is a key nobody can read, and keycode_check counts it
# against a baseline keyed path:line:code - so a line that moves by seven makes the same chord read as a new finding and
# its old entry read as deleted, which is a manual edit somebody has to make twice. The map is namespaced because this
# file is sourced by every panel row in the suite: a bare K here would clobber the caller's own map, and r11a_hunk_rows.sh
# has one. This is the file the next person copies from, so the rule lives here and not only in that script.
# home and enter are here because the git panel's own Refresh row is reached by HOME (MainActivity.panelKey maps
# KEYCODE_MOVE_HOME to "sel = 0") and run by ENTER, which is how panel_refresh below asks the app to re-read its list
# without counting rows or assuming which row the selection was on.
declare -A PANEL_K=([ctrl]=113 [j]=38 [k]=39 [home]=122 [enter]=66)

# NAVIGATE BY THE APP'S OWN ANSWER, NOT BY COUNTING ROWS. panelKey logs one line per key it takes, naming the row the key
# acted on and what it did (MainActivity.kt:304-308: "sel=<from>-><to> of <n> '<label>' -> <did>"). Counting presses
# assumes a list shape no row owns: run 50773545175 pressed k,k,k,j and the ten-row git panel logged "sel=1->1 of 10
# 'Refresh' -> act", so Enter landed on Refresh while the eighteen-row palette took the same keys to 'Commit staged...' on
# the same build. It lives here because three row scripts need it and one copy is the point; it reads the caller's
# $OUT/logcat-full.txt and presses j/k with the same keycodes the panel itself uses.
panel_key_tail() { # logcat start line -> the panel-key lines after it
  tail -n +"${1:-1}" "${OUT:-}/logcat-full.txt" 2>/dev/null | grep -F 'panel key'
}
panel_key_label() { # logcat start line -> the label the last panel key acted on (empty when there is no line)
  panel_key_tail "$1" | tail -1 | sed -n "s/.* of [0-9]* '\(.*\)' -> .*/\1/p"
}
PANEL_GOTO_WHY=""
panel_goto() { # label-substring [max-steps] : 0 when the app says a key acted on that row; 1 with PANEL_GOTO_WHY set
  local target=$1 max=${2:-15} i line label mark A=${ADB:-adb}
  PANEL_GOTO_WHY=""
  for i in 1 2 3 4 5; do $A shell input keyevent ${PANEL_K[k]} >/dev/null 2>&1; sleep 0.6; done
  for i in $(seq 1 "$max"); do
    mark=$(wc -l < "${OUT:-}/logcat-full.txt" 2>/dev/null || echo 0)
    $A shell input keyevent ${PANEL_K[j]} >/dev/null 2>&1; sleep 0.6
    line=$(panel_key_tail $((mark + 1)) | tail -1)
    if [ -z "$line" ]; then
      PANEL_GOTO_WHY="the panel logged no key line for a j press (logcat-full.txt after line $mark), so this row cannot say where the selection is"
      return 1
    fi
    label=$(printf '%s' "$line" | sed -n "s/.* of [0-9]* '\(.*\)' -> .*/\1/p")
    # THE LABEL IS CHECKED BEFORE "NO-MOVE", BECAUSE A ROW ALREADY ON THE TARGET CANNOT MOVE. Run 50792902840's panel held
    # ONE row - "sel=0->0 of 1 '  M  two.txt' -> no-move" - and the row the row wanted was the row it was already on: the
    # no-move branch fired first and the arm reported "the list ended" about a line that named two.txt in the same breath.
    case "$label" in *"$target"*) return 0 ;; esac
    case "$line" in *"-> no-move"*)
      PANEL_GOTO_WHY="the list ended before a row matching '$target' appeared; the last line was: $line"
      return 1 ;;
    esac
  done
  PANEL_GOTO_WHY="the panel's own log named no row matching '$target' in $max presses; the last line was: $line"
  return 1
}
# THE READER IS LOADED, NOT ASSUMED. dump() at line 132 and dump_to() in panel_state3 are both the library's, and this file
# sourced neither - so a caller that did not source lib/dump.inc.sh first got "command not found" and panel_state3 answered
# 2 for every screen. A dependency stated in a header is a dependency nothing enforces; this loads it.
. "$(dirname "${BASH_SOURCE[0]}")/dump.inc.sh"

panel_state3() { # name : 0 the panel is up, 1 it is not, 2 the screen could not be read
  # THREE ANSWERS, BECAUSE TWO MERGE A HOLE INTO A FACT. A dump that failed or was killed leaves no file, and a grep over a
  # missing file answers "no pane" - identical to a genuinely hidden panel. In the ensure_hidden direction that would return
  # success without having read a screen, and the caller would then drive the picker over a panel that may still be up. This
  # is the same three-answer shape tv_term_idle uses for the shell's input line.
  # THE READER IS THE LIBRARY'S, AND ITS REFUSAL IS THIS FUNCTION'S THIRD ANSWER. The body that used to be here read the
  # device itself when dump() was not defined, then asked `[ -s "$OUT/$1.xml" ]` and a `<hierarchy` grep whether the read
  # had worked. Both are answers about a file, and the file outlives the call: a name reused inside one run finds the
  # previous screen still on disk, so `-s` passes exactly the case it was meant to catch. dump_to() deletes the device file
  # before the dump, checks the exit code, the file, its freshness against the device clock, and that what came back is a
  # hierarchy - so the only thing left here is the mapping from "it refused" to this function's 2.
  dump_to "$1" || { PANEL_WHY="the screen could not be read: $DUMP_REASON"; return 2; }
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

# THE GIT PANEL'S LIST IS REMEMBERED, AND ONLY ITS OWN REFRESH RE-READS IT. GitPanel keeps the status list in a `remember`
# and re-reads it when gitTick changes (MainActivity.kt GitPanel: the LaunchedEffect keyed on tick), and the Refresh row's
# action is `gitTick++`. So a file created after the list was read is not in it until something presses Refresh - which is
# what run 50801800230 showed when the later rows created doomed.txt and mode.sh and the panel still listed the file from
# the open before. Whether opening the panel again re-reads it is the question a row has to MEASURE, not assume, so this
# presses the row and says whether the app's own log shows Refresh taking the press. It does not decide anything: the
# caller reads its own dumps either side and reports which one carried the row.
PANEL_REFRESH_WHY=""
panel_refresh() { # [seconds to wait for the log line] : 0 when the panel's own log says the key acted on 'Refresh'
  local wait=${1:-6} mark line i A=${ADB:-adb}
  PANEL_REFRESH_WHY=""
  mark=$(wc -l < "${OUT:-}/logcat-full.txt" 2>/dev/null || echo 0)
  # HOME THEN ENTER, SO THE PRESS DOES NOT DEPEND ON WHERE THE SELECTION WAS. panelKey sets sel=0 on KEYCODE_MOVE_HOME and
  # ENTER runs the row it is on, and the same function logs the row's label - so the line this reads is the app saying
  # which row took the key, which is the only way to know the press was Refresh and not the row above or below it.
  $A shell input keyevent ${PANEL_K[home]} >/dev/null 2>&1; sleep 0.6
  $A shell input keyevent ${PANEL_K[enter]} >/dev/null 2>&1
  for i in $(seq 1 "$wait"); do
    sleep 1
    line=$(panel_key_tail $((mark + 1)) | tail -1)
    [ -n "$line" ] && break
  done
  case "$line" in
    *"'Refresh'"*"-> act"*) PANEL_REFRESH_WHY="the panel's own log says the key acted on 'Refresh': $line"; return 0 ;;
  esac
  PANEL_REFRESH_WHY="no 'Refresh' -> act line in the log after Home+Enter (last line: ${line:-none}), so this run cannot say the panel re-read its list"
  return 1
}

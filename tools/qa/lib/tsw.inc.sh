# tsw.inc.sh - wait for the shell a root switch started, not for whatever prompt is on screen.
#
# WHY IT IS A LIB AND NOT A FUNCTION IN THE SCRIPT. terminal_switch_control.sh's TSW-AFTER typed its command as soon as it
# saw a prompt, and after a root switch the first prompt on screen is the OLD shell's: the pane HOLDS keystrokes that arrive
# before the new prompt is recognised and delivers them when it is, so the command went to the shell about to be replaced
# and the row read an echo with no output. That is a row-timing defect that read as a product failure all day on 2026-12-25,
# and its anchor was proven by a harness outside the tree - which is the defect this file exists to end: the function moved
# here so tsw_selftest.sh can drive it, and the day the anchor breaks something in the tree reds.
#
# WHAT IT NEEDS FROM THE DRIVER: probe NAME (0 when the dump was read), pane_state NAME (sets PANE_TEXT to the terminal
# pane's own text), $OUT, and $OUT/logcat-full.txt. It sets READY_ANCHOR to the sentence that says which anchor fired, so a
# row's evidence cell can carry it and a reader can tell a slow device from a row that never waited.
#
# THE TWO ANCHORS, AND WHY A PROMPT IS NOT ONE OF THEM. The pane's own "project folder moved" line with a prompt after it is
# the direct statement that the root moved and the shell behind it is taking input. When the pane does not draw that line,
# the app's "Terminal restarted in" log line with a prompt on screen says the same thing from the other side. term.notice is
# deliberately not an anchor: it logs at switch time, before the shell is up.

wait_shell_ready() { # secs prefix -> 0 ready (READY_ANCHOR names the anchor), 1 neither arrived
  local secs=${1:-12} prefix=$2 i moved
  READY_ANCHOR=""
  sleep 1
  for i in $(seq 1 "$secs"); do
    if probe "$prefix-$i"; then
      pane_state "$prefix-$i"; printf '%s\n' "$PANE_TEXT" > "$OUT/$prefix.txt"
      # THE COUNT IS ONLY A COUNT IF THE READ WORKED. grep -c exits 1 when it matches nothing and 2 when it could not
      # read its input at all, and the `|| true` that silenced the first silenced the second as well: a pane that was
      # never written and a pane carrying no 'project folder moved' line both came back as 0, and the judgement below
      # could not tell them apart. So the status is read here, and a failed read skips this dump instead of counting it.
      moved=$(printf '%s\n' "$PANE_TEXT" | grep -c 'project folder moved'); moved_rc=$?
      if [ "$moved_rc" -gt 1 ]; then continue; fi
      # THE LAST LINE IS WHERE THE CURSOR IS. A prompt there says the shell behind the pane is taking input again, which is
      # the only thing that makes the next keystroke the new shell's.
      if printf '%s\n' "$PANE_TEXT" | grep -v '^[[:space:]]*$' | tail -n 1 | grep -qE '[$#][[:space:]]*$'; then
        if [ "${moved:-0}" -ge 1 ]; then
          READY_ANCHOR="the pane's own 'project folder moved' line with a prompt after it ($prefix-$i.xml)"; return 0
        fi
        if grep -q 'Terminal restarted in' "$OUT/logcat-full.txt" 2>/dev/null; then
          READY_ANCHOR="the app's 'Terminal restarted in' log line with a prompt on screen ($prefix-$i.xml)"; return 0
        fi
      fi
    fi
    sleep 1
  done
  return 1; }

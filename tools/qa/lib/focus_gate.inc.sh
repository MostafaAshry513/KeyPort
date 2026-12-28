#!/usr/bin/env bash
# DID EACH KEY THIS ROW SENT REACH THE EDITOR? One reader, one answer, three causes.
#
# WHY THIS EXISTS. A chord row sends a key and then judges what the editor did with it, and when the editor does nothing the
# row cannot tell three different situations apart: the key went to the palette, the key went to the go-to bar, or the key
# reached the dispatcher while the editor was not the focused view. All three look identical from the outside - no edit, no
# caret movement - and on 2026-12-25 the third one cost a false product defect: an Arabic caret row reported that the caret
# was broken on the build, when the dispatcher had received the key with the editor unfocused. The app already writes the
# answer for every key it dispatches (MainActivity.kt:2859, in dispatchKeyEvent, whether or not the key is consumed):
#
#     dpad-key code=21 action=0 focus=EDITOR edFocus=true primary=true
#
# so the check is a read of that line, not a second measurement.
#
# WHAT A PASS MEANS, AND WHAT IT DOES NOT. A pass says the key arrived at the app's dispatcher, with the editor focused, on
# the primary editor. It does NOT say the editor acted on it: on the arabic run every press passed this gate - action=0 and
# action=1, focus=EDITOR, edFocus=true - and no edit persisted. So a row that passes this gate and then fails its own
# assertion is reporting a product fact; the harness is not the suspect any more. A green gate is a precondition, never a
# verdict, and nothing here may be quoted as one.
#
# THE CAUSE IS THE LINE, NOT A WORD. FOCUS_GATE_CAUSE quotes the dpad-key line that was actually there, so the row's
# NO-SIGNAL names which of the three it was instead of saying "the key did not arrive". FOCUS_GATE_LINES keeps every line
# read, one per code, in the order the codes were given, so an evidence cell can print the readings rather than the hope.

FOCUS_GATE_CAUSE=''
FOCUS_GATE_LINES=''

focus_gate() { # $1 = the log window as text, $2.. = the key codes this row sent (numeric)
  local log=$1; shift
  FOCUS_GATE_CAUSE=''
  FOCUS_GATE_LINES=''
  local code line focus edf
  for code in "$@"; do
    # AN EXACT CODE, NOT A PREFIX: code=21 must not match code=210, so the number is followed by a space.
    line=$(printf '%s\n' "$log" | grep -E "dpad-key code=${code} action=0 " | tail -1)
    if [ -z "$line" ]; then
      FOCUS_GATE_CAUSE="the app logged no 'dpad-key code=${code} action=0' line, so this key never reached the app's dispatcher"
      return 1
    fi
    FOCUS_GATE_LINES="${FOCUS_GATE_LINES}${line}
"
    focus=$(printf '%s' "$line" | sed -n 's/.* focus=\([A-Za-z_]*\).*/\1/p')
    edf=$(printf '%s' "$line" | sed -n 's/.* edFocus=\([a-z]*\).*/\1/p')
    case "$focus" in
      EDITOR) : ;;
      PANEL)
        FOCUS_GATE_CAUSE="key code ${code} went to the palette, not the editor: '${line}'"
        return 1;;
      GOTO*|GOTOBAR*)
        FOCUS_GATE_CAUSE="key code ${code} went to the go-to bar, not the editor: '${line}'"
        return 1;;
      '')
        FOCUS_GATE_CAUSE="key code ${code} was dispatched but its line carries no focus= field, so this reader cannot say where it went: '${line}'"
        return 1;;
      *)
        FOCUS_GATE_CAUSE="key code ${code} was dispatched to focus=${focus}, not the editor: '${line}'"
        return 1;;
    esac
    case "$edf" in
      true) : ;;
      false)
        FOCUS_GATE_CAUSE="key code ${code} reached the dispatcher with focus=EDITOR but edFocus=false, so the editor was not the focused view: '${line}'"
        return 1;;
      *)
        FOCUS_GATE_CAUSE="key code ${code} was dispatched with no readable edFocus= field, so this reader cannot say whether the editor was focused: '${line}'"
        return 1;;
    esac
  done
  return 0
}

focus_gate_selftest() {
  local bad=0 n=0 L
  _c() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  L='12-25 18:31:02.100 31284 31284 I KeyPort : dpad-key code=21 action=0 focus=EDITOR edFocus=true primary=true
12-25 18:31:02.180 31284 31284 I KeyPort : dpad-key code=21 action=1 focus=EDITOR edFocus=true primary=true
12-25 18:31:02.400 31284 31284 I KeyPort : dpad-key code=22 action=0 focus=EDITOR edFocus=true primary=true
12-25 18:31:02.480 31284 31284 I KeyPort : dpad-key code=22 action=1 focus=EDITOR edFocus=true primary=true'
  # the arabic run's own shape: four presses that all reached a focused editor, and the row still failed its assertion
  _c 'the arabic run passes the gate'            'focus_gate "$L" 21 21 22 22'
  _c 'and it keeps one line per code sent'       '[ "$(printf "%s" "$FOCUS_GATE_LINES" | grep -c dpad-key)" = 4 ]'
  _c 'the palette is named as the cause'         '! focus_gate "12-25 18:31:02.100 1 1 I KeyPort : dpad-key code=21 action=0 focus=PANEL edFocus=true primary=true" 21 && case "$FOCUS_GATE_CAUSE" in *palette*) : ;; *) false ;; esac'
  _c 'the go-to bar is named as the cause'       '! focus_gate "12-25 18:31:02.100 1 1 I KeyPort : dpad-key code=21 action=0 focus=GOTO edFocus=true primary=true" 21 && case "$FOCUS_GATE_CAUSE" in *"go-to bar"*) : ;; *) false ;; esac'
  _c 'an unfocused editor is named as the cause' '! focus_gate "12-25 18:31:02.100 1 1 I KeyPort : dpad-key code=21 action=0 focus=EDITOR edFocus=false primary=true" 21 && case "$FOCUS_GATE_CAUSE" in *"edFocus=false"*) : ;; *) false ;; esac'
  _c 'a missing line is named as never dispatched' '! focus_gate "$L" 21 19 && case "$FOCUS_GATE_CAUSE" in *"never reached"*) : ;; *) false ;; esac'
  _c 'a keyup alone is not a press'              '! focus_gate "12-25 18:31:02.180 1 1 I KeyPort : dpad-key code=21 action=1 focus=EDITOR edFocus=true primary=true" 21'
  _c 'code 21 does not match code 210'           '! focus_gate "12-25 18:31:02.100 1 1 I KeyPort : dpad-key code=210 action=0 focus=EDITOR edFocus=true primary=true" 21'
  _c 'a line with no focus field is unreadable'  '! focus_gate "12-25 18:31:02.100 1 1 I KeyPort : dpad-key code=21 action=0 primary=true" 21'
  _c 'no log at all fails, it does not pass'     '! focus_gate "" 21'
  _c 'a cause always names the line it read'     '! focus_gate "12-25 18:31:02.100 1 1 I KeyPort : dpad-key code=21 action=0 focus=PANEL edFocus=true primary=true" 21 && case "$FOCUS_GATE_CAUSE" in *dpad-key*) : ;; *) false ;; esac'
  echo "focus_gate selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}

if [ "${FOCUS_GATE_SELFTEST:-}" = 1 ]; then focus_gate_selftest; exit $?; fi

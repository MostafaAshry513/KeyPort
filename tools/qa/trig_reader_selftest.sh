#!/usr/bin/env bash
# trig_reader_selftest.sh - the accept rows' trigger reader: it asks whether the editor's buffer ENDS with the trigger.
#
# WHY THE FIXTURE IS A DUMP AND NOT AN ASSERTION. trig() in merged_flip_rows.sh decides three rows' preconditions
# (ACCEPT-ESC-FLIP, ACCEPT-TAB-FLIP, ACCEPT-POPUP-ITEMS-FLIP), and it was anchored at the wrong end of the one attribute
# it reads: the editor puts the WHOLE buffer into its node's text (sora-editor CodeEditor.java:4716-4721,
# info.setText(getText().toStringBuilder())), while these rows type Ctrl+End, Enter, A. - so the trigger lands at the
# END of a buffer that has content above it, and a reader anchored at the start could only match an empty document.
# The three rows abstained on every run they ever made, and nothing red'd, because no fixture ever handed the reader a
# document with content above the trigger. The proof that the reader changed lived in a commit message, which a rebase
# or a squash deletes; it lives here instead, and it runs on every push.
#
# THE READER IS LIFTED OUT OF THE ROW SCRIPT, NOT COPIED. A fixture that re-implements the reader proves what this file
# believes, not what the row does: the reader can be re-anchored in merged_flip_rows.sh and a copy here would stay
# green. So the function is cut out of the script as it stands and run in this shell, with the row's own OUT and a stub
# for its dump guard - and the lift itself is a case, so a rename or a reshape reds instead of testing nothing.
#
# THE EMPTY-BUFFER CASE PASSES UNDER BOTH ANCHORS, which is how the defect survived: it is the case a reader checks
# first and the case a real document never is. The cases that matter are the two with content above the trigger.
#
# Exit 0 when every case passes, 1 when any fails.
set -u
# SABOTAGE=1 PUTS THE FAULT BACK: the lift moves the anchor from the end of the buffer to its start, which is the reader
# these rows ran with for months. The two content-above cases and the not-at-EOF case must then red, and the
# empty-buffer case must stay green - a switch that red'd every case would prove only that the pattern stopped matching,
# not that these cases tell the two readers apart.
SABOTAGE=${SABOTAGE:-0}
# THE SWITCH IS READ AND THE READ IS CHECKED BEFORE ANY CASE JUDGES BY IT. ${SABOTAGE:-0} would make "nobody set it"
# and "something set it to a value this file cannot read" the same silent 0, which is the defect this whole line of
# work exists to close one level down.
if ! case "$SABOTAGE" in 0|1) true ;; *) false ;; esac; then
  echo "FAIL read failed: SABOTAGE='$SABOTAGE' - only 0 or 1 are a reading, so this run cannot say which mode it is in"
  exit 1
fi
cd "$(dirname "$0")/../.." || exit 1
ROWS=tools/qa/merged_flip_rows.sh
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
OUT=$tmp
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

# ---- the reader, lifted out of the row script as it stands ----
lift() { # $1 = plain|sabotage; prints the function, exits non-zero when the shape it lifts is not there
  python3 - "$ROWS" "$1" <<'PYL'
import sys
src = open(sys.argv[1], encoding='utf-8').read().split('\n')
start = next((i for i, l in enumerate(src) if l.startswith('trig() {')), None)
if start is None:
    sys.exit(3)                      # the function is not named trig() any more
end = None
for i in range(start, len(src)):
    if src[i].strip() == 'PYT':       # the heredoc that holds the reader
        for j in range(i + 1, len(src)):
            if src[j].rstrip() == '}':
                end = j
                break
        break
if end is None:
    sys.exit(4)                      # the heredoc has no closing brace: the function is not the shape lifted here
body = '\n'.join(src[start:end + 1])
if sys.argv[2] == 'sabotage':
    needle = "sys.argv[2] + r'\\Z'"   # the suffix anchor, where the reader appends it to the row's own pattern
    if needle not in body:
        sys.exit(5)                  # the anchor moved or went away, so this switch can no longer put the fault back
    body = body.replace(needle, "r'\\A' + sys.argv[2]")
print(body)
PYL
}

src=$(lift "$([ "$SABOTAGE" = 1 ] && echo sabotage || echo plain)"); lift_rc=$?
if [ "$lift_rc" != 0 ] || [ -z "$src" ]; then
  echo "  FAIL trig() is not in the shape this fixture lifts out of $ROWS (lift exit $lift_rc)"
  echo "trig_reader selftest: $pass passed, $((fail + 1)) failed"
  exit 1
fi
eval "$src"
texts() { [ -s "$OUT/$1.xml" ]; }   # the row's own dump guard, stubbed: this fixture writes the dumps itself

# ---- the dumps, in the shape the app's own view hierarchy writes them ----
mkdump() { # $1 = name, $2 = the buffer, $3 = editor|textview|notext
  # PAYLOAD kind=synthetic assumption="the app's dump writes the editor's WHOLE buffer into the CodeEditor node's text attribute, and a TextView carries its own text the same way (sora-editor CodeEditor.java:4716-4721 info.setText(getText().toStringBuilder())); a node with neither class carries no text attribute at all"
  python3 - "$OUT/$1.xml" "$2" "$3" <<'PYD'
import html, sys
path, buf, shape = sys.argv[1], sys.argv[2], sys.argv[3]
if shape == 'editor':
    node = ('<node class="android.widget.EditText" resource-id="io.github.rosemoe.sora.widget.CodeEditor" '
            'text="%s"/>' % html.escape(buf, quote=True))
elif shape == 'textview':
    node = '<node class="android.widget.TextView" text="%s"/>' % html.escape(buf, quote=True)
else:
    node = '<node class="android.widget.EditText" resource-id="io.github.rosemoe.sora.widget.CodeEditor"/>'
open(path, 'w', encoding='utf-8').write(
    '<?xml version="1.0" encoding="UTF-8"?><hierarchy rotation="0">%s</hierarchy>' % node)
PYD
}

mkdump empty    'A.'                                  editor     # the case that passes under both anchors
mkdump above    'import os
print(1)
A.'                                                   editor     # the real document: content above, trigger at EOF
mkdump nl       'import os
print(1)
A.
'                                                     editor     # the same, with the Enter that precedes the trigger
mkdump notend   'A.
import os'                                            editor     # the trigger typed and then left behind
mkdump textview 'A.'                                  textview   # the trigger on a screen with no editor at all
mkdump notext   ''                                    notext     # an editor node that carries no text attribute

check 'a buffer that holds nothing but the trigger matches' \
      "trig empty 'A\.'"
check 'a trigger typed at the end of a buffer with content above it matches' \
      "trig above 'A\.'"
check 'the same trigger with a trailing newline still matches' \
      "trig nl 'A\.'"
check 'a trigger that is not at the end of the buffer does not match' \
      "! trig notend 'A\.'"
check 'a screen whose only node is a TextView holding the trigger does not match' \
      "! trig textview 'A\.'"
check 'an editor node with no text attribute does not match (that is an abstain, not an empty buffer)' \
      "! trig notext 'A\.'"
check 'a dump that was never written does not match' \
      "! trig missing 'A\.'"

echo "trig_reader selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]

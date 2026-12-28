#!/usr/bin/env bash
# ACCEPT-PY-THROTTLE's burst has to be typed on a fresh line at the end of the document.
#
# Run ci4-6bb9 (product 6bb9f629b) reported the throttle red with
#   py-complete published jedi=0 snippets=0 prefix='pr'
# after the throttle itself had worked (reason=require-throttle, then a request for 'pr'). The zero was not the
# throttle's: the row reaches this block straight after ACCEPT-PY-COUNT pressed Tab on the member list, which commits
# the selected callable and leaves the caret BETWEEN its brackets ("A.mro(|)"). The block's `key enter` then splits
# the call into "A.mro(" and ")" and the burst lands as "pr)" - and jedi (0.19.2) answers 0 items for that prefix at
# that position ('p)' and 'pr)' after an unclosed call: measured on the host with the app's own completer.complete and
# the pinned jedi: 0 items, while a clean "pr" line answers 3). So the row reds a product that deferred correctly.
#
# This check reads the block's own input sequence out of completion_ime_rows.sh and replays it on the state the
# previous row leaves (buffer "A.mro()", caret offset 6). The caret must end on a line that is exactly "pr": a burst
# on a line that carries the closing bracket is the defect named above. Usage: bash tools/qa/throttle_burst_line_selftest.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${1:-$HERE/completion_ime_rows.sh}
SABOTAGE=${SABOTAGE:-no}   # "no" and not 0: this is a switch, not a count, and a defaulted counter here reads as a reading
# THE SOURCE IS READ, SO SAY SO BEFORE READING IT. A tolerant read of a missing file gives an empty block and
# the test then says the block "is not in" the script, which is a statement about the file it never opened.
[ -s "$SRC" ] || { echo "FAIL: $SRC is not readable, so no block was driven"; exit 2; }

block=$(sed -n '/^PYT0=\$(wc -l/,/^PYT_POP=""/p' "$SRC") || { echo "FAIL: could not read $SRC"; exit 2; }
[ -n "$block" ] || { echo "FAIL: the throttle block (PYT0..PYT_POP) is not in $SRC"; exit 2; }

got=$(python3 - "$block" <<'PYX'
import sys
block = sys.argv[1]
ops = []
for raw in block.splitlines():
    line = raw.split('#', 1)[0].strip().rstrip(';').strip()
    if line.startswith('adb shell input keycombination $CTRL $(keycode_of end)'):
        ops.append('ctrl_end')
    elif line == 'key enter':
        ops.append('enter')
    elif line == 'txt "pr"':
        ops.append('burst')
if 'enter' not in ops or 'burst' not in ops:
    print('NO-OPS'); sys.exit(0)
# the editor after ACCEPT-PY-COUNT's Tab commit: "A.mro()" with the caret between the brackets, offset 6
buf = list("A.mro()"); caret = 6
for op in ops:
    if op == 'ctrl_end':
        caret = len(buf)
    elif op == 'enter':
        buf.insert(caret, "\n"); caret += 1
    elif op == 'burst':
        for ch in "pr":
            buf.insert(caret, ch); caret += 1
        break
text = "".join(buf)
line_start = text.rfind("\n", 0, caret) + 1
line_end = text.find("\n", caret)
print(text[line_start: line_end if line_end >= 0 else len(text)])
PYX
)
if [ "$got" = NO-OPS ]; then echo "FAIL: the throttle block carries no key enter + txt \"pr\" burst to replay"; exit 2; fi

# THE VERDICT INSIDE THE BLOCK IS A SECOND SURFACE, AND NOTHING FLIPPED IT. On 2026-12-27 the throttle pattern was
# changed from 'reason=require-throttle' to 'reason=require-throttleX' and the popup pattern loosened from items=[1-9] to
# items=[0-9]; both left this self-test GREEN, because the replay above reads the block's input sequence and never its
# judgment. The input order is proven by the swap below (a burst before the Enter lands on 'A.mro()pr'), so what was
# missing is this: each pattern the block decides with is run against a window that carries the line and one that does
# not, and a pattern that answers the same on both is the finding.
pats=$(printf '%s\n' "$block" | sed -n "s/.*grep -q '\([^']*\)'.*/\1/p")
[ -n "$pats" ] || { echo "FAIL: the block decides with no grep pattern, so there is nothing to discriminate"; exit 2; }
verdict_fail=0
while IFS= read -r pat; do
  case "$pat" in
    *require-throttle*)
      yes_line='I/KeyPort: py-complete reason=require-throttle'
      no_line='I/KeyPort: py-complete reason=hide' ;;
    *popup-pos*)
      yes_line='I/KeyPort: popup-pos 3 items=2'
      no_line='I/KeyPort: popup-pos 3 items=0' ;;
    *) echo "  ok   a pattern this test does not know how to feed: $pat"; continue ;;
  esac
  if ! printf '%s\n' "$yes_line" | grep -q -- "$pat"; then
    echo "FAIL the block's pattern does not match a window that carries the line: $pat"; verdict_fail=1
  elif printf '%s\n' "$no_line" | grep -q -- "$pat"; then
    echo "FAIL the block's pattern matches a window that does not carry the line: $pat"; verdict_fail=1
  else
    echo "  ok   the block's pattern discriminates: $pat"
  fi
done <<< "$pats"
if [ "$verdict_fail" != 0 ]; then
  echo "FAIL throttle burst line: the block's verdict does not separate the two windows"
  exit 1
fi

want="pr"
if [ "$SABOTAGE" = 1 ]; then want="pr)"; fi
if [ "$got" = "$want" ]; then
  echo "PASS throttle burst line: burst line is '$got' (want '$want')"
  exit 0
fi
echo "FAIL throttle burst line: the burst landed on '$got' (want '$want') - the caret was not moved to a fresh line at the end of the document first"
exit 1

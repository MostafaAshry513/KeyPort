#!/usr/bin/env bash
# Decide RT-MC from five frames of one session. The row on the device and the self-test call THIS file, so
# the self-test exercises the code the row runs instead of a copy of it that can drift.
# Usage: rt_mc_decide.sh PRE.png SEL3.png SEL4.png ESC.png ONE.png
#
# What it decides, all from pixels (the editor's selection has no node and no log line):
#   sel3 vs one  : two carets on two adjacent lines cover about twice the rows of one caret's 3-glyph
#                  selection. The two AREAS can be equal (2x3 glyphs == 1x6), so rows are the separator,
#                  and the single-caret frame is the control captured in the same run, so no font size or
#                  line height is assumed.
#   sel4 vs sel3 : one more glyph on BOTH carets grows the area by at least a tenth.
#   esc  vs sel3 : Esc leaves one caret and no selection, so the selection colour all but disappears.
# Prints: ok=<1|0> <numbers> ; exit 2 only if a frame was unreadable.
HERE=$(cd "$(dirname "$0")" && pwd)
S="$HERE/sel_band.py"
[ $# -eq 5 ] || { echo "usage: rt_mc_decide.sh PRE SEL3 SEL4 ESC ONE"; exit 2; }

field() { sed -n "s/.*$2=\([0-9]*\).*/\1/p" <<< "$1" | head -1; }
# SEL_RGB set by the caller when the colour was already discovered in this session (the LTR row reuses the
# colour the RTL frames found: same theme, same selection).
if [ -n "$SEL_RGB" ]; then RGB="$SEL_RGB"; else
D=$(python3 "$S" diff "$1" "$2") || exit 2
RGB=$(sed -n 's/.*rgb=\(#[0-9A-F]\{6\}\).*/\1/p' <<< "$D"); fi
[ -n "$RGB" ] || { echo "ok=0 unreadable: no rgb from diff"; exit 0; }
P3=$(python3 "$S" probe "$2" --rgb "$RGB") || exit 2
P4=$(python3 "$S" probe "$3" --rgb "$RGB") || exit 2
PE=$(python3 "$S" probe "$4" --rgb "$RGB") || exit 2
P1=$(python3 "$S" probe "$5" --rgb "$RGB") || exit 2

C3=$(field "$P3" count); R3=$(field "$P3" rows); B3=$(field "$P3" bands)
C4=$(field "$P4" count); B4=$(field "$P4" bands)
CE=$(field "$PE" count); BE=$(field "$PE" bands)
C1=$(field "$P1" count); R1=$(field "$P1" rows)

WHY=""
[ "${C3:-0}" -gt 0 ] || WHY="$WHY no-selection-drawn"
[ "${R1:-0}" -gt 0 ] || WHY="$WHY control-empty"
if [ "${C3:-0}" -gt 0 ] && [ "${R1:-0}" -gt 0 ]; then
  awk -v r3="$R3" -v r1="$R1" 'BEGIN{exit !(r3 >= 1.6*r1)}' || WHY="$WHY one-line-only"
  awk -v c4="$C4" -v c3="$C3" 'BEGIN{exit !(c4 >= 1.10*c3)}' || WHY="$WHY no-growth"
fi
if [ "${C3:-0}" -gt 0 ]; then
  awk -v ce="${CE:-0}" -v c3="$C3" 'BEGIN{exit !(ce <= 0.10*c3)}' || WHY="$WHY esc-keeps-selection"
fi
OK=1; [ -z "$WHY" ] || OK=0
echo "ok=$OK rgb=$RGB sel3=count$C3/rows$R3/bands$B3 one=count$C1/rows$R1 sel4=count$C4/bands$B4 esc=count$CE/bands$BE${WHY:+ reason:$WHY}"

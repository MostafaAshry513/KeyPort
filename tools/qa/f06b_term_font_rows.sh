#!/usr/bin/env bash
# KeyPort terminal font rows (F06b): the terminal's font size, its monospace grid and its clipping, read as numbers.
# Usage: f06b_term_font_rows.sh app-debug.apk outdir
#
# WHY THESE EXIST. F06b's only row was GT8, "a frame judgement and not a measurement: judge GT8-font.png - the terminal's
# font and size are readable, monospace, the editor's scale, no clipped glyphs". Three of those four clauses are
# measurable and one of them is already measured elsewhere in this tree (qa_features.sh:173 reads name="font" out of
# shared_prefs/keyport.xml), so the step was unearnable because nobody wrote the rows, not because the claim is beyond an
# instrument. "Readable" is the one clause that stays out: a row cannot assert that a person can read it, and a row that
# pretends to is worse than the judgement it replaced.
#
# DISCOVERY RUN, in the same words as F02's rows: the samplers below are exercised against synthetic frames before this
# lands, the driver is not. Read the artifacts before counting any of these three.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
$ADB wait-for-device
. "$(dirname "$0")/lib/rows.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/anr.inc.sh"
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"
# alive(): the two libs below call it - row_cells' resn and rows' guards - and a lib is judged through every driver that
# sources it, so a driver that leaves it undefined reds helper_defs even though it touches nothing under lib/. Copied from
# subfolder_restart_dirty.sh:49: the pid of the app under test, or nothing when the device has gone.
alive() { $ADB shell pidof "$PKG" >/dev/null; }
stamp_provenance || true
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
# THE THREE HELPERS ready.inc.sh CONTRACTS FOR COME FROM THE INCLUDE, NOT FROM THREE LINES HERE. Its cold start calls
# txt, ctrl, status, texts and tapt, and a driver that defines two of the five exits 97 at the readiness gate - the row
# then dies before it measures anything and the run reads short instead of wrong, which is the failure shape this file's
# own grid work exists to avoid. lib/screen.inc.sh is the one copy of all five; sourcing it here is what makes this
# driver's closure whole, and the local ctrl/txt that used to sit below were the two fifths of a copy that made the
# missing three invisible.
. "$(dirname "$0")/lib/screen.inc.sh"
shot() { $ADB exec-out screencap -p > "$OUT/$1.png"; }
# THE SCREEN COMES FROM THE SHARED HELPER, NOT FROM A LINE COPIED HERE. The copy this replaces discarded uiautomator's exit
# status and its output, did not delete the device file first, and left whatever was on the device in "$OUT/$1.xml" - so a
# failed dump wrote the PREVIOUS screen into this row's artifact and GRID measured a frame of the past as if it were the one
# the row asked for. That is the shape GATE.md section 13 exists for, and it is worse here than a silent empty: a stale
# terminal frame has a terminal box in it, so the row can PASS on a screen taken before the command it is testing.
. "$(dirname "$0")/lib/dump.inc.sh"

# THE TWO PLACES THE SIZE LIVES, read rather than looked at: the editor's prefs and the settings file.
PREF_FONT() { $ADB shell "run-as $PKG cat shared_prefs/keyport.xml" 2>/dev/null | tr -d '\r' | grep -o 'name="font" value="[0-9.]*"' | grep -o '[0-9.]*$' | tail -1; }
SET_FONT()  { $ADB shell "run-as $PKG cat files/settings.json" 2>/dev/null | tr -d '\r' | grep -o '"fontSize": *[0-9.]*' | grep -o '[0-9.]*$' | tail -1; }

# THE GLYPH GRID AND THE RIGHT EDGE, measured on the terminal pane's own pixels: prints
# "<monospace-share> <n-gaps> <right-margin-px>" or NOEDITOR/EMPTY/NOPNG.
GRID() { python3 - "$OUT/$1.png" "$OUT/$1.xml" <<'PYX'
import sys, re, collections
try:
    from PIL import Image
    im = Image.open(sys.argv[1]).convert('RGB'); W, H = im.size
except Exception:
    print('NOPNG'); sys.exit()
try:
    x = open(sys.argv[2], errors='ignore').read()
except Exception:
    print('NOEDITOR'); sys.exit()
box = None
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    c = re.search(r'class="([^"]*)"', n)
    if not c or 'Terminal' not in c.group(1):
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        continue
    a = list(map(int, b.groups()))
    if box is None or (a[2] - a[0]) * (a[3] - a[1]) > (box[2] - box[0]) * (box[3] - box[1]):
        box = a
if box is None:
    print('NOEDITOR'); sys.exit()
x1, y1, x2, y2 = box
bg = collections.Counter()
for py in range(y1 + 2, min(H, y2), 4):
    for px in range(x1 + 1, min(W, x1 + 10)):
        bg[im.getpixel((px, py))] += 1
if not bg:
    print('EMPTY'); sys.exit()
bgc = bg.most_common(1)[0][0]
def is_text(p):
    return max(abs(p[0] - bgc[0]), abs(p[1] - bgc[1]), abs(p[2] - bgc[2])) > 40
# the topmost scanline inside the pane that carries text is the line this row reads
top = None
for py in range(y1 + 2, min(H, y2, y1 + 400)):
    n = sum(1 for px in range(x1 + 4, min(W, x2) - 2, 2) if is_text(im.getpixel((px, py))))
    if n >= 5:
        top = py
        break
if top is None:
    print('EMPTY'); sys.exit()
# scan to the pane's own right edge, not two pixels short of it: a margin measured from x2-2 reads 0 for a
# glyph sitting a legitimate 2px inside the edge, and then 2px, 1px and 0px all read the same. A ruler that
# cannot see the edge cannot measure a distance to it.
c0 = x1 + 2
c1 = min(W - 1, x2)
cols = []
for px in range(c0, c1 + 1):
    n = sum(1 for py in range(top, min(H, top + 12)) if is_text(im.getpixel((px, py))))
    cols.append(1 if n else 0)
if sum(cols) < 10:
    print('EMPTY'); sys.exit()
# glyph clusters, and the gaps between them: a monospace grid gives gaps of one width, a proportional font does not
runs, cur = [], 0
for c in cols:
    if c:
        cur += 1
    elif cur:
        runs.append(cur); cur = 0
if cur:
    runs.append(cur)
if len(runs) < 3:
    print('EMPTY'); sys.exit()
gaps, last = [], None
pos = 0
for c in cols:
    if c:
        if last is not None and pos - last > 1:
            gaps.append(pos - last)
        last = pos
    pos += 1
if not gaps:
    print('EMPTY'); sys.exit()
med = sorted(gaps)[len(gaps) // 2]
close = sum(1 for g in gaps if abs(g - med) <= max(1, med * 0.2))
right_margin = c1 - (c0 + max(i for i, c in enumerate(cols) if c))
print('%.2f %d %d' % (close / float(len(gaps)), len(gaps), right_margin))
PYX
}

fresh
ctrl n; sleep 1; ctrl j; sleep 3; txt "echo monospace-grid"; sleep 2; shot f06b-term
# THE DUMP'S OUTCOME, KEPT FOR THE ROWS. A dump that failed leaves an empty artifact, GRID reads that as NOEDITOR, and the
# row used to print "no terminal text was readable" - which is a claim about the screen when the truth is that the screen
# was never read. dump_why names the first failure this call saw, and dump_reason the last, so the row can say which.
DWHY=""
if ! dump f06b-term >/dev/null; then
  DWHY=$(dump_why f06b-term); [ -n "$DWHY" ] || DWHY=$(dump_reason)
  [ -n "$DWHY" ] || DWHY="the dump failed and gave no reason"
fi

# WHY A GRID COULD NOT BE MEASURED, IN ONE PLACE. Both rows below used to say the same thing about four different states,
# and NOEDITOR covered both "the screen was read and has no editor node" and "the screen was never read at all".
grid_unmeasured() { # -> the sentence naming why there is no grid, or nothing when there is one
  case "$1" in
    NOPNG)    printf 'the frame f06b-term.png could not be read, so nothing was measured on it' ;;
    NOEDITOR) if [ -n "${DWHY:-}" ]; then
                printf 'the screen could not be read, so the terminal box is unknown: %s' "$DWHY"
              else
                printf 'the screen was read and carries no editor node, so no terminal box could be found in it'
              fi ;;
    EMPTY)    printf 'the frame carries no terminal text to measure' ;;
  esac
}
# THE CALLER, WHICH IS WHAT A FIXTURE CAN ACTUALLY TEST. grid_unmeasured() above is data with a shape - three printf arms
# and no comparison - so a fixture that asserts only on its strings passes whatever happens to the arms, and the operator
# that breaks a helper has nothing to break there. What DOES decide something is this: which arm was chosen, whether a
# reason came back at all, and where the sentence sits in the abstention a reader sees. Both rows below call it, and the
# self-test drives it.
grid_why_row() { # <state> <what this row cannot say> -> the abstention sentence, or 1 when the state names no reason
  local why
  why=$(grid_unmeasured "$1")
  # A STATE WITH NO SENTENCE IS NOT AN ABSTENTION, IT IS A HOLE IN THE ROW. An arm that fell through would otherwise emit
  # "(grid 'X'), so nothing was measured" with nothing in front of it, which reads as a measurement that failed rather
  # than as a reason that is missing.
  [ "$why" != "" ] || return 1
  printf "%s (grid '%s'), so %s" "$why" "$1" "$2"
}
P=$(PREF_FONT); S=$(SET_FONT); G=$(GRID f06b-term)

# F06B-TERM-FONT-SIZE: the size the terminal draws at is the size the editor's settings say, and it is a number.
if [ -z "$P" ] && [ -z "$S" ]; then
  resn F06B-TERM-FONT-SIZE "the terminal draws at the font size the settings file names, and that size is a readable number" "neither shared_prefs/keyport.xml nor files/settings.json carried a font size, so no size was read (prefs '${P:-none}', settings '${S:-none}')"
elif [ -z "$P" ] || [ -z "$S" ]; then
  res F06B-TERM-FONT-SIZE "the terminal draws at the font size the settings file names, and that size is a readable number" 0 "only one of the two places carried a size (prefs '${P:-none}', settings '${S:-none}'), so the app's own record of its font is inconsistent with itself"
elif [ "$P" != "$S" ]; then
  res F06B-TERM-FONT-SIZE "the terminal draws at the font size the settings file names, and that size is a readable number" 0 "shared_prefs says font=$P and settings.json says fontSize=$S: two records of one setting disagree, so the terminal's scale is not the editor's by the app's own account"
else
  res F06B-TERM-FONT-SIZE "the terminal draws at the font size the settings file names, and that size is a readable number" 1 "prefs font=$P and settings.json fontSize=$S agree, and both are numbers a row can read (f06b-term.png)"
fi

# F06B-TERM-MONOSPACE: the glyph grid is one width, measured across one terminal line.
case "$G" in
  EMPTY|NOEDITOR|NOPNG) resn F06B-TERM-MONOSPACE "the terminal's glyphs sit on one monospace grid" "$(grid_why_row "$G" "this row cannot say whether the font is monospace")" ;;
  *) SH=$(echo "$G" | awk '{print $1}'); NG=$(echo "$G" | awk '{print $2}')
     res F06B-TERM-MONOSPACE "the terminal's glyphs sit on one monospace grid" $(awk -v s="$SH" 'BEGIN{print (s>=0.8)?1:0}') "$NG glyph gaps measured across the terminal's first text line, $SH of them within 20% of the median gap (needs 0.80); a proportional font scatters them (f06b-term.png)" ;;
esac

# F06B-TERM-CLIP: the last glyph's column does not run into the pane's edge.
case "$G" in
  EMPTY|NOEDITOR|NOPNG) resn F06B-TERM-CLIP "no glyph is clipped by the terminal pane's right edge" "$(grid_why_row "$G" "nothing was measured about clipping")" ;;
  *) RM=$(echo "$G" | awk '{print $3}')
     res F06B-TERM-CLIP "no glyph is clipped by the terminal pane's right edge" $([ "$RM" -ge 2 ] && echo 1 || echo 0) "the rightmost text pixel sits $RM px inside the pane's right edge (needs at least 2); a clipped glyph reaches the edge itself (f06b-term.png)" ;;
esac

kill $LCPID 2>/dev/null
cat "$OUT/results.md"

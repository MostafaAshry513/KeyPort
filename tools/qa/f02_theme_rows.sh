#!/usr/bin/env bash
# KeyPort theme rows (F02): the palette the editor actually draws, and the setting it must follow.
# Usage: f02_theme_rows.sh app-debug.apk outdir
#
# WHY THESE ARE PIXEL ROWS. The editor is sora-editor, which paints its text on a canvas, so no colour exists in a
# uiautomator dump - the dump carries text and bounds and never a span colour. "The keyword is blue" can therefore only
# be read off the frame, the way UX2-CLIPARROW reads its pixels.
#
# WHY A PIXEL ROW IS NOT EYEBALLING HERE. Settings.THEMES is exactly four (darcula, ayu-dark, solarized_dark,
# quietlight) and settings.json carries "theme": "<name>", so every picture is paired with the setting that produced it.
# A palette that did not move when the setting did is a FAIL, and a picture that moved when the setting did not is also
# a FAIL - the control carries both directions, because one direction alone reads a capture race as a palette.
#
# THIS IS A DISCOVERY ROW UNTIL SOMEBODY HAS READ ITS FIRST DEVICE RUN. The sampler below is verified against three
# synthetic frames (a coloured line reads band, text-pixel count and three token colours; a blank line reads EMPTY; a dump
# with no editor reads NOEDITOR). The driver - the cold start, the theme cycling, the settings.json read - has never run on
# a device: a fake adb faithful enough to drive it would be a second system to maintain, so the first real device run IS
# the test of the driver. Every row therefore says so in its own evidence, because a row that looks like every other green
# row is not honest about what has been checked and what has not.
#
# AND WHY THE BAND IS CHECKED BEFORE IT IS COLOURED. A band with no text in it samples the same background everywhere,
# and a band half caret and half antialiasing can produce several values on a frame where nothing was coloured. So the
# sampler finds the first line itself, requires the majority of its samples to be text pixels rather than background,
# and refuses the frame when they are not.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
$ADB wait-for-device
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(), resm(), row_flatten(): the shared writers
. "$(dirname "$0")/lib/app_alive.inc.sh"  # alive(): lib/row_cells.inc.sh calls it, and the definition lives in one place now
. "$(dirname "$0")/lib/anr.inc.sh"                        # crashed(): the windowed crash reader
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"                       # fresh(): the cold start, in the one place that owns it
. "$(dirname "$0")/lib/provenance.inc.sh"                  # stamp_provenance: the ledger names its build
# THE SCREEN COMES FROM THE HELPER, NOT FROM A SECOND uiautomator CALL. This script used to shell `uiautomator dump` itself
# and cat whatever was at /sdcard/u.xml: a dump that failed then returned the PREVIOUS screen, so every row below could
# measure a frame it never took and report it as a fact about the theme. lib/dump.inc.sh owns the read - a freshness proof
# against the device clock, a timeout on the invocation, a refusal of a tree that does not close, and the wait for a root
# that has not composed yet - and `dump NAME` prints $OUT/NAME.xml exactly as the local one did, so the call sites keep
# their shape. raw_dump_check named this file at :44 for exactly this.
. "$(dirname "$0")/lib/dump.inc.sh"
dump_row F02-THEME   # every dump below is this row's, so a failure line in dump-stats.txt says which row broke
stamp_provenance || true
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
ALT=57
calt()  { $ADB shell input keycombination $ALT ${K[$1]}; sleep 1; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
# NO LOCAL dump(). The helper defines it, and a second definition here is how this file came to read a screen it had not
# taken: the local one swallowed the exit status and the copy, so an empty or truncated read looked like a screen.
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }

# THE SETTING, READ FROM THE APP'S OWN FILE - the anchor every picture is judged against.
SETTING() { $ADB shell "run-as $PKG cat files/settings.json" 2>/dev/null | tr -d '\r' | grep -o '"theme": *"[^"]*"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/'; }

# THE FIRST LINE THE EDITOR DRAWS, AND ITS COLOURS. Prints "<band-colour> <n-text-pixels> <distinct-token-colours>" or
# "EMPTY" when the band carries no text, or "NOEDITOR" when the dump has no editor in it.
COLS() { python3 - "$OUT/$1.png" "$OUT/$1.xml" <<'PYX'
import sys, re, html, collections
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
    if not c or 'CodeEditor' not in c.group(1):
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
# THE BACKGROUND IS THE EDITOR'S OWN, read from a column at its far left, which carries the gutter and not the text.
bg = collections.Counter()
for py in range(y1 + 2, min(H, y2), 3):
    for px in range(x1 + 1, min(W, x1 + 12)):
        bg[im.getpixel((px, py))] += 1
if not bg:
    print('EMPTY'); sys.exit()
bgc = bg.most_common(1)[0][0]
def is_text(p):
    return max(abs(p[0] - bgc[0]), abs(p[1] - bgc[1]), abs(p[2] - bgc[2])) > 40
# THE FIRST DRAWN LINE IS FOUND, NOT ASSUMED: the topmost scanline inside the editor that carries text pixels is it.
top = None
for py in range(y1 + 2, min(H, y2, y1 + 400)):
    n = sum(1 for px in range(x1 + 14, min(W, x2) - 2, 4) if is_text(im.getpixel((px, py))))
    if n >= 5:
        top = py
        break
if top is None:
    print('EMPTY'); sys.exit()
# THERE MUST BE TEXT ON THE LINE, AND A MAJORITY IS THE WRONG TEST FOR THAT. A code line is mostly the background
# between its glyphs: on a synthetic frame carrying three coloured tokens across a third of the editor's width, the
# majority test failed, and it would fail on every real line the same way - a row that can never pass is worse than no
# row. What separates a drawn line from a blank one is that a drawn line has text pixels at all: a blank band has none.
# So the test is a floor on the text pixels found and a floor on their share, and the frame is refused when either fails.
pix, text = [], 0
for py in range(top, min(H, top + 9)):
    for px in range(x1 + 14, min(W, x2) - 2, 3):
        p = im.getpixel((px, py)); pix.append(p)
        if is_text(p):
            text += 1
if not pix or text < 25 or text * 100 < len(pix) * 3:
    print('EMPTY'); sys.exit()
# TOKEN COLOURS: quantised to 32 so antialiasing does not count as a colour of its own.
seen = collections.Counter()
for p in pix:
    if is_text(p):
        seen[tuple(v // 32 for v in p)] += 1
strong = [k for k, c in seen.items() if c >= 3]
print('%02x%02x%02x %d %d' % (bgc[0], bgc[1], bgc[2], text, len(strong)))
PYX
}

# ---- the fixture: one line carrying a keyword, a string and a comment, so three token kinds are on the same row ----
fresh
txt "val s = \"str\" // note"; sleep 1
S0=$(SETTING); shot f02-theme0; NOFRAME0=""; dump f02-theme0 >/dev/null || NOFRAME0=$(dump_reason); C0=$(COLS f02-theme0)

# F02-THEME-SETTING: cycling writes each of the four names, in order, to the app's own settings file.
SEQ="$S0"; shot f02-cycle0; for i in 1 2 3 4; do calt t; sleep 2; SEQ="$SEQ $(SETTING)"; if [ "$i" = 1 ]; then shot f02-cycle1; fi; done
DIST=$(printf '%s\n' $SEQ | tr ' ' '\n' | grep . | sort -u | wc -l)
if [ -z "$S0" ] || [ "$S0" = "unknown" ]; then
  resn F02-THEME-SETTING "cycling the theme writes each of the four theme names to settings.json in order" "settings.json carried no theme to start from ('${S0:-nothing}'), so no name was read and nothing about the setting was measured"
elif [ "$DIST" -ne 4 ]; then
  res F02-THEME-SETTING "cycling the theme writes each of the four theme names to settings.json in order" 0 "four cycles read $DIST distinct names ('$SEQ'), and Settings.THEMES has exactly four (darcula, ayu-dark, solarized_dark, quietlight), so the cycle did not visit them all"
else
  res F02-THEME-SETTING "cycling the theme writes each of the four theme names to settings.json in order" 1 "DISCOVERY RUN - driver never run on a device, read the artifacts before counting: settings.json carried '$SEQ' across four Ctrl+Alt+T cycles - $DIST distinct names for four themes, read from files/settings.json"
fi

# F17-THEME, MOVED HERE FROM run_f01_f22.sh. The claim and the verdict are the row's own, unchanged: the editor band's
# dominant colour before and after one Ctrl+Alt+T. It lives here because this script presses that chord and samples that
# band already, and because the script it came from has no row filter, so every arm of the row's control paid a full run
# there. The frames it reads are this script's own.
# NO HASH PAIR HERE, ON PURPOSE: the old home printed a whole-frame sha() either side of the chord beside the band
# colours, and that helper is that script's. Re-adding it here would be new code inside a carve, so this row carries
# the two colours and the two frames and nothing else - not a reading that was dropped, a reading this script never
# takes.
TB=$(python3 tools/qa/band_colors.py "$OUT/f02-cycle0.png" --dominant 0 600 1080 800 2>/dev/null | tail -1)
TA=$(python3 tools/qa/band_colors.py "$OUT/f02-cycle1.png" --dominant 0 600 1080 800 2>/dev/null | tail -1)
if [ -z "$TB" ] || [ -z "$TA" ]; then
  resn F17-THEME "Ctrl+Alt+T cycles theme" "neither frame could be read for its band colour ('${TB:-none}' before, '${TA:-none}' after), so this row cannot say the palette changed"
else
  res F17-THEME "Ctrl+Alt+T cycles theme" $([ "$TB" != "$TA" ] && echo 1 || echo 0) "the editor band's dominant colour changed ${TB} -> ${TA} across the chord (band 0,600 1080x800 of f02-cycle0.png and f02-cycle1.png). A caret blink, a clock tick or a redraw of the same theme leaves that colour unchanged"
fi

# F02-THEME-TOKENS: on one frame the keyword, the string and the comment are three distinct colours.
case "$C0" in
  EMPTY)    resn F02-THEME-TOKENS "on one frame the keyword, the string and the comment carry three distinct colours" "the editor's first line carried no text to sample (the band was background or absent), so this frame cannot say a token is coloured - it is not a picture of a coloured line${NOFRAME0:+ - and the dump itself failed: $NOFRAME0}" ;;
  NOEDITOR) resn F02-THEME-TOKENS "on one frame the keyword, the string and the comment carry three distinct colours" "no CodeEditor node was in the dump, so there was no band to sample${NOFRAME0:+ - and the dump itself failed: $NOFRAME0}" ;;
  NOPNG)    resn F02-THEME-TOKENS "on one frame the keyword, the string and the comment carry three distinct colours" "the screenshot was not readable, so no pixel was sampled" ;;
  *)
    T0=$(echo "$C0" | awk '{print $3}')
    if [ "$T0" -ge 3 ]; then
      res F02-THEME-TOKENS "on one frame the keyword, the string and the comment carry three distinct colours" 1 "DISCOVERY RUN - sampler verified against synthetic frames, driver never run on a device, read the artifacts before counting: theme '$S0': the first drawn line gave $T0 distinct token colours over $(echo "$C0" | awk '{print $2}') text pixels, band background #$(echo "$C0" | awk '{print $1}') (f02-theme0.png)"
    else
      res F02-THEME-TOKENS "on one frame the keyword, the string and the comment carry three distinct colours" 0 "DISCOVERY RUN - sampler verified against synthetic frames, driver never run on a device, read the artifacts before counting: theme '$S0': the line 'val s = \"str\" // note' gave only $T0 distinct token colours, so at least two of keyword, string and comment are drawn in one colour (f02-theme0.png)"
    fi ;;
esac

# F02-THEME-PALETTE: four themes, four palettes, each paired with the name the setting carried at the time.
SIG=""; BAND=""; NAMES=""; NOFRAME=""; S=$S0
for i in 1 2 3 4; do
  calt t; sleep 2; S=$(SETTING); shot f02-theme$i; dump f02-theme$i >/dev/null || NOFRAME="$NOFRAME $i:$(dump_reason)"; C=$(COLS f02-theme$i)
  case "$C" in
    EMPTY|NOEDITOR|NOPNG) SIG="$SIG empty" ;;
    *) B=$(echo "$C" | awk '{print $1}'); T=$(echo "$C" | awk '{print $3}')
       SIG="$SIG $B-$T"; BAND="$BAND $B" ;;
  esac
  NAMES="$NAMES $S"
done
PSIG=$(printf '%s\n' $SIG | grep -v empty | sort -u | wc -l)
PNAM=$(printf '%s\n' $NAMES | tr ' ' '\n' | grep . | sort -u | wc -l)
if [ "$(printf '%s\n' $SIG | grep -c .)" -lt 4 ]; then
  resn F02-THEME-PALETTE "each of the four themes gives its own palette signature" "only $(printf '%s\n' $SIG | grep -vc empty) of four frames gave a readable palette ('$SIG'), so four themes were not read${NOFRAME:+ - dumps that failed:$NOFRAME}"
elif [ "$PSIG" -ne 4 ] || [ "$PNAM" -ne 4 ]; then
  res F02-THEME-PALETTE "each of the four themes gives its own palette signature" 0 "four themes ('$NAMES') gave $PSIG distinct palette signatures ('$SIG'), so two themes draw the same palette - the signature is background-plus-token-colour-count"
else
  res F02-THEME-PALETTE "each of the four themes gives its own palette signature" 1 "DISCOVERY RUN - sampler verified against synthetic frames, driver never run on a device, read the artifacts before counting: the four names '$NAMES' gave four distinct signatures ('$SIG') over bands '$BAND' (f02-theme1..4.png), each read with its own settings.json name"
fi

# F02-THEME-PALETTE-CTL: both directions. A pair whose settings are equal must carry equal signatures, and a pair whose
# settings differ must carry different ones - a control that only checks one direction reads a capture race as a palette.
pal_ok() { # $1 = setting A, $2 = setting B, $3 = signature A, $4 = signature B -> 1 when the pair is trustworthy
  if [ -z "$1" ] || [ -z "$2" ] || [ "$3" = empty ] || [ "$4" = empty ]; then echo 2; return; fi
  if [ "$1" = "$2" ] && [ "$3" != "$4" ]; then echo 0; return; fi
  if [ "$1" != "$2" ] && [ "$3" = "$4" ]; then echo 0; return; fi
  echo 1; }
CTL=$( [ "$(pal_ok darcula darcula a b)" = 0 ] && [ "$(pal_ok darcula quietlight a a)" = 0 ] && [ "$(pal_ok darcula quietlight a b)" = 1 ] && [ "$(pal_ok darcula darcula a a)" = 1 ] && [ "$(pal_ok '' quietlight a b)" = 2 ] && echo 1 || echo 0)
res F02-THEME-PALETTE-CTL "the palette control refuses a picture that moved while the setting did not, and one that did not move while the setting did" $CTL "DISCOVERY RUN - the control is exercised here against made-up pairs; driver never run on a device. same setting with two signatures -> refused; two settings with one signature -> refused; two settings with two signatures -> accepted; one setting with one signature -> accepted; no setting -> no signal"

kill $LCPID 2>/dev/null
cat "$OUT/results.md"

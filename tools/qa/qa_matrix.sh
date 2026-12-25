#!/usr/bin/env bash
# KeyPort pairwise feature-combination matrix. Usage: qa_matrix.sh app-debug.apk out-dir SCREEN [EXTRA] [SEED]
# SCREEN: portrait411 | phone360 | narrow270 | land411 | land360 | unfolded
# Cases come from gen_pairs.py (every pair of: sidebar, doc, terminal, split, overlay, fold appears in some case) and run on that screen.
# Per case: fresh install state, build the state with real key chords, screenshot + uiautomator dump, layout_check.py oracle
# (offscreen / overlapping text), crash + ANR scan. A case is FAIL on a crash or a layout finding; PASS otherwise. Screenshots are
# saved for every case; the human-review column is the screenshot name. Exit 1 on any FAIL.
# The seed decides the case list, so a matrix run has to carry one that can be typed again. It was the clock, which
# made every run a different sample: the two landscape reds in 47963929913 could not be replayed, because the seed
# existed only in header.txt and nothing else in the artifact said which cases ran. 0 is gen_pairs.py's own
# default, so a run that names no seed tests the canonical list instead of a lottery, and any run can be repeated.
APK=$1; OUT=${2:-matrix-out}; SCREEN=${3:-portrait411}; EXTRA=${4:-8}; SEED=${5:-0}; BUILD=${6:-unknown}; PKG=app.keyport.ide
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$HERE/lib/chrome_budget.inc.sh"   # the chrome budget in dp, one definition for every row that asserts it
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it before pressing
# The panel lib calls two externals in command position. They are functions elsewhere in tools/qa, so the driver has to
# resolve them by name or the call dies as 127 inside a device job; fold_rows.sh carries the same two pass-throughs.
adb()   { command adb "$@"; }
sleep() { command sleep "$@"; }

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

anr_suppress "$OUT" setup || true
# A result that cannot name its build is not evidence. Until 2026-12-08 a matrix artifact held no build id at all: the
# only record of which APK a cell measured was the dispatch call, so run 47963929913's landscape reds could not even be
# attributed to a build from their own files. The build run id comes in as the sixth argument and leads results.md.
printf 'Tested build: run %s\n\n' "$BUILD" >> "$OUT/results.md"
printf '| Case | State | Result | Findings | Screenshot |\n| --- | --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb install -r -t "$APK" >/dev/null || { echo "| install | APK install | FAIL | adb install failed | |" >> "$OUT/results.md"; exit 1; }
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
CTRL=113; SHIFT=59; ALT=57; GRAVE=68; BSLASH=73; LBR=71; RBR=72; MHOME=122
kc() { adb shell input keycombination "$@"; sleep 0.9; }
key() { adb shell input keyevent "$1"; sleep 0.6; }
txt() { local t="${1// /%s}"; adb shell "input text '$t'"; sleep 0.8; }
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the certified dump, and dump_to() for the calls that read the file. The
# private body this replaces handed panel.inc.sh and picker.inc.sh a dump of their own; they call bare `dump`, so what
# they read changes with this line and nothing else in the file does.
alive() { adb shell pidof $PKG >/dev/null; }
pngwh() { python3 - "$1" <<'PYX'
import struct,sys
d=open(sys.argv[1],'rb').read(33)
print(struct.unpack('>I',d[16:20])[0], struct.unpack('>I',d[20:24])[0])
PYX
}
termtop() { python3 - "$1" <<'PYX'
import re,sys,xml.etree.ElementTree as ET
best=0
for n in ET.parse(sys.argv[1]).iter('node'):
    tx=(n.get('text') or ''); b=n.get('bounds')
    if not b or 'Terminal' not in tx: continue
    m=re.match(r'\[\d+,(\d+)\]\[\d+,(\d+)\]',b)
    if m: best=max(best,int(m.group(2)))
print(best)
PYX
}

screen_setup() {
  adb shell wm size reset >/dev/null; adb shell wm density reset >/dev/null
  # auto-rotate off first, then lock the rotation: a land screen that quietly stays portrait is not landscape evidence
  adb shell settings put system accelerometer_rotation 0
  adb shell wm user-rotation lock 0 >/dev/null 2>&1
  case $SCREEN in
    portrait411) adb shell settings put system user_rotation 0 ;;
    phone360)    adb shell wm size 720x1604; adb shell wm density 320; adb shell settings put system user_rotation 0 ;;
    narrow270)   adb shell wm size 540x1296; adb shell wm density 320; adb shell settings put system user_rotation 0 ;;
    land411)     adb shell wm size 2400x1080; adb shell wm density 420; adb shell wm user-rotation lock 0 >/dev/null 2>&1; adb shell settings put system user_rotation 0 ;;   # a forced landscape size, as land360 does: rotation alone left the emulator portrait
    land360)     adb shell wm size 1604x720; adb shell wm density 320; adb shell wm user-rotation lock 0 >/dev/null 2>&1; adb shell settings put system user_rotation 0 ;;
    unfolded)    adb shell wm size 1812x2176; adb shell wm density 420; adb shell settings put system user_rotation 0 ;;
  esac; sleep 3
  # The chrome above the terminal is a pixel count; whether it is too much depends on the screen, so the row reports
  # it in dp as well. Density is fixed per screen, so it is read once here rather than per row.
  DEN=$(adb shell wm density | grep -o '[0-9]*' | tail -1)
  echo "requested=$SCREEN display=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1) rotation=$(adb shell settings get system user_rotation | tr -d '\r') density=${DEN:-unknown}" | tee -a "$OUT/header.txt"; }
palette_cmd() { kc $CTRL $SHIFT 44; sleep 1; txt "$1"; sleep 1; key 66; sleep 2; }   # Ctrl+Shift+P, filter, Enter
BLOCK_TYPED=0
apply() { # sb doc term split ovl fold
  local sb=$1 doc=$2 term=$3 split=$4 ovl=$5 fold=$6
  PANEL_SETUP=""   # set when this cell's own terminal state could not be established; read by the verdict below
  case $doc in
    file)  kc $CTRL 42; txt "def f():"; key 66; txt "    x = 1"; key 66; txt "    return x"; key 66 ;;     # Ctrl+N, a python block
    tabs3) for k in 1 2 3; do kc $CTRL 42; txt "def f$k():"; key 66; txt "    x = $k"; key 66; txt "    return x"; key 66; done ;;
  esac
  [ "$sb" = open ] && kc $CTRL 30                # Ctrl+Shift+E opens the explorer sidebar
  # THE PANEL STATE IS READ, NOT COUNTED. Ctrl+` and Ctrl+Shift+` both toggle the terminal (MainActivity.kt:2038-2041), so a
  # matrix cell that presses them blind inherits whatever state the cell before it left. ensure_panel/ensure_hidden come from
  # lib/panel.inc.sh, which this file sources at the top and whose presence the declare -F guard there demands: the include
  # was missing and the guard refused the whole run before its first case (exit 3, run 49827516496), which is the guard
  # working, not a matrix result. A cell that cannot establish its own terminal state now says so in its Result column
  # instead of judging the state the cell before it left.
  case $term in
    panel) ensure_panel qm-panel 3 || { PANEL_SETUP="the terminal panel was not proven up for this cell, so term=panel was never established"; echo "qm: the terminal panel was not proven up for the panel) cell (panel.txt)" >> "$OUT/panel.txt"; } ;;
    # A CELL THAT COULD NOT PROVE THE PANEL UP DOES NOT PRESS THE SECOND CHORD. Ctrl+Shift+` opens another terminal and only
    # means "two" once one is proven open; pressing it on an unreadable screen is the blind press this migration removes.
    two)   if ensure_panel qm-panel 3; then kc $CTRL $SHIFT $GRAVE; else PANEL_SETUP="the terminal panel was not proven up, so the second terminal was never opened and term=two was never established"; echo "qm: the terminal panel was not proven up, so the two) cell pressed nothing (panel.txt)" >> "$OUT/panel.txt"; fi ;;
  esac; sleep 2
  [ "$split" = on ] && kc $CTRL $BSLASH
  if [ "$fold" = folded ]; then [ "$term" != none ] && kc $CTRL 8; key 111 2>/dev/null; kc $CTRL $MHOME; kc $CTRL $SHIFT $LBR; fi   # Ctrl+1 focus editor pane (best effort), caret to top, fold
  case $ovl in
    palette)  kc $CTRL $SHIFT 44 ;;
    find)     kc $CTRL 34 ;;
    replace)  kc $CTRL 36 ;;
    goto)     kc $CTRL 35 ;;
    quickopen) kc $CTRL 44 ;;
    problems) kc $CTRL $SHIFT 41 ;;
    git)      kc $CTRL $SHIFT 35 ;;
    settings) palette_cmd "Settings: Open Settings" ;;
    pair)     palette_cmd "Remote: Pair Devices" ;;
    linked)   palette_cmd "Remote: Linked Devices" ;;
  esac; sleep 2; }
cleanup() { key 111; key 111; key 111; }
screen_setup
python3 "$HERE/gen_pairs.py" --seed "$SEED" --extra "$EXTRA" > "$OUT/cases.txt"
echo "screen=$SCREEN seed=$SEED cases=$(wc -l < "$OUT/cases.txt") build=$BUILD" | tee "$OUT/header.txt"
n=0; fails=0; nosig=0
# WHAT THIS RUN JUDGED, NOT ONLY WHAT IT RAN. The exit is FAIL-driven, so a run where a third of the cases measured
# nothing still prints success, and "41 of 41 cases, 0 FAIL" reads as 41 judged. These counters are what let the final
# sentence state the population the run can defend - cases judged, and for the rest, why nothing was measured.
judged=0; passes=0; nsig_overlay=0; nsig_setup=0; nsig_other=0
while read -r -u 3 sb doc term split ovl fold; do
  n=$((n+1)); id=$(printf '%s-%03d' "$SCREEN" $n); state="sidebar=$sb doc=$doc term=$term split=$split overlay=$ovl fold=$fold"
  fresh clear; apply $sb $doc $term $split $ovl $fold   # clear kept: this file's own fresh() always cleared, so the argument preserves what each case starts from
  dump_to "$id"; shot "$id"
  f=$(python3 "$HERE/layout_check.py" "$OUT/$id.xml" $([ "$ovl" != none ] && echo --no-overlap) | grep -v '^$' | tr '\n' ';')
  note=
  nsclass=""   # why this case measured nothing, when it did: overlay / setup / other
  r=PASS; HARD=0   # HARD: a product fact (dead app, crash, portrait display). It survives a setup failure below.
  alive || { r=FAIL; f="app not running; $f"; HARD=1; }
  crashed "${ROWLOG:-}" && { r=FAIL; f="crash/ANR in logcat; $f"; HARD=1; }
  [ -n "$f" ] && [ "$r" = PASS ] && r=FAIL
  # a land screen that stayed portrait is not landscape evidence, whatever the case asserted
  case $SCREEN in land*)
    read -r PW PH <<<"$(pngwh "$OUT/$id.png")"
    if [ "${PW:-0}" -le "${PH:-0}" ]; then r=FAIL; f="display is ${PW}x${PH} portrait on a landscape screen; $f"; HARD=1; fi ;;
  esac
  # QA: with the terminal open the chrome above it (menu bar, and the tab strip when it draws) must stay within a
  # fixed dp budget, so the terminal keeps the screen. The budget used to be 22% of the height, which measured the
  # screen rather than the chrome: the same 84dp passed on land411 (22% of 1080px at density 420 = 90dp) and failed
  # on land360 (22% of 720px at density 320 = 79dp). 88dp is current behaviour (84dp, an app bar plus a tab bar)
  # plus headroom, so this guards a regression instead of asserting a design opinion, and it is the same number on
  # every screen.
  case $SCREEN in land*)
    if [ "$term" != none ]; then
      read -r CW CH <<<"$(pngwh "$OUT/$id.png")"
      TT=$(termtop "$OUT/$id.xml")
      # THE SETTINGS PAGE COVERS THE CONTENT VIEW BY DESIGN. GAP-SETTINGS-FULLSCREEN requires it to cover the window
      # and passes 16 of 16 pixel samples, so with it up the terminal header cannot be in the dump. This block used to
      # call that "terminal did not open" and FAIL: twelve false FAILs per matrix run on behaviour we ship on purpose
      # (run 47968831663 and 47968840614, 12 of 12 rows with overlay=settings and a terminal). A row that cannot see
      # its subject says what it saw instead: the page is up, so the terminal chrome is not measurable here.
      # THE PALETTE IS THE SAME CASE AS THE SETTINGS PAGE, AND IT WAS THE REMAINING LANDSCAPE RED. The budget is the menu
      # bar and the tab strip; the palette is neither, and while it is up it sits between the menu bar and the terminal
      # (land360 19 and 40, land411 19: menu bar y=54..110, palette band y=126..206, terminal from y=206, against 162 with
      # the palette closed), so counting the terminal's top as chrome measured the palette's own height and redded 6 of 6
      # land360 cells and 5 of 5 land411 cells that had overlay=pair up. Subtracting that band was the other option and it
      # is worse: it would rest on the palette's bounds being reliably measurable, which is the assumption this suite has
      # spent the day removing. So an overlay the case dispatched, and the dump proves is up, is NO-SIGNAL naming it.
      # A MARKER IS ONLY CLAIMED WHERE THE DUMP PROVES THE SURFACE: settings by its Theme row, the palette by its own
      # query field, pair/linked by the command row this row typed. An overlay with no marker falls through to the
      # measurement and says so in the cell, which can only red a case, never excuse one.
      # THE PALETTE'S MARKER IS ITS OWN CLOSE AFFORDANCE, NOT THE WORD "Search". land360-019 carries TWO nodes reading
      # text="Search" - the activity bar's at [15,216] and the menu bar's at [847,62] - so a Search match is true of almost
      # every case with a sidebar or a menu bar and would have excused real chrome reds. The palette's own node is
      # content-desc="Close palette" at [1298,74], beside its prompt and its command rows ("Terminal: guest types in the
      # host terminal (default)" at [242,126][1362,206]).
      OVL_UP=""
      case $ovl in
        settings) grep -q 'text="Theme"' "$OUT/$id.xml" && OVL_UP=settings ;;
        palette|pair|linked|quickopen|problems|git)
                  grep -q 'content-desc="Close palette"' "$OUT/$id.xml" && OVL_UP=$ovl ;;
      esac
      if [ -n "$OVL_UP" ]; then
        # NO-SIGNAL, NOT A PASS WITH A NOTE. The case measured the overlay (it is up) and the app (alive), but the chrome
        # assertion it exists for measured nothing, and a note in the evidence column is invisible to every count that
        # reads this table. The word goes in the Result column, where the population sees it: never a PASS, and the
        # FAIL-only row gates stay green because nothing here went red. The terminal top is recorded unjudged.
        [ "$r" = PASS ] && { r=NO-SIGNAL; nsclass=overlay; f="NO-SIGNAL: overlay=$OVL_UP is up and covers the content view (its own nodes are in the dump), so the terminal chrome behind it is not measurable - the budget is the menu bar and the tab strip, and the overlay is neither; terminal top y=${TT:-0} of ${CH:-0}px recorded unjudged; the overlay is up and the app is alive"; }
      elif [ "$ovl" = settings ]; then
        r=FAIL; f="the Settings page was expected to cover the window and its Theme row is not in the dump; $f"
      elif [ "${TT:-0}" -gt 0 ] && [ "${CH:-0}" -gt 0 ]; then
        # Density must be a number before it divides. An unreadable density used to abort the case loop through
        # `set -e` (run 47972620851 wrote 2 rows of 41 that way), so it falls back to mdpi and says so in the row.
        DENN=$DEN; case $DENN in ''|*[!0-9]*) DENN=160; DPSRC="density $DEN unreadable, assumed 160" ;; *) DPSRC="density $DEN" ;; esac
        dp=$(( TT*160/DENN ))
        if [ "$dp" -gt "$CHROME_BUDGET_DP" ]; then
          r=FAIL; f="terminal-open chrome is ${dp}dp (terminal starts at y=$TT of ${CH}px, $DPSRC; target <= ${CHROME_BUDGET_DP}dp)$([ "$ovl" != none ] && echo "; overlay=$ovl was dispatched by this row and no marker for its surface is in the dump, so this number may be the overlay and not the chrome"); $f"
        else
          note="terminal-open chrome ${dp}dp (y=$TT of ${CH}px, $DPSRC, target <= ${CHROME_BUDGET_DP}dp)"
        fi
      else
        # WHICH FAILURE IS IT? An overlay can swallow the chord that opens the terminal, or the terminal can open
        # behind it with the header out of view. The dump tells them apart without guessing: the content behind an
        # overlay stays in it (the editor's own nodes do; the settings page is the one view that replaces the content
        # view), so a dump with no Terminal node anywhere means the terminal never opened. The counts are printed so
        # the row carries the evidence rather than the conclusion.
        # Count occurrences, not lines: the dump is one line, so grep -c would always say 1.
        tno=$(grep -o 'Terminal' "$OUT/$id.xml" | wc -l)
        nno=$(grep -o 'text="[^"]' "$OUT/$id.xml" | wc -l)
        pal=""; [ "$ovl" = palette ] && grep -q 'content-desc="Close palette"' "$OUT/$id.xml" && pal=" (the palette is up: its Close palette node is in the dump)"
        [ "$ovl" != none ] && [ -z "$OVL_UP" ] && pal="$pal (overlay=$ovl was dispatched by this row and no marker for its surface is in the dump)"
        r=FAIL; f="terminal header not found while term=$term: $tno node(s) in the dump_to mention Terminal and it carries $nno node(s) with text, so the terminal is not in the window at all, not merely behind overlay=$ovl$pal; $f"
      fi
    fi ;;
  esac
  # A CELL THAT COULD NOT SET ITS OWN TERMINAL STATE JUDGES NOTHING. The guard at the top of this file now refuses a run
  # with no panel lib, but a panel that is up and unreadable is the same problem one cell at a time: the cell then measured
  # whatever state the previous cell left, and both of its outcomes are wrong - a PASS says the state was built, a FAIL
  # blames the app for a state this row failed to build. A dead app, a crash or a portrait display is a product fact and
  # survives (HARD); everything else becomes NO-SIGNAL naming the setup that did not hold.
  if [ -n "${PANEL_SETUP:-}" ] && [ "$HARD" = 0 ]; then
    r=NO-SIGNAL; nsclass=setup; f="NO-SIGNAL: $PANEL_SETUP; this cell measured the state it found rather than the one it set; app alive; was: ${f:-clean}"
  fi
  # states that must show the editor status bar: no overlay, bearing doc
  if [ "$ovl" = none ] && [ "$doc" != welcome ] && [ "$term" = none ] && ! grep -qE 'Ln [0-9]+, Col [0-9]+' "$OUT/$id.xml"; then r=FAIL; f="status bar 'Ln x, Col y' missing; $f"; fi
  # the Welcome tab must show its panel unless something covers it
  if [ "$doc" = welcome ] && [ "$ovl" = none ] && [ "$split" = off ] && [ "$term" = none ] && ! grep -q 'Start typing' "$OUT/$id.xml"; then r=FAIL; f="Welcome text missing; $f"; fi
  # the menu bar and a tab must be present when nothing is meant to cover them (no overlay, no terminal-only squeeze)
  if [ "$ovl" = none ] && ! grep -q 'text="File"' "$OUT/$id.xml"; then r=FAIL; f="menu bar item File missing (covered or not drawn); $f"; fi
  case $r in
    PASS) judged=$((judged+1)); passes=$((passes+1)) ;;
    FAIL) judged=$((judged+1)); fails=$((fails+1)) ;;
    NO-SIGNAL)
      nosig=$((nosig+1))
      case ${nsclass:-other} in
        overlay) nsig_overlay=$((nsig_overlay+1)) ;;
        setup)   nsig_setup=$((nsig_setup+1)) ;;
        *)       nsig_other=$((nsig_other+1)) ;;
      esac ;;
  esac
  ev=${f:-clean}; [ -n "${note:-}" ] && ev="$ev; $note"
  echo "| $id | $state | $r | $ev | $id.png |" >> "$OUT/results.md"; echo "$id $r $state $ev"; row_window_close
  cleanup
done 3< "$OUT/cases.txt"

# SB1 (phone widths only): the sidebar floats over the editor; tapping the editor area outside the panel must dismiss it.
case $SCREEN in phone360|narrow270|portrait411)
  fresh clear; kc $CTRL 30; sleep 2; dump_to SB1a; shot SB1a-open   # clear kept, as above
  if grep -q 'No folder\|Ctrl+Shift+O to open a folder' "$OUT/SB1a.xml"; then
    W=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1 | cut -dx -f1); H=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1 | cut -dx -f2)
    adb shell input tap $((W*85/100)) $((H/2)); sleep 2; dump_to SB1b; shot SB1b-after-tap
    if ! grep -qE 'Ln [0-9]+, Col [0-9]+' "$OUT/SB1b.xml"; then r=FAIL; f="SB1b dump_to has no editor status bar (empty dump_to or editor still covered): a missing sidebar header proves nothing"; elif grep -q 'No folder\|Ctrl+Shift+O to open a folder' "$OUT/SB1b.xml"; then r=FAIL; f="sidebar still open after tapping the editor area (no outside-tap dismiss)"; else r=PASS; f=clean; fi
  else r=FAIL; f="sidebar did not open with Ctrl+B"; fi
  [ "$r" = FAIL ] && fails=$((fails+1))
  echo "| SB1-$SCREEN | sidebar outside-tap dismiss | $r | $f | SB1b-after-tap.png |" >> "$OUT/results.md"; row_window_close ;;
esac
kill $LCPID 2>/dev/null
adb shell wm size reset >/dev/null; adb shell wm density reset >/dev/null; adb shell wm user-rotation free >/dev/null 2>&1; adb shell settings put system user_rotation 0
# EVERY CASE IN THE LIST HAS TO HAVE A ROW. A case that aborted the loop used to leave the script exiting 0 on the
# cases it did run: run 47972620851 wrote 2 rows of 41, said "2 cases, 0 FAIL", and the job went green. A short
# table is a red, named with the population it actually covered.
want=$(wc -l < "$OUT/cases.txt")
# The population check is shared, not a copy: row_population_check.py compares a ledger to a row script's
# declarations for every other runner, and here to the case list, which is this runner's population.
if ! pmsg=$(python3 "$HERE/row_population_check.py" --cases "$OUT/cases.txt" --results "$OUT/results.md"); then
  echo "$pmsg"
  echo "| $SCREEN-CASE-COUNT | every case in the list has a row | FAIL | the case list has $want cases and this run did not write a row for each; $pmsg | - |" >> "$OUT/results.md"; row_window_close
  fails=$((fails+1))
fi
# THE SENTENCE A GREEN RUN IS ALLOWED TO MAKE. A NO-SIGNAL row is never a PASS and the exit is FAIL-driven, so
# "41 of 41 cases, 0 FAIL" read as 41 judged when a third of them measured nothing. This states the population the run
# can defend - judged, and why the rest measured nothing - in the job's own output and in the ledger the merge reads.
# THE SENTENCE ITSELF DOES NOT CHANGE THE COLOUR; THE RULE BELOW IT DOES, AND ONLY ON THE TWO CLASSES THE RUN CANNOT
# DEFEND. Redding on every NO-SIGNAL would red every run until the overlay cases are reworked, which is why the overlay
# class stays green and named - it is a state the case itself dispatched. A setup gap or an unclassified one is not that:
# nothing about the case explains it, so a run carrying one cannot read as a full population.
# THE COLOUR FOLLOWS THE POPULATION, NOT ONLY THE FAILS. A green run is allowed to say only what it judged, and it is not
# allowed to say it over cases that measured nothing for a reason nobody classified: "overlay up" is a state the case itself
# dispatched, so those cases are named and stay green, while "setup not established" and "other" are a harness or a
# classification gap the run cannot defend - and a run that cannot say why a case measured nothing reds here rather than
# reading as 41 of 41. This is the last surviving "absent input is a pass" shape in this runner, and it is closed by
# colouring the population the sentence already states.
if [ "$nsig_other" -gt 0 ] || [ "$nsig_setup" -gt 0 ]; then
  echo "| $SCREEN-POPULATION | every case that measured nothing has a reason the run can defend | FAIL | measured nothing $nosig: overlay up $nsig_overlay (a state the case dispatched, named and left green), setup not established $nsig_setup, other $nsig_other - the last two are gaps this run cannot defend, so it cannot read as a full population | - |" >> "$OUT/results.md"; row_window_close
  fails=$((fails+1))
fi
# THE ROW CLOSES ITS WINDOW LIKE EVERY OTHER ROW IN THIS FILE. Without it the next row reads this row's crash as its
# own - the shared reader's window starts where the previous row closed it, so a row that never closes one leaves the
# window open across whatever runs next.
row_window_close
[ "$fails" = 0 ]

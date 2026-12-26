#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort palette + rail Settings rows (kp-pal-rail-settings): a palette open when the rail Settings is tapped must not stay open behind Settings.
# v3: the palette-open row derives its tap from the dump instead of a constant. A fixed tap lands on a palette row
# (the palette column spans the rail down to a 21px strip), which is what made the first version read a close-document toast.
# v4: PALRAIL-IME411 measures the rail with the keyboard up, which is where the landscape defect lives; PALRAIL-ESC
# declares the premise its tap needs and reports NO-SIGNAL where the premise does not hold; PALRAIL-CTRL reads its
# baseline column with the keyboard down, because with the keyboard up the status line is not drawn at all.
# Usage: pal_rail_rows.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
# THE LEDGER NAMES THE BUILD IT MEASURED. Without this line a solo run's ledger cannot say which apk was on the device,
# and the qa-multi merge refuses it - "does not say which build it measured" - so no entry can be written from it. The
# row counts are the run's own; the stamp is what ties them to a build. Same call the other row scripts make.
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # the one quote-aware node reader: text_attrs_tap, text_attrs_nodes
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature evidence : NO-SIGNAL. The row's subject was not in this run, so it measured nothing and
  # says so in the Result column rather than in a note beside a verdict: a note is invisible to every count that
  # reads this table. Never a PASS, never a verdict on the feature.
  local r=NO-SIGNAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this resn is a local
  # copy and never called it; the row keeps its reason and gains the names it could not stand on, so the cell says
  # which file and why the verdict changed.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$why"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r"; row_window_close; }
railprobe() { # dump basename -> "N winh items": how many of the rail's six labels are drawn in the rail column
  # (x0<160, which is what separates them from the menu bar's own Settings/Search/Run/Git), the app window's usable
  # bottom edge (the code editor's y2: with the IME up the window ends there), and each label's origin.
  # THE NODES ARE THE LIBRARY'S; THE RAIL'S COLUMN AND THE WINDOW'S EDGE ARE THIS ROW'S. The copy here read `<node [^>]*>`,
  # so a node whose text held a '>' - a label, a command, a path - was cut before its class and bounds and stopped counting
  # as a rail item the app had drawn.
  text_attrs_nodes "$OUT/$1.xml" "$OUT/$1.nodes.txt"
  python3 - "$OUT/$1.nodes.txt" <<'PYX'
import re,sys
names={'Files','Search','Git','Run','Devices','Settings'}
rail=[]; winh=0
for n in open(sys.argv[1],errors='ignore'):
    t=re.search(r' text="([^"]*)"',n); c=re.search(r'class="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not b: continue
    a=list(map(int,b.groups()))
    if c and c.group(1)=='io.github.rosemoe.sora.widget.CodeEditor': winh=a[3]
    if t and t.group(1) in names and a[0]<160: rail.append((t.group(1),a))
print(len(rail), winh, ','.join('%s@%d,%d'%(n,a[0],a[1]) for n,a in rail) or 'none')
PYX
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
# THE KEYBOARD SHRINKS THE WINDOW, AND A SHORT WINDOW CLIPS THE RAIL. At 2400x1080 with the keyboard up the app window
# is 426px tall and only Files, Search and the top of Git are laid out: the rail's Settings item is below the window
# edge and is not in the dump at all (run 47990693685, palrail-ctrl-settings.png). The rail rows measure the rail, so
# the keyboard is put down before a target is derived, and a keyboard that will not go down is reported as itself
# rather than as a missing rail.
ime_down() { local i; for i in 1 2 3 4 5 6; do
    adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true' || return 0
    adb shell input keyevent 4; sleep 1
  done
  adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true' && return 1 || return 0; }
ime_state() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true' && echo up || echo down; }
tap_text() { # "x y" of the first node whose text/content-desc matches $2 (ERE) in dump $1; 1 when there is none
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  # The copy here was `<node [^>]*>`, which stops at the first '>' inside an attribute. text_attrs_tap carries the
  # quote-aware match, compares the label unescaped the way the screen shows it, and answers the same point.
  text_attrs_tap "$OUT/$1.xml" "$2"
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
fresh clear; adb shell input keyevent 3; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
settings_open() { texts so$RANDOM >/dev/null 2>&1; grep -q 'Close settings' "$OUT/$1.xml" 2>/dev/null; }
pal_open()  { local f=po$RANDOM; dump $f >/dev/null; grep -q 'File: Save' "$OUT/$f.xml"; }   # palette rows live in the raw dump (QA's PAL-RAIL-SETTINGS reads the same string)
# railset: the rail Settings tap target, read from the dump instead of a constant. Prints "cx cy layoutW exposedW":
# the innermost clickable that contains the rail's 'Settings' label gives the centre and its LAYOUT width (uiautomator
# bounds are layout bounds and ignore what is drawn on top of them); exposedW = min(right edge, left edge of the
# palette's rows) - left edge, taken from the same dump, so it is how much of the target the palette does not cover.
# The tap goes to the middle of the exposed strip. Empty when the label is not in the dump.
railset() { # [$1 = dump basename]
  local f=${1:-rs$RANDOM}
  dump $f >/dev/null
  # WHOLE NODES FROM THE LIBRARY, the rail's own geometry from here. `<node [^>]*>` cut a node at the first '>' in an
  # attribute, so a clickable whose text held one lost the bounds the tap target is derived from.
  text_attrs_nodes "$OUT/$f.xml" "$OUT/$f.nodes.txt"
  python3 - "$OUT/$f.nodes.txt" <<'PYX'
import re,sys
nodes=[]
for n in open(sys.argv[1],errors='ignore'):
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not b: continue
    a=list(map(int,b.groups())); t=re.search(r' text="([^"]*)"',n); c=re.search(r'clickable="(\w+)"',n)
    nodes.append((a,t.group(1) if t else '',c.group(1)=='true' if c else False))
allset=[a for a,t,c in nodes if t=='Settings']
lab=[a for a in allset if a[0]<160]
winh=max((a[3] for a,_,_ in nodes), default=0)
if not lab:
  # SAY WHICH IT IS. A 'Settings' node at x>=160 is the menu bar's item, not the rail's, and reporting that as "not in
  # the dump" hid the difference (QA, 2026-12-08): at 2400x1080 the only Settings node was the menu item at [251,91].
  where=','.join('%d,%d' % (a[0],a[1]) for a in allset) or 'none'
  print('')
  print('no rail Settings node: %d Settings node(s) in the dump at %s, window %dpx tall, all of them outside the rail column (x<160)' % (len(allset), where, winh))
  sys.exit(1)
a=lab[0]; cx=(a[0]+a[2])//2; cy=(a[1]+a[3])//2
cand=[a2 for a2,t,c in nodes if c and a2[0]<=cx<=a2[2] and a2[1]<=cy<=a2[3]]
if not cand: cand=[a]
best=min(cand,key=lambda r:(r[2]-r[0])*(r[3]-r[1]))
# the palette rows are wide text nodes of the form "Group: Command"; their left edge is where the palette starts
pal=[a[0] for a,t,c in nodes if re.match(r'^[A-Za-z ]+: ',t) and (a[2]-a[0])>500 and a[0]>=best[0]]
edge=min(pal) if pal else best[2]
right=min(best[2],edge); exp=max(0,right-best[0])
tx=(best[0]+right)//2 if exp>0 else (best[0]+best[2])//2
print(tx,(best[1]+best[3])//2,best[2]-best[0],exp)
print('rail Settings at %d,%d of a %dpx tall window; %d Settings node(s) in the dump, %d of them in the rail column' % (best[0],best[1],winh,len(allset),len(lab)))
PYX
}
geo() { echo "" >> "$OUT/results.md"; echo "geometry $1: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n') | rotation=$(adb shell settings get system user_rotation | tr -d '\r\n') | accelerometer_rotation=$(adb shell settings get system accelerometer_rotation | tr -d '\r\n')" >> "$OUT/results.md"; }
col() { status "$1" | sed -E 's/.*Col ([0-9]+).*/\1/'; }
geo start   # the rows assume portrait: record the geometry they ran in
# PALRAIL-CTRL: control - rail Settings (no palette) -> Esc -> typed text lands in the editor (the rail tap and Esc work at all)
ctrl n; sleep 2      # a fresh install shows the Welcome tab, which has no caret: open an empty editable doc first
adb shell input tap 400 600; sleep 1; txt w; sleep 1      # warmup keystroke: the first input after a fresh start can be dropped; the row measures the next two
# THE BASELINE IS READ WITH THE KEYBOARD DOWN, and that is a fix, not a preference. Run 47992385320 read it with the
# keyboard up at 914x411dp: the app window ended at 426px, the status line is below that edge and was not drawn at
# all, so the baseline was empty and the "+2" could not be evaluated ("Col  -> 4"). The typing landed exactly as
# claimed; only the reading it was compared against was missing. The row's subject is typing landing after the rail
# tap and Esc, so the baseline is read where the status line exists.
IMEOK=yes; ime_down || IMEOK=no
C0=$(col c0)
RC=$(railset); read -r CX CY CW CE <<< "$(echo "$RC" | sed -n 1p)"; RDIAG=$(echo "$RC" | sed -n 2p)
# No fallback coordinate. The old one was `input tap 60 915`, a portrait constant that lands nowhere in a 1080-tall
# landscape window; a target that cannot be derived is reported as such, with the reason, instead of guessed.
if [ -n "$CX" ]; then adb shell input tap "$CX" "$CY"; sleep 2; fi; shot palrail-ctrl-settings
texts c1 >/dev/null; S1=$(grep -c 'Close settings' "$OUT/c1.xml")
adb shell input keyevent 111; sleep 2
texts c2 >/dev/null; S2=$(grep -c 'Close settings' "$OUT/c2.xml")
txt zq; sleep 1; C1=$(col c3)
# THE DUMP'S ARRIVAL IS ITS OWN FACT. The tap target and the two panel counts are read out of c1/c2/c3, and a dump that
# never came back makes every one of them a fact about a file that does not exist - the row then reds as if the rail were
# not drawn. A missing dump is the harness. A dump that DID come back and does not carry the rail's own node is the app not
# drawing the rail, which is the product, and it stays a FAIL.
DUMPMISSING=""
for d in c1 c2 c3; do { [ -s "$OUT/$d.xml" ] && grep -q '<node' "$OUT/$d.xml" 2>/dev/null; } || DUMPMISSING="$DUMPMISSING $d"; done
if [ -n "$DUMPMISSING" ]; then
  precondition_row "PALRAIL-CTRL" "control: rail Settings, tap derived from the dump, opens the panel, Esc closes it, typed 'zq' lands in the editor" "the screen dump(s)$DUMPMISSING never came back, so the tap target and the panel counts are facts about a dump that does not exist. This is a harness fact, not a product finding - a dump that did come back without the rail's node would be the app not drawing it, and that stays a FAIL"
else
res PALRAIL-CTRL "control: rail Settings, tap derived from the dump (target ${CX:-none},${CY:-none}, layout width ${CW:-?}, exposed ${CE:-?}; $RDIAG; keyboard put down first: $IMEOK) opens the panel (Close settings nodes $S1, expect 1+), Esc closes it ($S2, expect 0), typed 'zq' lands in the editor (Col $C0 -> $C1, expect +2)" $([ "${S1:-0}" -ge 1 ] && [ "${S2:-1}" = 0 ] && [ -n "$C0" ] && [ "$C1" = $((C0+2)) ] && echo 1 || echo 0) "palrail-ctrl-settings.png c1.xml c2.xml"
fi
# NO ALLOWANCE FOR PALRAIL-ESC ANY MORE, AND THIS IS A DELETION RATHER THAN A RENEWAL. The declaration was dated 2026-12-18
# and expired, and an expired declaration reds its leg whether or not the row is exercised - which is how it redded run
# 50454143448 while the row itself PASSED. The exemption existed for a window where the IME clipped the rail and there was
# no strip of Settings to tap; that window is closed on this build and the row measures again, so the honest record is the
# run that showed it, not another date. If the row goes NO-SIGNAL again it is a reading about the rail that a person looks
# at, not a tolerance granted in advance.
# PALRAIL-ESC (portrait, dump-derived tap): the rail Settings tapped while the palette is open must close the
# palette and open Settings, and Esc must leave the keyboard on the editor.
# Portrait is the layout that matters and the rail IS reachable there: the palette column covers it except a 21px
# strip at the left edge, and a tap on that strip reaches the rail Settings on both builds (runs 47250568837 and
# 47250581286, Close settings nodes 1 in both). What does not work is a fixed tap: (60,915) landed on the palette's
# own 'File: Close File  Ctrl+W' row (dump po12819.xml: that row spans [21,819][1059,924]) and produced the
# "Unsaved changes" toast, so the tap is derived from the dump here and the exposed width is recorded as evidence.
# The first attempt at this row asked for landscape and never rotated - land/port are not defined in this script,
# both runs stayed 1080x2400 portrait - so there is no rotation here at all.
adb shell input tap 400 600; sleep 1; txt w; sleep 1      # editor focused, first keystroke warmed up
cshift p; sleep 2; shot palrail-palette-open2
P0=$(pal_open && echo yes || echo no)
IME_STATE=$(ime_state)
RS=$(railset escd); read -r TX TY RW RE <<< "$(echo "$RS" | sed -n 1p)"; EDIAG=$(echo "$RS" | sed -n 2p)
if [ -z "$TX" ]; then
  # THE PREMISE, DECLARED RATHER THAN ASSUMED: this row taps a rail Settings node that the open palette leaves
  # reachable, so it needs one to exist inside the rail column (x<160) with some of it exposed past the palette's
  # left edge. At the emulator's own geometry that holds: 411x914dp portrait, a 21px strip of the rail past the
  # palette, Close settings nodes 1 in runs 47250568837 and 47250581286. At 914x411dp with the IME up it does not:
  # the window ends at 426px, the rail is clipped to its first two items and there is no rail Settings node to tap
  # (run 47992385320: 1 Settings node in the dump, the menu bar's at 251,91). A verdict there would be a verdict on
  # a premise that is not met, so the row reports what it measured.
  read -r NE WE LE <<< "$(railprobe escd)"
  resn PALRAIL-ESC "palette open ($P0, expect yes) at a ${WE}px window with the keyboard $IME_STATE: no rail Settings node exists to tap, so the tap this row measures was not performed - $EDIAG; rail items drawn: $NE of 6 ($LE)" "palrail-palette-open2.png escd.xml"
else
  adb shell input tap "$TX" "$TY"; sleep 2; shot palrail-after-rail2
  P1=$(pal_open && echo yes || echo no)
  texts r1 >/dev/null; S1=$(grep -c 'Close settings' "$OUT/r1.xml")
  adb shell input keyevent 111; sleep 2; shot palrail-after-esc2
  P2=$(pal_open && echo yes || echo no)
  texts r2 >/dev/null; S2=$(grep -c 'Close settings' "$OUT/r2.xml")
  texts r3 >/dev/null; C2=$(col r3); txt yy; sleep 1; texts r4 >/dev/null; C3=$(col r4)
  P3=$(pal_open && echo yes || echo no)
  IME=$(adb shell dumpsys input_method | grep -q 'mInputShown=true' && echo yes || echo no)
  res PALRAIL-ESC "palette open ($P0, expect yes), rail Settings target layout width $RW px, exposed past the palette $RE px (both recorded, tapped at $TX,$TY, the middle of the exposed strip) -> tap reaches the rail and opens Settings (nodes $S1, expect 1+) and the palette is gone (palette present $P1, expect no) -> Esc: Settings closed ($S2, expect 0), palette still gone ($P2, expect no) -> typed 'yy' lands in the editor (Col $C2 -> $C3, expect +2; palette after typing: $P3, expect no); IME after: $IME (recorded)" $([ "$P0" = yes ] && [ "${S1:-0}" -ge 1 ] && [ "$P1" = no ] && [ "${S2:-1}" = 0 ] && [ "$P2" = no ] && [ -n "$C2" ] && [ "$C3" = $((C2+2)) ] && [ "$P3" = no ] && echo 1 || echo 0) "palrail-palette-open2.png palrail-after-rail2.png palrail-after-esc2.png r1.xml r2.xml"
fi

# PALRAIL-IME411: THE LANDSCAPE DEFECT, MEASURED RATHER THAN DESCRIBED. With the soft keyboard up and no overlay
# open, is the whole activity rail drawn at this window? At 914x411dp the app window ends at 426px and only Files and
# Search are laid out: Run, Devices and Settings are not drawn at all (run 47990693685, palrail-ctrl-settings.png).
# The rail's container is an android.widget.ScrollView, so whether the hidden items are reachable by scrolling is a
# second question, and this row measures that too with a swipe inside the rail column instead of asserting it either
# way. This is an app/ defect: it is NOT fixed on this branch, and the row exists so the finding is in the tree.
# NO ALLOWANCE FOR PALRAIL-IME411 ANY MORE, FOR THE SAME REASON AS PALRAIL-ESC ABOVE. The declaration was dated
# 2026-12-18 and expired, and an expired declaration reds its leg whether or not the row is exercised - which is how it
# redded run 50462386668 while the row itself PASSED, 3 of 3 in that run. The row measures the rail at 914x411dp with the
# keyboard up and records what is drawn and what a swipe inside the rail column reaches; that is a reading a person looks
# at, not a tolerance granted in advance. If it goes NO-SIGNAL again it says so as itself.
adb shell input tap 400 600; sleep 1; txt w; sleep 1
IME1=$(ime_state)
texts im0 >/dev/null        # the dumps the row reads: railprobe reads a file, it does not take one
read -r N0 W0 L0 <<< "$(railprobe im0)"
if [ "${W0:-0}" -gt 200 ]; then adb shell input swipe 60 $((W0-60)) 60 $((W0/3)) 200; sleep 1; fi
texts im1 >/dev/null
read -r N1 W1 L1 <<< "$(railprobe im1)"
if [ "${W0:-0}" -gt 200 ]; then adb shell input swipe 60 $((W0/3)) 60 $((W0-60)) 200; sleep 1; fi
# An unread dump is not a rail with nothing drawn on it. Run 47993763981 and 47993775877 both reported "only  of 6
# rail items are drawn at a px window ()" - the probe had no file to read because the row never took the dump, and
# the empty numbers fell through to the "not reachable" branch. That is the plausible-but-wrong shape this guard
# exists to stop: a harness that measured nothing may not borrow the wording of a measurement.
if [ "${W0:-0}" -le 200 ]; then
  # NO-SIGNAL, NOT FAIL. This branch fires when the row never saw the screen it measures, which is this row's own
  # harness and not the app: a harness defect in the gate's red colour is the false-red shape this suite spent the
  # night removing. The product finding has its own branch below, so nothing is lost by calling this unmeasurable.
  resn PALRAIL-IME411 "the dump taken after typing carried no code editor node (window ${W0:-?}px, items '$L0'), so the rail was not measured at all: the row's own harness, not the app" "im0.xml"
elif [ "${N0:-0}" -ge 6 ]; then
  res PALRAIL-IME411 "with the keyboard $IME1 and no overlay, all 6 rail items are drawn at a ${W0}px window (items: $L0), so nothing is hidden behind the keyboard at this geometry" 1 "im0.xml im1.xml"
elif echo "$L1" | grep -q 'Settings@'; then
  # SAY WHAT WAS SEEN. This branch knows one thing: Settings is in the rail column after one swipe. It cannot speak
  # for the items between the ones drawn before the swipe and Settings, so it does not.
  res PALRAIL-IME411 "with the keyboard $IME1 and no overlay, only $N0 of 6 rail items are drawn at a ${W0}px window ($L0); one swipe inside the rail column (60,$((W0-60)) -> 60,$((W0/3))) leaves $N1 of 6 drawn ($L1) and Settings is one of them, so the rail scrolls and Settings is reachable by scrolling it at this window; the items between are not measured here" 0 "im0.xml im1.xml"
else
  # Same rule: one swipe changed which items are drawn, and Settings is not among them. That is the whole claim.
  res PALRAIL-IME411 "with the keyboard $IME1 and no overlay, only $N0 of 6 rail items are drawn at a ${W0}px window ($L0); one swipe inside the rail column (60,$((W0-60)) -> 60,$((W0/3))) leaves $N1 of 6 drawn ($L1) and Settings is not one of them, so Settings is not in the rail column after one swipe at this window" 0 "im0.xml im1.xml"
fi

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0

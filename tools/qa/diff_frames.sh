#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort working-tree diff frames: drives the diff pane on the emulator in landscape and saves every frame.
# Usage: diff_frames.sh app-debug.apk outdir
# Needs the throwaway sshd on the runner (qa@10.0.2.2, never the user's VPS) and the git repo /home/qa/diffdemo
# that .github/workflows/qa-diff.yml prepares: HEAD committed, worktree edited. Frames land in $OUT, and every
# frame also gets an assertion in $OUT/results.md from the uiautomator dump, so a frame that never opened fails.
# THE TOGGLE IS THE SUBJECT HERE: grave() at the bottom presses Ctrl+` to measure the terminal toggle itself, not to reach
# a state. Row D-panel/TT-style frames are what judge it; a migration to ensure_panel/ensure_hidden would remove the subject.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-diff-out}; PKG=app.keyport.ide; export KP_PKG=$PKG
. "$(dirname "$0")/lib_cell.sh"   # cell(): one definition of the table-cell sanitiser, shared with preview_rows.sh
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
# THE COLD START IS THE LIBRARY'S NOW (kp-190), AND THIS FILE'S SHAPE DIFFERED IN TWO WAYS. It waited by dumping through
# its own dump/has helpers where the library waits on texts; and it accepted only the status bar, not the Welcome panel.
# It had no storage_grant step, and it still has none: this file does not source lib/storage.inc.sh, so the library's
# `command -v storage_grant` guard skips that step and the app's all-files grant is exactly as untouched as it was. Its
# ANR pattern was already tapt 'Wait|Close app|OK'. The wait is clock-bounded rather than thirty dumps, so runtimes either
# side of this commit are not comparable; no row's verdict should differ, and a row that does is a finding.
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
. "$(dirname "$0")/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> ALLOW -> the file in the app sidebar

# THE HELPERS THIS SCRIPT'S SSHKEY ROUTES NEED. lib/sshkey.inc.sh reads the terminal panel state through ensure_panel /
# ensure_hidden instead of pressing Ctrl+J and Ctrl+` blind, so the lib and the assertion have to be here, at top level,
# before the first device interaction. A missing include is exit 3, never a blind press.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

anr_suppress "$OUT" setup || true
printf '| Frame | What it shows | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one keycode map, not a private copy of it
# THROUGH keycode_checked(), AND THE PRIVATE MAP IS GONE. This file carried its own 24-entry copy at line 41 - including
# left 21 and right 22, which the library only learned in the arrows patch, so a copy and the library disagreed about the
# same names for as long as it existed and nothing compared them. An unquoted ${K[$1]} on a name the copy lacked pressed
# the modifier alone and exited 0, which reads on the device exactly like a chord that worked.
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
alt()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $ALT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
grave() { adb shell input keycombination $CTRL 68; sleep 1; }   # Ctrl+` toggles the terminal
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; sleep 1; }
# The soft keyboard stays up after typing in a palette and covers half the frame; BACK closes it and nothing
# else while it is shown, so every frame and dump goes through hidekb (off until the app is up, see KBOK).
KBOK=0
kbup()  { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
hidekb(){ [ "$KBOK" = 1 ] || return 0; local i; for i in 1 2 3; do kbup || return 0; adb shell input keyevent 4; sleep 1; done; }
shot()  { hidekb; adb exec-out screencap -p > "$OUT/$1.png"; }
# THE SCREEN READ IS THE HELPER'S. The local body called hidekb itself and then ran the two dump commands with their statuses
# discarded; lib/dump.inc.sh calls hidekb before every attempt too (declare -F hidekb) when the script defines it, so this
# script keeps its keyboard handling and gains the freshness proof and DUMP_REASON.
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
has()   { grep -q "$1" "$OUT/$2.xml"; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES WHEN ITS OUTPUT IS READ BY A MACHINE. diff_frames is run by host_all
  # and its rows land in a ledger that cannot see exit codes, so a row citing a frame the run never wrote is a promise about
  # a file nothing opened. The cell sanitiser below runs after this, so the sentence it writes is flattened like any other.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $(cell "$4") |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
tap_text() {
  dump_to "$1" || return 2
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# --- the demo repo on the runner: HEAD holds the base text, the worktree holds the edit, so every frame is a
# --- real working-tree diff. The script owns its fixture so it can run from any QA workflow.
sudo -u qa bash -c '
  set -e
  rm -rf /home/qa/diffdemo && mkdir -p /home/qa/diffdemo && cd /home/qa/diffdemo
  git init -q . && git config user.email qa@example.com && git config user.name qa
  printf "one\ntwo\nthree\nfour\nfive\nsix\nseven\neight\n" > mod.txt
  printf "alpha\nbeta\ngamma\n" > nonl.txt
  printf "a\000b\nc\000d\n" > bin.dat
  printf "the line this replaces is long enough to still show after a pan\n" > long.txt
  for i in $(seq 1 60); do if [ $((i % 2)) = 0 ]; then echo "line $i changed"; else echo "line $i"; fi; done > scroll.txt
  git add -A && git commit -qm base
  printf "one\nTWO\nthree\nfour\nfive\nsix\nSEVEN\nextra\neight\n" > mod.txt
  printf "alpha\nbeta\ngamma" > nonl.txt
  printf "replaced with plain text\n" > bin.dat
  python3 -c "print(\"0123456789\" * 10 + \"PAN\" + \"x\" * 300)" > long.txt
  for i in $(seq 1 60); do if [ $((i % 3)) = 0 ]; then echo "line $i edited"; else echo "line $i"; fi; done > scroll.txt
  for i in $(seq 1 60); do printf "page %03d\n" $i; done > paging.txt
'
# A fixture that did not apply would make every diff empty and every frame wrong for the wrong reason, so the
# run stops here instead of reporting four confusing failures.
# paging.txt is untracked on purpose: a file that is not in HEAD is the whole diff, and git diff --stat does not
# list untracked files, so the check reads git status as well.
STAT=$(sudo -u qa bash -c 'cd /home/qa/diffdemo && git --no-pager diff --stat HEAD; git status --porcelain')
echo "$STAT"
if echo "$STAT" | grep -q 'long.txt' && echo "$STAT" | grep -q 'scroll.txt' && echo "$STAT" | grep -q 'mod.txt' && echo "$STAT" | grep -q 'paging.txt'; then
  echo '| FIXTURE | the demo repo holds the edits the frames need | PASS | long.txt, scroll.txt, mod.txt and paging.txt are modified |' >> "$OUT/results.md"
else
  echo '| FIXTURE | the demo repo holds the edits the frames need | FAIL | git diff --stat is missing one of long.txt, scroll.txt, mod.txt, paging.txt |' >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; exit 1
fi
# Landscape: pin the display to the landscape phone the screenshot tests use (802x360 dp at xhdpi), so every
# frame below is a landscape frame whatever the emulator's rotation setting does.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
export KP_DENSITY=280   # read by uirows(): the footer's own 8 dp padding is 8 x density / 160 px
# No soft keyboard in the frames: the harness types through adb, and an on-screen IME would cover the pane.
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2
# Capture state, pinned once for the whole pass and restored at the end: the status bar hidden. It moves the top
# edge of the app window, which is a difference in the capture and not in the app (gate 47619491921), and the rows
# below run in one pass, so it is set here rather than just before the frames that read it. The navigation mode is
# deliberately not pinned: the chrome row anchors on the app's content box, so a nav-mode change moves the content
# bottom and the footer together and the row does not see it.
ORIG_POLICY=$(adb shell settings get global policy_control 2>/dev/null | tr -d '\r')
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1
adb shell settings put global policy_control 'immersive.status=*' >/dev/null 2>&1; sleep 3
PIN=$(adb shell settings get global policy_control 2>/dev/null | tr -d '\r')
PINOK=no; case "$PIN" in *immersive.status*|*immersive.full*) PINOK=yes;; esac

# --- the app's ssh key, authorized on the throwaway sshd (same path as the r04 rows) ---
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
res DF-KEY "the app generated an ssh key for the demo server" $([ -n "$PUB" ] && echo 1 || echo 0) "pub key present: $([ -n "$PUB" ] && echo yes || echo no)"
KBOK=1   # from here on the app is up, so a shown keyboard is safe to dismiss
: # authorized_keys written and read back by sshkey_authorize
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
SSHOK=0; logwait_new "KeyPort : ssh: shell open" 30 || SSHOK=1
res DF-SSH "ssh to the demo server opens a shell (prerequisite for a remote diff)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no)"
# Alt+D belongs to the shell while the terminal has focus: the terminal sends ESC d, which readline reads as
# kill-word forward. The caret goes back to the start of "beta" first (at the end of the line M-d kills nothing),
# so "beta" never reaches the command line and the shell writes a file that holds only "alpha".
# slowtxt types one character per adb call, so the order of the keys cannot be reordered by a loaded emulator (the gate run
# 47580420284 typed "ceho alpha": adb `input text` swapped the first two characters; the frame shows "beta" gone, so Alt+D
# itself had worked). The terminal draws its buffer and exposes no text node, so the line cannot be verified from a dump;
# the verdict is read from the file the shell wrote instead:
#   "alpha"      -> PASS  (kill-word ran, no pane)
#   pane open, or "alpha beta" (chord did nothing) -> FAIL
#   anything else (empty file = the shell got a garbled command, file missing without the pane) -> NO-SIGNAL, never PASS or FAIL
slowtxt() { local s="$1" i c; for ((i=0;i<${#s};i++)); do c="${s:i:1}"; [ "$c" = " " ] && c="%s"; adb shell "input text '$c'"; sleep 0.15; done; sleep 0.5; }
DTRY=0; DV=NOSIGNAL
while [ "$DTRY" -lt 2 ] && [ "$DV" = NOSIGNAL ]; do
  DTRY=$((DTRY+1)); sudo rm -f /home/qa/altd.txt
  slowtxt "echo alpha beta"; sleep 1; for i in 1 2 3 4; do key left; done; alt d; sleep 1; slowtxt "> /home/qa/altd.txt"; sleep 1; key enter; sleep 3; dump dterm; shot dterm-altd
  ALTDTXT=$(sudo cat /home/qa/altd.txt 2>/dev/null | tr -d '\r\n')
  # A crash or a dead app during the row is the row's own failure, so it can never be excused as NO-SIGNAL.
  if ! alive; then DV=FAIL; ALTDTXT="$ALTDTXT (the app was not running when the row finished)"; break; fi
  if crashed "${ROWLOG:-}"; then DV=FAIL; ALTDTXT="$ALTDTXT (a crash is in logcat)"; break; fi
  if has 'working tree vs HEAD' dterm; then DV=FAIL
  elif [ "$ALTDTXT" = alpha ]; then DV=PASS
  elif [ "$ALTDTXT" = "alpha beta" ]; then DV=FAIL
  else DV=NOSIGNAL; fi
done
DDET="frame dterm-altd.png; attempts $DTRY; pane open: $(has 'working tree vs HEAD' dterm && echo yes || echo no); the file the shell wrote holds '$ALTDTXT' (expected 'alpha'); the same row passes on 80454ff, so the terminal already owned Alt+D before the focus guard: a guard, not proof of the guard"
case "$DV" in
  PASS) res DTERM "NO-CONTROL guard: Alt+D in the terminal is readline kill-word, the shell ran 'echo alpha' and no pane opened" 1 "$DDET" ;;
  FAIL) res DTERM "NO-CONTROL guard: Alt+D in the terminal is readline kill-word, the shell ran 'echo alpha' and no pane opened" 0 "$DDET" ;;
  *) echo "| DTERM | NO-CONTROL guard: Alt+D in the terminal is kill-word | NO-SIGNAL | the typed line did not reach the shell intact in $DTRY attempts, so the chord was not tested; $DDET |" >> "$OUT/results.md"; echo "DTERM NO-SIGNAL" ; row_window_close ;;
esac
line exit; sleep 2
palcmd "Terminal: Close Terminal"; sleep 2
tapt foc '^Welcome$' || adb shell input tap 400 500; sleep 2

# Open a file of the demo repo through the Remote palette (Ctrl+Shift+R): type the name, Enter opens it.
CDONE=0
diffopen() { # frame -> opens the pane with Alt+D (Alt+G is already Remote: Search in Files (grep))
  alt d; sleep 6; dump "$1"; shot "$1"
}

# 0. the frames are landscape (the display is 1604x720, so width > height)
shot boot0
W=$(python3 -c "import struct;d=open('$OUT/boot0.png','rb').read(33);print(struct.unpack('>I',d[16:20])[0])")
H=$(python3 -c "import struct;d=open('$OUT/boot0.png','rb').read(33);print(struct.unpack('>I',d[20:24])[0])")
res DIMS "the frames are landscape (width > height)" $([ "$W" -gt "$H" ] && echo 1 || echo 0) "frame ${W}x${H}"

# 1. the palette entry, then Alt+G opening the pane, then Esc closing it
cshift p; sleep 1; txt "Diff View"; sleep 2; dump p0; shot d00-palette
res D00 "the palette lists the diff view command and shows the key it really has (Alt+D)" $(has 'Git: Diff View' p0 && has 'Alt+D' p0 && echo 1 || echo 0) "frame d00-palette.png; entry in the list: $(has 'Git: Diff View' p0 && echo yes || echo no); Alt+D on the row: $(has 'Alt+D' p0 && echo yes || echo no)"
key esc; sleep 2; dump p1; shot d01-palette-closed
res D01 "Esc closes the palette again" $(has 'Git: Diff View' p1 && echo 0 || echo 1) "frame d01-palette-closed.png"

# 2. a modified file: additions, deletions and context, opened with Alt+G
openfile mod.txt; diffopen d02-mod
res D02 "Alt+D opens the pane on a modified file: header, +/- rows, line numbers" $(has 'working tree vs HEAD' d02-mod && has 'added' d02-mod && has 'text="TWO"' d02-mod && echo 1 || echo 0) "$(grep -o 'mod.txt[^"]*working tree[^"]*' "$OUT/d02-mod.xml" | head -1)"
key esc; sleep 2; dump d03; shot d03-closed
res D03 "Esc closes the pane" $(has 'working tree vs HEAD' d03 && echo 0 || echo 1) "frame d03-closed.png (no pane header)"
# Alt+D with the menu bar open: the menu owns the keys, so no pane may open behind it.
markl; alt f; sleep 2; dump dmenu0
MOPEN=no; logwait_new "menu-row-open group=" 10 && MOPEN=yes
alt d; sleep 2; dump dmenu; shot dmenu-altd
DOK2=1; [ "$MOPEN" = yes ] || DOK2=0; has 'working tree vs HEAD' dmenu && DOK2=0
res DMENU "NO-CONTROL guard: Alt+D with the menu open does not open the pane behind it" $DOK2 "frame dmenu-altd.png; menu opened: $MOPEN; pane open: $(has 'working tree vs HEAD' dmenu && echo yes || echo no); the same row passes on 80454ff, so it is a guard, not proof of the focus guard"
key esc; sleep 1

# 3. a file whose last line has no newline: git's note
openfile nonl.txt; diffopen d04-nonl
res D04 "no final newline: the note row shows" $(has 'No newline at end of file' d04-nonl && echo 1 || echo 0) "frame d04-nonl.png"
key esc; sleep 2
# Row height: at font scale 1.3 and 1.5 the row has to grow with the text, so fewer rows fit the same screen. A row
# height in fixed dp fits the same number at every scale (that was the defect) and clips the descenders. The pane
# stays open across the change (the manifest handles fontScale), so nothing has to be typed into a palette.
# The dump can hold one text node with the whole file next to the real row nodes (that inflated DPAGE's window to 73),
# so every row measurement uses uirows(): only nodes whose text is one row ("line N..." or "page N..."), with no
# embedded newline and a row-sized height. Modes: count | nums (top last count) | fit (exit 0 whole and filled).
# THE TWO VALUES THIS HEREDOC READS ARE PASSED IN, NOT INHERITED. Both were read with os.environ.get inside the python
# block, where unassigned_reads_check cannot see them: its subject is a shell read of a shell variable, and there is none
# on the line. They are set and exported by this script itself (:10 KP_PKG, :122 KP_DENSITY), so the read always found
# them - which is exactly why nothing noticed the check had no sight of them. The `:-` defaults keep the value
# os.environ.get used to supply, and they belong here rather than in the python: an exported empty string is not an unset
# one, and a bare $KP_DENSITY would hand the heredoc "" where it used to get 280.
uirows() { KP_DENSITY="${KP_DENSITY:-280}" KP_PKG="${KP_PKG:-app.keyport.ide}" python3 - "$1" "$2" <<'PYR'
import re,sys,html
x=open(sys.argv[1],errors='ignore').read(); mode=sys.argv[2]
nodes=[]
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    p=re.search(r'package="([^"]*)"',n)
    if b: nodes.append((html.unescape(t.group(1)) if t else '',)+tuple(map(int,b.groups()))+(p.group(1) if p else '',))
W=max([n[3] for n in nodes] or [0])
import os
# The footer Text sits inside padding(8.dp) in a background box that starts where the list ends. uiautomator reports
# the Text, not the box, so the box top is the Text top minus that padding (8 dp = 8 x density / 160 px, 14 px at 280).
# Likewise the row Text can be shorter than its row box, centred in it. Measured on the device log: list 70+538, 83+512,
# 91+496 against footer boxes at 607/594/586, i.e. the padding, not list space, was what read as waste.
PAD=8.0*float(os.environ.get('KP_DENSITY','280'))/160.0
rows=[n for n in nodes if re.fullmatch(r'(?:line|page) \d+(?: [^\n]*)?',n[0]) and 0<(n[4]-n[2])<=150]
rows.sort(key=lambda n:n[2])
if mode=='count': print(len(rows)); sys.exit(0)
if mode=='texts':
    for n in rows: print(n[0])
    sys.exit(0)
if mode=='nums':
    nn=[int(re.match(r'(?:line|page) (\d+)',n[0]).group(1)) for n in rows]
    print((nn[0],nn[-1],len(nn)) if nn else (0,0,0)); sys.exit(0)
if mode=='geom':
    f0=[n for n in nodes if 'Esc close' in n[0]]
    h0=[n for n in nodes if 'working tree vs HEAD' in n[0]]
    if len(rows)<4 or not f0 or not h0: print('0 0 0 0 0 0 0 0'); sys.exit(1)
    f0=f0[0]; h0=h0[0]
    fc=[n for n in nodes if n[2]<=f0[2] and n[4]>=f0[4] and (n[4]-n[2])<=220 and (n[3]-n[1])>=0.8*W and (n[2]<f0[2] or n[4]>f0[4])]
    hc=[n for n in nodes if n[2]<=h0[2] and n[4]>=h0[4] and (n[4]-n[2])<=220 and (n[3]-n[1])>=0.8*W]
    ft=min([n[2] for n in fc] or [f0[2]]); hb=max([n[4] for n in hc] or [h0[4]])
    P=(rows[-1][2]-rows[0][2])/(len(rows)-1); L=ft-rows[0][2]
    hh=sorted(n[4]-n[2] for n in rows)[len(rows)//2]
    btop=rows[0][2]-max(0.0,P-hh)/2.0
    fbox=ft-(PAD if not fc else 0)
    # The app's own content box: the smallest full-width node of this package that holds the header text. Its top
    # is where the content starts and its bottom is where it ends, so a window inset or a navigation-mode change
    # moves the two edges together and both stay usable as anchors. The window node above it (the DecorView) also
    # spans the header but is bigger than the content, and its bottom is the screen, not the app, so it is not used.
    wide=[n for n in nodes if n[5]==os.environ.get('KP_PKG','app.keyport.ide') and (n[3]-n[1])>=0.99*W
          and n[2]<=h0[2] and n[4]>=h0[4]]
    rt=min([n[2] for n in wide] or [0]); rb=min([n[4] for n in wide] or [rt])
    print('%d %d %d %.1f %d %d %d %d' % (hb,ft,L,P,len(rows),round(fbox-btop),rt,rb)); sys.exit(0)
f=[n for n in nodes if 'Esc close' in n[0]]
if len(rows)<4 or not f:
    print('rows %d, footer %s: not enough to compare' % (len(rows),bool(f))); sys.exit(1)
f=f[0]
# the footer container: the widest short node that holds the footer text; its top is where the list must end.
# The text node alone starts below the container top (padding), which overstated the waste.
cont=[n for n in nodes if n[2]<=f[2] and n[4]>=f[4] and (n[4]-n[2])<=220 and (n[3]-n[1])>=0.8*W and (n[2]<f[2] or n[4]>f[4])]
ftop=min([n[2] for n in cont] or [f[2]]); src='container' if cont else 'text node (container not in the dump)'
pitch=(rows[-1][2]-rows[0][2])/(len(rows)-1)
tol=max(2.0,0.03*pitch)
# The row nodes are the text nodes, whose height is the text line box (16.sp), not the row box (the pitch), so
# a row is short when it is clearly shorter than the other rows, not than the pitch. A row cut by the footer or the
# list edge reports a clipped box and is caught here; the container-based under and waste checks below catch a row
# box that crosses the list bottom.
hs=sorted(n[4]-n[2] for n in rows); med=hs[len(hs)//2]
short=[(i+1,n[4]-n[2]) for i,n in enumerate(rows) if (n[4]-n[2])<med-tol]
# Known blind spot, not a bug: the node is the text box, whose bottom sits about 3 px above the row box bottom, so a row
# box crossing the list bottom by 1-3 px is not seen here. Negative waste (n x pitch > L) covers that case.
under=rows[-1][4]>ftop+1
hh=sorted(n[4]-n[2] for n in rows)[len(rows)//2]
btop=rows[0][2]-max(0.0,pitch-hh)/2.0
fbox=ftop-(PAD if not cont else 0)
under=under or (btop+len(rows)*pitch>fbox+1)
waste=fbox-btop-len(rows)*pitch
ok=(not short) and (not under) and 0<=waste<pitch
print('rows %d, pitch %.1fpx, last row bottom %d vs footer box top %d (%s, node top %d), list %d, waste %.1fpx, short %s'
      % (len(rows),pitch,rows[-1][4],fbox,src,ftop,round(fbox-btop),waste,short if short else 'none'))
sys.exit(0 if ok else 2)
PYR
}
nrows() { uirows "$OUT/$1.xml" count; }
fitrows() { uirows "$OUT/$1.xml" fit; }
# What the app was running at each capture, so a row-height claim can be checked against real density and scale.
# sp->px is not linear on Android 14+ (nonlinear font scaling), so floor(18.sp) at 1.3 or 1.5 must be read from the
# dump pitch, not computed from the scale. INFO rows are never PASS.
envinfo() { local ev; ev="sdk $(adb shell getprop ro.build.version.sdk | tr -d '\r'), font_scale $(adb shell settings get system font_scale | tr -d '\r'), $(uirows "$OUT/$2.xml" geom | tr -d '\r' | sed 's/^/header_bottom footer_top L pitch n: /')"
  echo "| ENV-$1 | density $(adb shell wm density | tr -d '\r' | tr '\n' ' ')| INFO | $(cell "$ev") |" >> "$OUT/results.md"; row_window_close; }
openfile scroll.txt; diffopen rh10-rows
envinfo 1.0 rh10-rows
N10=$(nrows rh10-rows)
# fitrows() is the uirows fit mode above (rows from real row nodes, footer container, short-row tolerance).
F10=$(fitrows rh10-rows); R10=$?
adb shell settings put system font_scale 1.3; sleep 4; dump rh13-rows; shot rh13-rows
envinfo 1.3 rh13-rows
N13=$(nrows rh13-rows)
F13=$(fitrows rh13-rows); R13=$?
adb shell settings put system font_scale 1.5; sleep 4; dump rh15-rows; shot rh15-rows
envinfo 1.5 rh15-rows
N15=$(nrows rh15-rows)
F15=$(fitrows rh15-rows); R15=$?
DOK=1; for r in "$R10" "$R13" "$R15"; do [ "$r" = 0 ] || DOK=0; done
res ROWHEIGHT "font scale 1.3 and 1.5 fit fewer rows than 1.0, because the row grows with the text" $([ "$N13" -lt "$N10" ] && [ "$N15" -lt "$N13" ] && has 'working tree vs HEAD' rh10-rows && has 'working tree vs HEAD' rh15-rows && echo 1 || echo 0) "frames rh10-rows.png, rh13-rows.png and rh15-rows.png; rows at scale 1.0: $N10, at 1.3: $N13, at 1.5: $N15"
res DFIT "at font scale 1.0, 1.3 and 1.5 every row the pane draws is whole, the last row ends above the footer, and the window fills the list" $DOK "1.0: $F10 | 1.3: $F13 | 1.5: $F15"
# DLAND: landscape is unchanged where it is a claim about the layout, and the row count is a consequence of the geometry.
# The count may drop from ce92f5d's 18 to 17 at 1.0, because 18 was the row the footer cut (DFIT failed on it), so it is
# not compared with a number. At 1.0, 1.3 and 1.5 the drawn rows n must equal floor(L / P), with L the list height
# (footer container top minus the first row top) and P the row pitch, both read from the dump. The chrome at 1.0
# is compared with tools/qa/diff_land_baseline.txt, three integers "header_bottom footer_top list_height" read from
# a dump of the red build: header_bottom is read as an offset from the app's content top and footer_top as a
# distance up from the app's content bottom, so a window inset cannot move either; list_height is not compared.
# Without that file the row is MANUAL.
geomline() { local g; g=$(uirows "$OUT/$1.xml" geom) || { echo "0 0 0 0 0 0 0 0"; return; }; echo "$g"; }
read HB10 FT10 L10 P10 G10 LB10 CT10 RB10 <<<"$(geomline rh10-rows)"
read HB13 FT13 L13 P13 G13 LB13 CT13 RB13 <<<"$(geomline rh13-rows)"
read HB15 FT15 L15 P15 G15 LB15 CT15 RB15 <<<"$(geomline rh15-rows)"
fl() { python3 -c "import math,sys; L,P,n=float(sys.argv[1]),float(sys.argv[2]),int(sys.argv[3]); print(1 if P>0 and n==math.floor((L+0.5)/P) else 0)" "$1" "$2" "$3"; }
# n is checked against the list box (footer box top minus row box top), not the footer text node.
GOK=1; for t in "$LB10 $P10 $G10" "$LB13 $P13 $G13" "$LB15 $P15 $G15"; do [ "$(fl $t)" = 1 ] || GOK=0; done
GEOMTXT="1.0: list=$LB10 P=$P10 n=$G10 floor=$(python3 -c "import math;print(math.floor(($LB10+0.5)/$P10) if $P10>0 else 0)") | 1.3: list=$LB13 P=$P13 n=$G13 | 1.5: list=$LB15 P=$P15 n=$G15 | (node-based L $L10 / $L13 / $L15 informational, not compared) | header bottom $HB10, footer top $FT10"
BASEF=tools/qa/diff_land_baseline.txt
SYSB=$(grep -ao 'com.android.systemui' "$OUT/rh10-rows.xml" 2>/dev/null | wc -l)
if [ -f "$BASEF" ]; then
  read BHB BFT BL <<<"$(cat $BASEF)"
  # The chrome claim is two differences that survive a window inset. A status bar or a cutout pushes the app's
  # content top down and every header y with it, while the footer stays anchored to the content bottom, so the
  # header is measured from the content top and the footer up from the content bottom. The list height is not
  # compared with the baseline: it genuinely shrinks by the inset, and the geometry it used to cover is the
  # n == floor(L / P) check above, which moves both terms together. Both content edges are in the cell, so a
  # capture that still carries an inset is visible rather than silent.
  HBR=$((HB10 - CT10)); BOTR=$((RB10 - FT10)); BOTB=$((RB10 - BFT))
  CHROME=$(python3 -c "import sys; hbr,bhb,br,bb=map(int,sys.argv[1:]); print(1 if abs(hbr-bhb)<=2 and abs(br-bb)<=2 else 0)" "$HBR" "$BHB" "$BOTR" "$BOTB")
  # A dump with no full-width content node reports 0 for both content edges, which would make both footer terms
  # 0 - 622 and pass the footer half for no reason. Say so in the cell and fail the row.
  CTNOTE=""
  if [ "$RB10" -le 0 ]; then CHROME=0; CTNOTE="; content box not found in the dump, so the chrome comparison cannot run"; fi
  res DLAND "landscape chrome is unchanged against the baseline dump, measured from the app's own content edges (header bottom from the content top, footer top up from the content bottom, both within 2 px) and at 1.0, 1.3 and 1.5 the drawn rows n == floor(L / P); the list height is not compared because it shrinks with any top inset" $([ "$CHROME" = 1 ] && [ "$GOK" = 1 ] && has 'Esc close' rh10-rows && has 'Ctrl+R refresh' rh10-rows && echo 1 || echo 0) "header bottom $HBR from the content top (absolute $HB10, content top $CT10, content bottom $RB10) vs baseline $BHB; footer top $BOTR up from the content bottom vs baseline $BOTB; list $L10 not compared; status bar pinned hidden: $PINOK ($PIN), systemui nodes in the dump: $SYSB$CTNOTE; $GEOMTXT"
else
  echo "| DLAND | landscape chrome unchanged against a baseline dump, measured from the app's own content edges, and n == floor(L / P) at 1.0, 1.3 and 1.5 | MANUAL | $(cell "no tools/qa/diff_land_baseline.txt, so the chrome comparison did not run; geometry: $([ "$GOK" = 1 ] && echo ok || echo WRONG); $GEOMTXT") |" >> "$OUT/results.md"; echo "DLAND MANUAL no baseline"; row_window_close
fi
key esc; sleep 1
adb shell settings put system font_scale 1.0; sleep 4
openfile nonl.txt; diffopen d04-fs13-base
adb shell settings put system font_scale 1.3; sleep 4; dump d04-fs13; shot d04-fs13
res DFS13B "font scale 1.3: the no-newline note still shows" $(has 'No newline at end of file' d04-fs13 && echo 1 || echo 0) "frame d04-fs13.png"
key esc; sleep 1
adb shell settings put system font_scale 1.0; sleep 4
openfile mod.txt; diffopen d02-fs13-base
adb shell settings put system font_scale 1.3; sleep 4; dump d02-fs13; shot d02-fs13
res DFS13A "font scale 1.3: the modified file's rows are still drawn" $(has 'working tree vs HEAD' d02-fs13 && echo 1 || echo 0) "frame d02-fs13.png"
key esc; sleep 1
adb shell settings put system font_scale 1.0; sleep 4

# 4. a file git still calls binary: the note instead of lines
openfile bin.dat; diffopen d05-bin
res D05 "binary diff: the pane says so instead of drawing lines" $(has 'Binary file' d05-bin && echo 1 || echo 0) "frame d05-bin.png"
key esc; sleep 2

# 5. a very long line: how clipping reads
openfile long.txt; diffopen d06-long
res D06 "one 400 character line: clipping" $(has 'working tree vs HEAD' d06-long && grep -q 'xxxxxxxxxxxxxxxxxxxx' "$OUT/d06-long.xml" && echo 1 || echo 0) "frame d06-long.png; the long row is in the dump: $(grep -c 'xxxxxxxxxxxxxxxxxxxx' "$OUT/d06-long.xml")"
# the rest of a clipped line is reachable: l pans right, h comes back, and the pane stays open
for i in 1 2 3 4 5 6; do key l; done; sleep 1; dump d06b; shot d06b-pan
res D06P "l pans a long line, and the pane stays open" $(has 'working tree vs HEAD' d06b && echo 1 || echo 0) "frame d06b-pan.png"
for i in 1 2 3 4 5 6; do key h; done; sleep 1
key esc; sleep 2

# 6. scrolling with j/k, then n/N between changes (compared on the row text, not on pixels: the clock moves)
rows() { grep -o 'text="line [0-9][^"]*"' "$OUT/$1.xml" | sort | tr '\n' ' '; }
openfile scroll.txt; diffopen d07-scroll-top
for i in 1 2 3 4 5 6 7 8; do key j; done; sleep 1; dump d08; shot d08-scroll-jk
res D08 "j scrolls the pane (the visible rows change, the pane stays open)" $([ "$(rows d07-scroll-top)" != "$(rows d08)" ] && has 'working tree vs HEAD' d08 && echo 1 || echo 0) "frame d08-scroll-jk.png; rows changed: $([ "$(rows d07-scroll-top)" != "$(rows d08)" ] && echo yes || echo no)"
for i in 1 2 3 4 5 6 7 8; do key k; done; sleep 1; dump d09; shot d09-scroll-back
res D09 "k scrolls back to the top (the first frame's rows are back)" $([ "$(rows d07-scroll-top)" = "$(rows d09)" ] && echo 1 || echo 0) "frame d09-scroll-back.png"
key n; sleep 2; dump d10; shot d10-next
res D10 "n jumps to the first change and the new n/N counter in the footer reads 1/20" $(has 'change 1/' d10 && has 'working tree vs HEAD' d10 && echo 1 || echo 0) "frame d10-next.png; footer: $(grep -o 'change [0-9]*/[0-9]*' "$OUT/d10.xml" | head -1)"
key n; sleep 2; dump d11; shot d11-next2
res D11 "a second n moves to the second change and the n/N counter reads 2/20" $(has 'change 2/' d11 && echo 1 || echo 0) "frame d11-next2.png; footer: $(grep -o 'change [0-9]*/[0-9]*' "$OUT/d11.xml" | head -1)"
adb shell input keycombination $SHIFT ${K[n]}; sleep 2; dump d13; shot d13-prev
res D13 "N goes back one change: the n/N counter reads 1/20 again and the rows are d10's, not d11's" $(has 'change 1/' d13 && has 'working tree vs HEAD' d13 && [ "$(rows d13)" = "$(rows d10)" ] && [ "$(rows d13)" != "$(rows d11)" ] && echo 1 || echo 0) "frame d13-prev.png; footer: $(grep -o 'change [0-9]*/[0-9]*' "$OUT/d13.xml" | head -1); rows back to d10: $([ "$(rows d13)" = "$(rows d10)" ] && echo yes || echo no); differs from d11: $([ "$(rows d13)" != "$(rows d11)" ] && echo yes || echo no)"
# DJSTEP: a change jump is not a scroll, so n may leave top above the last full window. The next j must still step
# down by exactly one row, not clamp back up to the last window. Compared on the first row number from real row nodes.
# Fixture: walk n to the LAST change (the footer counter reads N/N), so the jump lands near the end of the file and
# leaves top beyond the last full window. From change 2/20 near the top the clamp has nothing to do and the row cannot fail.
for i in $(seq 1 30); do key n; sleep 1; dump dj0; grep -o 'change [0-9]*/[0-9]*' "$OUT/dj0.xml" | head -1 | awk -F'[ /]' '{exit !($2==$3)}' && break; done
shot dj0-jump
key j; sleep 1; dump dj1; shot dj1-step
# Compared on row TEXT, not on the first row's line number: a diff shows a removed row and an added row with the same
# line number, so the number can read 6 then 6 although the window moved one row. After one j, dj1 must be dj0 shifted
# up by one row: dj1[0] == dj0[1], every row of dj1 equals the dj0 row one place later, and dj1[0] != dj0[0].
# A j that does not move gives dj1 == dj0, a clamp back up gives a different first row; both fail.
uirows "$OUT/dj0.xml" texts > "$OUT/dj0.rows" 2>/dev/null; uirows "$OUT/dj1.xml" texts > "$OUT/dj1.rows" 2>/dev/null
JV=$(python3 - "$OUT/dj0.rows" "$OUT/dj1.rows" <<'PYJ'
import sys
a=open(sys.argv[1]).read().split('\n'); b=open(sys.argv[2]).read().split('\n')
a=[x for x in a if x]; b=[x for x in b if x]
if len(a)<4 or len(b)<3: print('0 too few rows (%d, %d)'%(len(a),len(b))); sys.exit(0)
if b==a: print('0 no movement, same %d rows'%len(a)); sys.exit(0)
if b[0]==a[0]: print('0 first row unchanged'); sys.exit(0)
ok=all(b[i]==a[i+1] for i in range(len(b)) if i+1<len(a)) and b[0]==a[1]
print('%d %s'%(1 if ok else 0, 'shifted by one row' if ok else 'not a one-row shift: first row before [%s] after [%s]'%(a[0][:30],b[0][:30])))
PYJ
)
DJFULL=$(uirows "$OUT/d10.xml" count 2>/dev/null); DJN=$(grep -c . "$OUT/dj0.rows")
if [ "${DJN:-0}" -lt 4 ] || [ "${DJN:-0}" -ge "${DJFULL:-0}" ]; then
  # Nothing was measured: either the jump left a full window (j has nothing to clamp) or fewer than 4 rows (the last change
  # sits on the last line, so the jump parks on a window too short to compare). A guard with no red control, never PASS and
  # never FAIL; j after a change jump is covered by the device walk. Verified on 5ca8bff and 289c1ea: 2 rows, identical.
  echo "| DJSTEP | j after a change jump steps one row | NO-SIGNAL | guard, no red control: the jump to the last change left $DJN rows of $DJFULL, too few or a full window, so the fixture cannot tell the builds apart; covered by the device walk only |" >> "$OUT/results.md"; echo "DJSTEP NO-SIGNAL"; row_window_close
else
res DJSTEP "after n jumps a change into the last window, one j moves the top down by exactly one row (never back up)" ${JV%% *} "frames dj0-jump.png, dj1-step.png; ${JV#* }; compared on row text; window $DJN of $DJFULL rows at the jump"
fi
ctrl r; sleep 5; dump d14; shot d14-refresh
res D14 "Ctrl+R re-reads HEAD without closing the pane" $(has 'working tree vs HEAD' d14 && echo 1 || echo 0) "frame d14-refresh.png"
key esc; sleep 2; dump d15; shot d15-closed
res D15 "Esc closes the pane and the editor is back" $(has 'working tree vs HEAD' d15 && echo 0 || echo 1) "frame d15-closed.png"

# Paging: PgDn steps by the visible rows minus the two lines of overlap the pager keeps (conventional, and older
# than this branch), and PgUp comes back to exactly the same top row. paging.txt is a new file of 60 unique lines,
# so the top row names its own index and the step is measured, not assumed.
adb shell settings put system font_scale 1.3; sleep 3
openfile paging.txt; diffopen pg0
read PTOP0 PBOT0 PN <<<"$(uirows "$OUT/pg0.xml" nums | tr -d '(),')"
adb shell input keyevent 93; sleep 2; dump pg1; shot pg-page-down
read PTOP1 PBOT1 PN1 <<<"$(uirows "$OUT/pg1.xml" nums | tr -d '(),')"
adb shell input keyevent 92; sleep 2; dump pg2; shot pg-page-up
read PTOP2 PBOT2 PN2 <<<"$(uirows "$OUT/pg2.xml" nums | tr -d '(),')"
STEP=$((PTOP1 - PTOP0))
# Both whole windows must be as big as the first one, so a short window cannot make the step look right.
DOK=1; [ "$PN" -ge 4 ] || DOK=0; [ "$STEP" = "$((PN - 2))" ] || DOK=0; [ "$PTOP2" = "$PTOP0" ] || DOK=0; [ "$PN1" = "$PN" ] || DOK=0
res DPAGE "PgDn steps by the visible rows minus the two lines of overlap, and PgUp returns to the same top row" $DOK "window $PN rows at 1.3 (counted from row nodes only); top page $PTOP0 -> $PTOP1 -> $PTOP2; step $STEP (window - 2); window after PgDn $PN1"
adb shell input keyevent 123; sleep 2; dump pg-end; shot pg-end
read ETOP ELAST EN <<<"$(uirows "$OUT/pg-end.xml" nums | tr -d '(),')"
FE=$(fitrows pg-end); RE=$?
# The last screen must be filled: as many whole rows as the first page, page 060 on the last row, and less than one
# row of waste above the footer. "page 060 is drawn" alone also passed the build whose End left a two-row gap.
DOK=1; [ "$ELAST" = 60 ] || DOK=0; [ "$RE" = 0 ] || DOK=0; [ "$EN" = "$PN" ] || DOK=0
res DEND "End fills the last screen: as many whole rows as a full page, page 060 on the last row, less than one row of waste above the footer" $DOK "frame pg-end.png; rows $EN (full page $PN), top page $ETOP, last page $ELAST; $FE"
key esc; sleep 1
adb shell settings put system font_scale 1.0; sleep 4

# After the pane closes: typing still reaches the editor (the IME path), the terminal still opens, and the pane
# survives a rotation and a trip to the background without a crash.
openfile mod.txt; diffopen dstate-open; key esc; sleep 2
txt "zz9"; sleep 1; dump dstate-ime; shot dstate-ime
res DSTATE1 "typing reaches the editor after the pane closed" $(has 'zz9' dstate-ime && echo 1 || echo 0) "frame dstate-ime.png"
grave; sleep 2; dump dstate-term; shot dstate-term
res DSTATE2 "the terminal still opens after the pane closed" $(has 'Terminal 1/' dstate-term && echo 1 || echo 0) "frame dstate-term.png"
grave; sleep 1
openfile mod.txt; diffopen dstate-rot
adb shell wm size 720x1604; sleep 4; dump dstate-rot; shot dstate-rot
DROK=1; { has 'working tree vs HEAD' dstate-rot || has 'Ln [0-9]*, Col' dstate-rot; } || DROK=0
has 'working tree vs HEAD' dstate-rot && { has 'Esc close' dstate-rot || DROK=0; }
res DSTATE3 "a rotation with the pane open keeps it whole (header and footer drawn) or drops it cleanly, with no crash" $DROK "frame dstate-rot.png; pane: $(has 'working tree vs HEAD' dstate-rot && echo still-open || echo not-drawn); footer: $(has 'Esc close' dstate-rot && echo yes || echo no)"
adb shell wm size 1604x720; sleep 4
adb shell input keyevent 3; sleep 3; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 4; dump dstate-bg; shot dstate-bg
res DSTATE4 "the app comes back from the background with no crash" $( { has 'working tree vs HEAD' dstate-bg || has 'Ln [0-9]*, Col' dstate-bg; } && echo 1 || echo 0) "frame dstate-bg.png"

# keybindings.json: a user binding on alt+d has to win over the built-in git.diff, which is context-specific on the
# editor. On 80454ff the default won and the pane opened instead of the user's command.
printf '[{"key":"alt+d","command":"settings.open"}]\n' > /tmp/kb.json
adb push /tmp/kb.json /data/local/tmp/kb.json >/dev/null 2>&1
adb shell run-as $PKG cp /data/local/tmp/kb.json files/keybindings.json
fresh; CDONE=0
openfile mod.txt; alt d; sleep 5; dump kb; shot kb-altd
DOK=1; has 'working tree vs HEAD' kb && DOK=0; has 'settings.json' kb || DOK=0
# A PRODUCT FILENAME IS NOT A RUN ARTIFACT. The emitter requires every *.json/*.txt token in an evidence cell to be a
# file this run wrote (lib/row_cells.inc.sh:47-79), so naming settings.json there would refuse the row it belongs to
# on the next run - the defect that cost PTY12-SETTINGS a correct measurement. The product file stays named in the
# CLAIM, which is not evidence-checked, and the evidence says "the settings tab".
res KB "a user alt+d binding in keybindings.json wins over the built-in git.diff: the user command runs and no diff pane opens" $DOK "frame kb-altd.png; pane open: $(has 'working tree vs HEAD' kb && echo yes || echo no); the settings tab open: $(has 'settings.json' kb && echo yes || echo no)"
adb shell run-as $PKG rm -f files/keybindings.json
fresh

# Put the device back the way the pass found it: the pins above are global, and a later run on the same
# emulator should start from its own state rather than from this one.
if [ -n "$ORIG_POLICY" ] && [ "$ORIG_POLICY" != null ]; then adb shell settings put global policy_control "$ORIG_POLICY" >/dev/null 2>&1; else adb shell settings delete global policy_control >/dev/null 2>&1; fi
kill $LCPID 2>/dev/null
echo "frames: $(ls "$OUT"/*.png | wc -l)"

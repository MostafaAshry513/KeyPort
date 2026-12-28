#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort R12 remote language-server QA rows (adb on an emulator; the TypeScript server runs on the CI runner's
# throwaway sshd, a real Linux host with a real node + typescript-language-server - never the user's VPS).
# Usage: r12_rows.sh app-debug.apk outdir
# Each step asserts through the accessibility tree (uiautomator dump: tab titles, status bar "Ln x, Col y",
# toasts) and the server-side file over ssh, and fails if the app died or logcat shows a crash.
# The fixtures are rewritten on every run (RENAME and FORMAT mutate them), so the rows are re-runnable.
# Rows: R12PRE R12INSTALL R12-DIAG R12-HOVER R12-DEF R12-COMP R12-OUTLINE R12-RENAME R12-FORMAT (TypeScript), R12-GO-DIAG R12-GO-DEF (Go).
# R12-DIAG and R12-HOVER were measured in lsp_rows.sh until that script was deleted; both live here now, because
# they drive the same TypeScript server as R12-DEF and two drivers of one feature disagree later. Kotlin
# (kotlin-language-server) is not covered: see QA_MATRIX R12.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/welcome.sh"   # welcome_marker / close_welcome_tab
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/r12_hover_pred.sh"   # the R12-HOVER verdict, tested in r12_hover_selftest.sh
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it

# THE HELPERS THIS SCRIPT'S SSHKEY ROUTES NEED. lib/sshkey.inc.sh reads the terminal panel state through ensure_panel /
# ensure_hidden instead of pressing Ctrl+J and Ctrl+` blind, so the lib and the assertion have to be here, at top level,
# before the first device interaction. A missing include is exit 3, never a blind press.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # the one quote-aware node reader: text_attrs_tap, text_attrs_nodes
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
ashift(){ adb shell input keycombination $ALT $SHIFT ${K[$1]}; sleep 1; }   # Alt+Shift+F: Format Document
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res()/resm(): the row writers, one copy instead of a private copy per script
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
hovertext() { grep -o 'text="[^"]*(Esc closes)"' "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's/^text="//; s/ *(Esc closes)"$//'; }
pollhover() { for i in $(seq 1 20); do texts "$1" >/dev/null 2>&1; [ -n "$(hovertext "$1")" ] && return 0; sleep 1; done; return 1; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
# resn: a row whose subject was not in this run. MANUAL unless the app died, evidence prefixed NO-SIGNAL, so it is
# never a PASS and never a verdict on the feature. Four arguments like the r12 driver's own copy, since the caller
# passes the ok slot the way res does.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
tap_text() { # "x y" of the first node whose text/content-desc matches $2 (ERE) in dump $1; 1 when there is none
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  # THE READER IS THE LIBRARY'S. The copy here was `<node [^>]*>`, which stops at the first '>' inside an attribute - and a
  # terminal screen's content-desc holds shell redirects, so a node parsed as if it carried nothing. text_attrs_tap carries
  # the quote-aware match, compares the label unescaped the way the screen shows it, and answers what this did: the centre
  # of the first matching node, nothing and status 1 when no node matches.
  text_attrs_tap "$OUT/$1.xml" "$2"
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
# v4: the 30x1s wait used to fall through silently, so a leg could run against an app that never booted and the
# results said nothing about it. It returns 1 and records a BOOT FAIL now - the preview_scale.sh prerequisite rule.
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  local ok=1 secs=0
  for i in $(seq 1 30); do secs=$i; sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && { ok=0; break; }; grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { dismiss_anr anr; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done
  sleep 1
  # THE LINE THE BOOT VERDICT RESTS ON IS READ FROM THE ARTIFACT, not from the loop variable: a wait that broke on a
  # dump it then overwrote would be certifying a screen it no longer holds.
  BOOT_LINE=$(grep -oE 'Ln [0-9]+, Col [0-9]+' "$OUT/boot.xml" 2>/dev/null | head -1); BOOT_SECS=$secs
  # The app's first tab after a clean start is Welcome, not a file, and its own status line reads "Plain text
  # Ln 1, Col 1" - a true statement about that document, so the boot wait above cannot tell an editor from it.
  # Close it with the shared guard (tools/qa/lib/welcome.sh), which asserts exactly one thing: no Welcome tab.
  local wm wrc2
  wm=$(close_welcome_tab 3); wrc2=$?
  # 2 IS NOT "the tab is still there". The guard returns 2 when its own dump was never written, and `if ! wm=$(...)` read
  # that as a failure and wrote res ... 0 - "the Welcome tab is still present after Ctrl+W three times" - a FAIL about the
  # product from a screen nobody read. The abstention goes first; only a real 1 is the tab's verdict.
  if [ "$wrc2" = 2 ]; then
    resn WELCOME-TAB 'the app start document (the Welcome tab) closes and leaves no start-document marker on screen' 0 "close_welcome_tab could not read its own dump on any of three attempts ($wm), so whether the Welcome tab is still present is not measured"
    echo "r12: the Welcome guard could not read its dump - stopping the leg instead of blaming the property" >&2
    exit 2
  elif [ "$wrc2" != 0 ]; then
    res WELCOME-TAB 'the app start document (the Welcome tab) closes and leaves no start-document marker on screen' 0 "the Welcome tab is still present after Ctrl+W three times; matched: ${wm:-no marker}"
    echo "r12: the Welcome tab would not close - stopping the leg instead of blaming the next property" >&2
    exit 2
  fi
  key esc; sleep 1
  if [ "$ok" != 0 ]; then res BOOT 'app reached an editor status line within 30 s of start' 0 "no 'Ln N, Col' in $OUT/boot.xml; every row after this one ran against a boot that never completed"
    echo "r12: the app never reached an editor status line - stopping the leg instead of blaming the feature" >&2
    exit 2; fi
  # BOTH PRECONDITION ROWS ARE WRITTEN ONCE, ON THE FIRST LEG THAT CLEARS THEM. Until this block existed the two ids were
  # emitted from the failure branches alone - a FAIL and exit 2 each - so a run in which every leg booted and every Welcome
  # tab closed wrote neither, while ROW_INDEX declares both: the population gate then reds a job whose rows are all green
  # and blames a run that "stopped before them" when it never stopped (run 48359423868 is the same shape in tree_rows.sh).
  # Writing them on every call would put nine copies of each in results.md, so the flag keeps one row per id per run: the
  # first leg's reading is the one recorded, and a later leg that fails still writes its own FAIL from the branch above.
  if [ "${BOOT_ROWS:-0}" = 0 ]; then
    BOOT_ROWS=1
    local postmark wrc; postmark=$(welcome_marker post1); wrc=$?
    PREW=0; [ "$wrc" = 0 ] && PREW=1
    # A DUMP THAT WAS NEVER WRITTEN USED TO PASS THIS ROW. welcome_marker answered 1 for "no marker" and for "the dump
    # failed", so wrc=2 fell through the FAIL branch and the empty PREL fell through the status-line branch into the else
    # below, which wrote res ... 1 saying the dump "carries none of the three start-document markers". unread is its own
    # branch and it abstains, naming the file.
    PREL=$(grep -oE 'Ln [0-9]+, Col [0-9]+' "$OUT/post1.xml" 2>/dev/null | head -1)
    # THE MARKER IS THIS ROW'S CLAIM, AND ITS ABSENCE IS THE PROOF. What this row can prove is that the start document is
    # gone; whether the editor then holds a real document is a different claim, and this row never opens one. The two used
    # to be welded together, which is why the same row read PASS on one run and FAIL on the next with the app unchanged
    # (48363730508 'Ln 1, Col 1' vs 48372199307 'none'), and the fix for that was to read the missing status line as
    # NO-SIGNAL. That went one step too far: a fresh dump carrying none of the three markers proves the stated claim
    # whether or not a document is open, and a build that closes its last tab to a doc-less editor (F01-LASTTAB-REFUSE)
    # reaches this branch with the claim proven and was still reporting nothing. The editor's own state stays in the
    # evidence, and UX1-WELCOME-UNTITLED keeps the document claim on the product branch.
    if [ "$wrc" = 2 ]; then
      # ONE ROW PER ID, AND AN UNREAD DUMP WRITES THE ABSTENTION INSTEAD OF FALLING THROUGH. Before this branch the two
      # answers welcome_marker could give both meant "no marker", and the empty PREL sent the row to the else below, which
      # wrote res ... 1 - a PASS saying the dump carried none of the three markers.
      resn WELCOME-TAB 'the app start document (the Welcome tab) closes and leaves no start-document marker on screen' 0 "post1.xml, the dump taken after Ctrl+W, could not be read ($postmark), so whether the start document is gone is not measured"
    elif [ "$PREW" != 0 ]; then
      res WELCOME-TAB 'the app start document (the Welcome tab) closes and leaves no start-document marker on screen' 0 "close_welcome_tab closed it with Ctrl+W, but a fresh dump after it (post1.xml) still carries a start-document marker (marker now: ${postmark:-none})"
    elif [ -n "$PREL" ]; then
      res WELCOME-TAB 'the app start document (the Welcome tab) closes and leaves no start-document marker on screen' 1 "close_welcome_tab closed it with Ctrl+W; a fresh dump after it (post1.xml) carries no start-document marker (marker now: ${postmark:-none}) and its status line reads '$PREL'"
    else
      res WELCOME-TAB 'the app start document (the Welcome tab) closes and leaves no start-document marker on screen' 1 "close_welcome_tab closed it with Ctrl+W and a fresh dump after it (post1.xml) carries none of the three start-document markers (marker now: ${postmark:-none}); the editor holds no document and so has no status line, which is the tab-less state this build leaves and UX1-WELCOME-UNTITLED's claim, not this row's"
    fi
    res BOOT 'app reached an editor status line within 30 s of start' $([ -n "$BOOT_LINE" ] && echo 1 || echo 0) "the status line '${BOOT_LINE:-none}' was in boot.xml after ${BOOT_SECS:-?} s of the 30 s budget; this is the first leg of the run, later legs repeat the wait without writing another row"
  fi
  return $ok; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
# F-keys and Alt chords need focus == EDITOR. The old constant (400 600) was portrait-only and, with no tab
# open, landed in the welcome area: on the landscape 1604x720 emulator it is inside the tab strip. Take the point
# from the dump instead - below the menu row, centred between it and the "Ln N, Col N" status line.
wmw()     { adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1 | cut -dx -f1; }
edpoint() { # echoes "x y" inside the editor text area, or nothing when the dump carries no menu row
  texts edp >/dev/null 2>&1
  # With the Welcome tab active there is no editor point to compute, and the midpoint lands inside the start panel's
  # own shortcut list - that is how v5 tapped its way to focus=TERMINAL. Refuse instead of guessing.
  # Ask the shared guard, not a copy of one of its strings: welcome_marker writes edp.xml (the dump this function
  # reads) and matches all three markers, so edpoint and the guard cannot drift apart. While the start tab is up
  # there is no editor point to compute, and the midpoint lands inside the start panel's own shortcut list - that is
  # how v5 tapped its way to focus=TERMINAL.
  local wrc; welcome_marker edp >/dev/null; wrc=$?
  # 2 IS NOT "the start tab is gone". It means edp.xml was not written, so the editor point below would be computed from a
  # dump nobody read; the caller gets no point and is told why.
  [ "$wrc" = 2 ] && return 2
  [ "$wrc" = 0 ] && return 1
  local y
  # THE NODE LIST IS THE LIBRARY'S; THE QUESTION IS THIS ROW'S. The copy here read `<node [^>]*>`, so a node whose text held
  # a '>' - a status line, a menu item, anything - was cut before its bounds and the point fell back to a guess.
  text_attrs_nodes "$OUT/edp.xml" "$OUT/edp.nodes.txt"
  y=$(python3 - "$OUT/edp.nodes.txt" <<'PYX'
import re,sys
menub=[]; staty=None
for n in open(sys.argv[1],errors='ignore'):
    t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not (t and b): continue
    a=list(map(int,b.groups())); tt=t.group(1)
    if tt in ("File","Settings","Edit","Search","View","Go","Code","Run") and a[3] < 400: menub.append(a[3])
    if re.match(r'^Ln \d+, Col \d+', tt): staty=(a[1]+a[3])//2
if not menub: sys.exit(1)
top=max(menub)+140
bot=staty if (staty and staty > top+120) else top+300
print((top+bot)//2)
PYX
) || return 1
  [ -n "$y" ] || return 1
  echo "$(( $(wmw) / 2 )) $y"
}
tapup()   { local xy; xy=$(edpoint) || return 1; adb shell input tap $xy; sleep 2; }
# The dump cannot show focus: editorFocus/terminalFocus are keybinding when-contexts (MainActivity.kt:494), not
# dump text. The app logs every dpad key with focus=$focus (MainActivity.kt:1812), so one dpad key plus a logcat
# read is the app-derived proof - a row that cannot tell "focus in terminal" from "focus in editor" is a green
# that cannot go red.
dpadfocus() { local mark f; mark=$(wc -l < "$OUT/logcat-full.txt")
  adb shell input keyevent 20; sleep 1.2
  f=$(tail -n +$((mark+1)) "$OUT/logcat-full.txt" | grep -o 'dpad-key code=20 action=0 focus=[A-Z]*' | tail -1 | sed -E 's/.*focus=([A-Z]+)/\1/')
  echo "${f:-none}"; }
ensure_editor_focus() { local f; f=$(dpadfocus)
  if [ "$f" != EDITOR ]; then tapup && f=$(dpadfocus); fi
  FOCUS_SEEN=$f
  [ "$FOCUS_SEEN" = EDITOR ]; }
rights()  { for i in $(seq 1 $1); do adb shell input keyevent 22; sleep 0.15; done; }   # caret right, to reach an identifier mid-line
# toasts are Toast.LENGTH_SHORT (~2 s), so a single dump 6 s later never sees one. Poll the dump and keep the text.
toastpoll() { # $1 dump name, $2 ERE of the outcome; echoes 1 when seen within ~8 s. Read the text back from
  # $OUT/$1.xml: a value set inside a command substitution would not survive (msgof below does that read).
  local i line
  for i in 1 2 3 4 5 6; do
    texts "$1" >/dev/null 2>&1
    line=$(grep -oE "text=\"[^\"]*($2)[^\"]*\"" "$OUT/$1.xml" | head -1)
    if [ -n "$line" ]; then echo 1; return 0; fi
    sleep 0.4
  done
  echo 0
}
msgof() { grep -oE "text=\"[^\"]*($2)[^\"]*\"" "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's/^text="//;s/"$//'; }
# A system Toast is its own window and does NOT show up in the uiautomator dump (r12 v2 run 47227562493: the rename
# and the upload both happened, both toasts read empty). The dump-visible proof of the same two facts is the tab's
# dirty dot: it appears when the buffer changes and clears when the upload succeeds (MainActivity.kt:4104).
tabdirty() { # $1 dump name, $2 file name: 1 when THAT file's tab carries the dirty dot
  texts "$1" >/dev/null 2>&1; grep -cE "text=\"● [^\"]*$2\"" "$OUT/$1.xml"; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
tabtitle(){ texts "$1" >/dev/null 2>&1; grep -oE 'text="(● )?[^"]*\.(ts|py|js|go|kt)"' "$OUT/$1.xml" | sed 's/text="//;s/"$//;s/^● //' | tr '\n' ' '; }
# sharding: SHARD_ROWS lists the block tags this run executes (empty = every block, the serial default).
want() { [ -z "${SHARD_ROWS:-}" ] && return 0; case " $SHARD_ROWS " in *" $1 "*) return 0;; *) return 1;; esac; }
anywant() { local t; for t in $1; do want "$t" && return 0; done; return 1; }
TS_TAGS="R12PRE R12INSTALL R12-DIAG R12-HOVER R12-DEF R12-COMP R12-OUTLINE R12-RENAME R12-FORMAT"
GO_TAGS="R12-GO-DIAG R12-GO-DEF"

# rfile() and close_tab_except() live above the helpers-only return on purpose: the isolated Kotlin arm sources
# this file with R12_HELPERS_ONLY=1 and calls rfile_body()/rfile_open(), and a definition after the return is a command-not-found
# that the arm would have reported as the app failing to focus.
close_tab_except() { # $1 = the tab to keep; close the bootstrap untitled.txt tab so it stops polluting tabtitle
  texts tabx >/dev/null 2>&1
  local xy
  # A TAB'S LABEL IS ITS OWN text, so a node cut at a '>' inside it loses the bounds the close target comes from: the
  # library hands over whole nodes and this keeps only which one it closes.
  text_attrs_nodes "$OUT/tabx.xml" "$OUT/tabx.nodes.txt"
  xy=$(python3 - "$OUT/tabx.nodes.txt" "$1" <<'PYX'
import re,sys
keep=sys.argv[2]
for n in open(sys.argv[1],errors='ignore'):
    d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if d and b and d.group(1).startswith('Close tab') and keep not in d.group(1):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
) || return 0
  adb shell input tap $xy; sleep 2
}
# v10: Ctrl+N is not reachable from the terminal. v8's dump shows the state that broke it: after the SSH prereq the
# active tab is "Terminal 1/1  local" filling the editor area, so Ctrl+N went to the pty as readline next-line and no
# doc was created - ensure_editor_focus then tapped the midpoint of a terminal and read focus=TERMINAL, correctly.
# The palette opens from any focus (v8's logcat: focus=PALETTE, then TERMINAL), and "File: New File" is the same
# newDoc() that Ctrl+N runs (MainActivity.kt:293), so bootstrap the tab through the palette instead of a chord that
# the focused surface can eat.
# THE FOCUS ROW BELONGS TO THE ARM THAT NEEDED IT, AND IT IS WRITTEN WHERE THE ARM IS. Six arms in this file open a remote
# file through rfile_body(), and the Kotlin arm does the same from its own file. Keying the id on the file name wrote ONE id
# four times over c.ts and ONE id twice over main.go, so a focus failure in the rename arm was indistinguishable from the
# same failure in the outline arm, and the second reading overwrote the first.
#
# The body is shared; the row is not. Each arm writes its own `res` with its own literal id, because an id built from a
# variable is an id no reader in tools/qa can see - and an id nobody can see is what let four arms share one for months.
rfile_body() { # $1 = the arm's label, $2 = the file it opens. Sets RF_OK (1 = focus proved) and RF_SEEN.
  RF_OK=0; RF_SEEN=""
  palcmd "File: New File"; sleep 2
  ensure_editor_focus; local rc=$?
  RF_SEEN="${FOCUS_SEEN:-}"
  [ "$rc" = 0 ] && RF_OK=1
  return 0; }
rfile_open() { # $1 = the file to open over SFTP, once the arm has written its focus row
  cshift r; sleep 4; txt "$1"; sleep 1; key down; key enter; sleep 8
  close_tab_except "$1"
  return 0; }

# Shared helpers only, used by the isolated Kotlin red/green/control row.
[ "${R12_HELPERS_ONLY:-0}" = 1 ] && return 0

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; dismiss_anr anr0; adb shell input keyevent 3; sleep 2

SSHOK=1; TSBIN=""
if anywant "$TS_TAGS $GO_TAGS"; then
  # Fixtures on the runner. a.ts keeps the diagnostic (lsp_rows' R12-DIAG); c.ts is clean so DEF/OUTLINE/RENAME
  # are not polluted by it; f.ts is deliberately unformatted for R12-FORMAT; b.ts is the cross-file definition target.
  sudo -u qa bash -c 'printf "function mul(a: number, b: number) { return a * b; }\n" > /home/qa/b.ts
printf "// R12 fixture: cross-file definition, member completion, outline, single-file rename\nmul(2, 3);\nconst o = { alpha: 1, beta: 2 };\nfunction twice(x: number) { return x * 2; }\ntwice(3);\nconst p = mul(o.alpha, 2);\n" > /home/qa/c.ts
printf "function g() {\nreturn 1\n}\n" > /home/qa/f.ts
printf "module qa\n\ngo 1.21\n" > /home/qa/go.mod
printf "package main\n\nfunc main() {\n\tvar n int = \"x\"\n\ttotal := add(1, 2)\n\t_ = total\n\t_ = n\n}\n" > /home/qa/main.go
printf "package main\n\nfunc add(a, b int) int { return a + b }\n" > /home/qa/util.go'
  sudo chown qa:qa /home/qa/b.ts /home/qa/c.ts /home/qa/f.ts /home/qa/go.mod /home/qa/main.go /home/qa/util.go
  FX=$(ls -l /home/qa/b.ts /home/qa/c.ts /home/qa/f.ts 2>/dev/null | wc -l)
  GOFX=$(ls -l /home/qa/go.mod /home/qa/main.go /home/qa/util.go 2>/dev/null | wc -l)
  # Install for user qa under ~/.npm-global, which the app's ssh login PATH (RemoteLsp PATH_PREFIX) includes;
  # fall back to a system-wide install (/usr/local/bin is on that PATH too).
  sudo -u qa bash -lc 'npm config set prefix ~/.npm-global >/dev/null 2>&1; npm install -g typescript typescript-language-server' >$OUT/npm.log 2>&1 || sudo npm install -g typescript typescript-language-server >>$OUT/npm.log 2>&1
  TSBIN=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/go/bin:$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/.cargo/bin:/usr/local/go/bin:/usr/local/bin"; command -v typescript-language-server' 2>/dev/null)
  NODEV=$(sudo -u qa bash -lc 'node --version' 2>/dev/null)
  # Go leg: gopls installs with the toolchain ubuntu-latest already ships; ~/go/bin is on the app's PATH prefix.
  if anywant "$GO_TAGS"; then
    GOVER=$(sudo -u qa bash -lc 'go version' 2>/dev/null)
    sudo -u qa bash -lc 'cd /home/qa && go install golang.org/x/tools/gopls@latest' >$OUT/gopls.log 2>&1 || true
  fi
  GOBIN=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/go/bin:$HOME/.local/bin:$HOME/.npm-global/bin:/usr/local/go/bin:/usr/local/bin"; command -v gopls' 2>/dev/null)
  # SSH key: the app generates it, the runner authorizes it, a terminal SSH connect stores the profile SFTP reuses.
  fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
  shot r12-key
  if [ -n "$PUB" ]; then
    : # authorized_keys written and read back by sshkey_authorize
    LOGMARK=$(wc -l < "$OUT/logcat-full.txt")
    palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3; shot r12-ssh0
    for i in $(seq 1 30); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "KeyPort : ssh: shell open" && { SSHOK=0; break; }; sleep 1; done
    shot r12-ssh; line "exit"; sleep 2
  fi
  want R12PRE && res R12PRE "runner host: fixtures written ($FX of 3: b.ts c.ts f.ts), ssh key authorized, shell opens (prereq for every R12 row)" $([ "$SSHOK" = 0 ] && [ "$FX" = 3 ] && echo 1 || echo 0) "pub key found: $([ -n "$PUB" ] && echo yes || echo no); see r12-key.png r12-ssh.png"
  want R12INSTALL && res R12INSTALL "runner host has node ($NODEV) and typescript-language-server on the qa login PATH ($TSBIN)" $([ -n "$TSBIN" ] && echo 1 || echo 0) "npm.log tail: $(tail -2 $OUT/npm.log | tr '\n' '|')"
fi

# Open a remote file over SFTP: Ctrl+Shift+R lists the server folder, the typed name filters it, Down+Enter opens.
# v4: Ctrl+Shift+R is gated on focus == EDITOR (MainActivity.kt:1939), so bootstrap the tab with the ungated
# Ctrl+N (newDoc, MainActivity.kt:1953/:4259), move focus with a tap taken from the dump's own bounds, and prove
# it from the dpad-key line before pressing the chord. Returns nonzero and writes a FAIL row when the proof
# fails, instead of pressing into a leg that will fail for a reason the results cannot show.
if [ "$SSHOK" = 0 ] && [ -n "$TSBIN" ]; then

  # ===== R12-OUTLINE: documentSymbols from the server for c.ts. The palette is a Compose canvas: its rows show in
  # the frame but the uiautomator XML carries empty text nodes, so the proof is the JUMP - Enter on the selected
  # row must move the caret to that symbol's line. c.ts declares o on line 3, twice on 4, p on 6; the first row is
  # a line-3 symbol whichever of o/alpha/beta tsserver lists first. =====
  if want R12-OUTLINE; then
    fresh; rfile_body OUTLINE c.ts
    res RFILE-FOCUS-OUTLINE "editor focus before the gated Ctrl+Shift+R for c.ts (OUTLINE arm)" "$RF_OK" "focus=$RF_SEEN from the app's dpad-key line"
    [ "$RF_OK" = 1 ] || { echo "r12: no editor focus before Ctrl+Shift+R for c.ts (OUTLINE arm, focus=$RF_SEEN) - stopping the arm instead of blaming the feature" >&2; exit 2; }
    rfile_open c.ts; tapup; goto 6; sleep 1; LB0=$(stlnr r12-ol0)
    alt o; sleep 5; shot r12-outline
    adb shell input keyevent 66; sleep 2; shot r12-outline-jumped; LJ=$(stlnr r12-olj)
    res R12-OUTLINE "remote c.ts, caret parked at Ln $LB0 -> Alt+O lists the server's document symbols (r12-outline.png: the palette rows are the only text evidence) -> Enter on the selected row jumps the editor to that symbol (status '$LJ', expect Ln 3)" $([ "$LB0" = 6 ] && [ "$LJ" = 3 ] && echo 1 || echo 0) "see r12-outline.png r12-outline-jumped.png"
  fi

  # ===== R12-RENAME: F2 on twice(3) in c.ts, a symbol used only in that file (cross-file rename is refused by
  # design: 'Rename also touches ...; not applied'), then Save: the server file must hold the new name. =====
  if want R12-RENAME; then
    fresh; rfile_body RENAME c.ts
    res RFILE-FOCUS-RENAME "editor focus before the gated Ctrl+Shift+R for c.ts (RENAME arm)" "$RF_OK" "focus=$RF_SEEN from the app's dpad-key line"
    [ "$RF_OK" = 1 ] || { echo "r12: no editor focus before Ctrl+Shift+R for c.ts (RENAME arm, focus=$RF_SEEN) - stopping the arm instead of blaming the feature" >&2; exit 2; }
    rfile_open c.ts; tapup; goto 5; sleep 1
    adb shell input keyevent 132; sleep 2; txt "sum2"; key enter; sleep 3
    RN=$(toastpoll r12-ren 'Renamed \(|Rename not|Rename also touches|Failed: '); RM=$(msgof r12-ren 'Renamed \(|Rename not|Rename also touches|Failed: '); shot r12-rename
    DR=$(tabdirty r12-tabd c.ts)                     # expect >=1: the rename changed the buffer
    # a remote save can need a second Ctrl+S: the first one only arms the overwrite when the server mtime check failed
    ctrl s; sleep 2; D1=$(tabdirty r12-tabs c.ts); SM=$(msgof r12-tabs 'Uploaded|Upload failed|again to overwrite')
    if [ "$D1" -ge 1 ]; then TWICE=yes; ctrl s; sleep 3; D2=$(tabdirty r12-tabs2 c.ts); SM2=$(msgof r12-tabs2 'Uploaded|Upload failed|again to overwrite')
    else TWICE=no; D2=$D1; SM2=$SM; fi
    R_OLD=$(grep -c 'twice' /home/qa/c.ts 2>/dev/null || true); R_NEW=$(grep -c 'function sum2' /home/qa/c.ts 2>/dev/null || true)
    R_CALL=$(grep -c 'sum2(3)' /home/qa/c.ts 2>/dev/null || true)
    # THE THREE COUNTS DECIDE THIS ROW, SO THE FILE HAS TO HAVE BEEN READ. `grep -c` on a server file that is not there
    # writes nothing, and every test below defaults an empty count to the number that fails the row: a save that never
    # landed and a file this run never saw would print the same red. Measured on this tree 2026-12-25 (R_OLD, R_NEW).
    R12SRV=1; [ -f /home/qa/c.ts ] && [ -n "$R_OLD" ] && [ -n "$R_NEW" ] && [ -n "$R_CALL" ] || R12SRV=0
    if [ "$R12SRV" = 0 ]; then
      resn R12-RENAME "F2 on twice(3) in c.ts, rename to sum2: the server file holds the renamed function" 0 "the server file /home/qa/c.ts is not there to read, or the greps came back empty (old='$R_OLD' new='$R_NEW' call='$R_CALL'): the counts this row judges with are counts of nothing, so no verdict"
    else
    res R12-RENAME "F2 on twice(3) in c.ts, rename to sum2: the tab goes dirty (dirty tabs=$DR, expect >=1) -> Ctrl+S (second press=$TWICE, dirty after=$D2, expect 0): the file on the server holds function sum2 ($R_NEW) and sum2(3) ($R_CALL), no 'twice' left (count ${R_OLD:-?}). Toasts, evidence only: rename='$RM' (seen=$RN) save='$SM2'" $([ "${DR:-0}" -ge 1 ] && [ "${D2:-1}" = 0 ] && [ "${R_NEW:-0}" -ge 1 ] && [ "${R_CALL:-0}" -ge 1 ] && [ "${R_OLD:-1}" = 0 ] && echo 1 || echo 0) "see r12-rename.png; server tail: $(tail -3 /home/qa/c.ts | tr '\n' '|')"
    fi
  fi

  # ===== R12-DIAG and R12-HOVER: moved here from lsp_rows.sh, which is gone with its baseline line =====
  # The a.ts fixture carries the deliberate type error (const n: number = "x"), so the diagnostic row and the
  # hover row read the same open file. Both are guarded by want() so a sharded dispatch of one does not pay
  # for the other, and the file is opened once for whichever is asked for.
  if want R12-DIAG || want R12-HOVER; then
    fresh; cshift r; sleep 4; sleep 3; txt "a.ts"; sleep 1; key down; key enter; sleep 25; shot lsp-open
    if want R12-DIAG; then
      palcmd "View: Problems"; sleep 3; shot lsp-problems; texts lspx >/dev/null
      DG=$(grep -c -i 'not assignable\|Type .string' "$OUT/lspx.xml")
      res R12-DIAG "remote a.ts (const n: number = \"x\") opened over SFTP: the TypeScript server's diagnostic shows in the Problems list (matches $DG)" $([ "$DG" -ge 1 ] && echo 1 || echo 0) "see lsp-problems.png lsp-open.png"
      key escape; sleep 1
    fi
    if want R12-HOVER; then
      adb shell input tap 995 246; sleep 1; adb shell input tap 225 412; sleep 1; texts lsp-hover0 >/dev/null
      adb shell input keycombination $ALT 36; sleep 6; shot lsp-hover; pollhover lsp-hover
      HB=$(hovertext lsp-hover0); HA=$(hovertext lsp-hover)
      key escape; sleep 1; texts lsp-hover-esc >/dev/null; HE=$(hovertext lsp-hover-esc)
      # R12-HOVER measured instead of looked at. The panel is a Compose Text node (MainActivity:1315), so the
      # dump has it. What the dump cannot say is whether the text came from the server, so the predicate
      # rejects the four strings the app writes when there is nothing to show; the text itself goes in the
      # evidence for a human.
      res R12-HOVER "Alt+H on the identifier in a.ts shows the server's type info in the hover panel, and Esc closes it (panel text in the evidence; the predicate rejects Loading.../No info/Hover failed/failed to start and anything under 12 characters)" "$(r12hover_ok "$HB" "$HA" "$HE" && echo 1 || echo 0)" "hover panel: '${HA:-none}'; before Alt+H: '${HB:-none}'; after Esc: '${HE:-none}'; see lsp-hover.png lsp-hover0.xml lsp-hover-esc.xml"
    fi
  fi
  # ===== R12-DEF: F12 on mul(2, 3) in c.ts opens the OTHER server file b.ts at the definition =====
  if want R12-DEF; then
    fresh; rfile_body DEF c.ts
    res RFILE-FOCUS-DEF "editor focus before the gated Ctrl+Shift+R for c.ts (DEF arm)" "$RF_OK" "focus=$RF_SEEN from the app's dpad-key line"
    [ "$RF_OK" = 1 ] || { echo "r12: no editor focus before Ctrl+Shift+R for c.ts (DEF arm, focus=$RF_SEEN) - stopping the arm instead of blaming the feature" >&2; exit 2; }
    rfile_open c.ts; tapup; goto 2; sleep 1; adb shell input keyevent 142; sleep 8; shot r12-def      # F12 = keycode 142 (141 is F11)
    texts r12-def >/dev/null; DT=$(tabtitle r12-def); DL=$(stlnr r12-defl)
    DH=$(grep -cE 'text="(● )?b\.ts"' "$OUT/r12-def.xml")
    res R12-DEF "F12 on mul(2, 3) in c.ts opens b.ts (tabs: '$DT', b.ts tab=$DH) at the definition (status line '$DL', expect 1)" $([ "$DH" -ge 1 ] && [ "$DL" = 1 ] && echo 1 || echo 0) "see r12-def.png"
  fi

  # ===== R12-FORMAT: Alt+Shift+F on the unformatted f.ts, then Save: the server file is re-indented =====
  if want R12-FORMAT; then
    fresh; rfile_body FORMAT f.ts
    res RFILE-FOCUS-FORMAT "editor focus before the gated Ctrl+Shift+R for f.ts (FORMAT arm)" "$RF_OK" "focus=$RF_SEEN from the app's dpad-key line"
    [ "$RF_OK" = 1 ] || { echo "r12: no editor focus before Ctrl+Shift+R for f.ts (FORMAT arm, focus=$RF_SEEN) - stopping the arm instead of blaming the feature" >&2; exit 2; }
    rfile_open f.ts; tapup; shot r12-fmt-before; D0=$(tabdirty r12-fmt0 f.ts)
    ashift f; sleep 3
    FT=$(toastpoll r12-fmtx 'Formatted|Nothing to format|Format failed|Language features work'); FM=$(msgof r12-fmtx 'Formatted|Nothing to format|Format failed|Language features work'); shot r12-fmt
    DR=$(tabdirty r12-fmtd f.ts)                     # expect >=1: the format produced edits in the buffer
    ctrl s; sleep 2; D1=$(tabdirty r12-fmts f.ts); SM=$(msgof r12-fmts 'Uploaded|Upload failed|again to overwrite')
    if [ "$D1" -ge 1 ]; then TWICE=yes; ctrl s; sleep 3; D2=$(tabdirty r12-fmts2 f.ts); SM2=$(msgof r12-fmts2 'Uploaded|Upload failed|again to overwrite')
    else TWICE=no; D2=$D1; SM2=$SM; fi
    # ZERO TOASTS IS THE PASSING ANSWER, SO THE READ HAS TO BE PROVEN. This row asserts the formatter reported through the
    # buffer and raised no toast; a dumpsys that failed prints nothing, and "no toast" is exactly what nothing looks like -
    # the same shape as GAP-WELCOME-CLOSE, where the floor and the absence were read from different objects: F1 comes from
    # the server file and WINT from the device, so a written f.ts certified a dumpsys that never ran. The dump is kept as a
    # file and checked before its zero is believed.
    adb shell dumpsys window windows > "$OUT/r12-fmt-window.txt" 2>/dev/null || true
    WINT=$(grep -ci toast "$OUT/r12-fmt-window.txt" 2>/dev/null || true)
    WINTSEEN=1; [ -s "$OUT/r12-fmt-window.txt" ] || WINTSEEN=0
    # THE RUNNER'S COPY OF THE FIXTURE IS A READ, AND A FAILED ONE IS NOT "NO return LINES". `|| true` threw grep's
    # status away, so a file that was not there read as a buffer with no `return 1` in it - a fact about the buffer,
    # taken from a reader that never opened it.
    F1=0; F1_WHY=""
    _f1_rc=0; F1=$(grep -cE '^ +return 1' /home/qa/f.ts) || _f1_rc=$?
    if [ "$_f1_rc" -gt 1 ]; then
      F1=0; F1_WHY="counting the 'return 1' lines in /home/qa/f.ts failed (grep exit $_f1_rc), so a zero here would be the reader and not the buffer"
    fi
    if [ -n "$F1_WHY" ]; then
      resn R12-FORMAT "unformatted f.ts takes the formatter edits and the save keeps them" 0 "$F1_WHY"
    else
    res R12-FORMAT "unformatted f.ts (body at column 1, dirty tabs before=$D0) -> Alt+Shift+F: the buffer takes the edits (dirty tabs=$DR, expect >=1) -> Ctrl+S (second press=$TWICE, dirty after=$D2, expect 0): the server file indents the body (${F1:-0} indented line). Toasts, evidence only: format='$FM' (seen=$FT) save='$SM2'; toast windows in dumpsys=$WINT$([ "$WINTSEEN" = 0 ] && echo ' (the dumpsys was not read, so this is not a zero)')" $([ "${DR:-0}" -ge 1 ] && [ "${D2:-1}" = 0 ] && [ "${F1:-0}" -ge 1 ] && echo 1 || echo 0) "see r12-fmt-before.png r12-fmt.png; server: $(tr '\n' '|' < /home/qa/f.ts)"
    fi
  fi

  # ===== R12-COMP: member completion for a typed object comes from the server (the same probe accept_rows uses:
  # an Enter that commits keeps the line and moves the column; an Enter that inserts a newline is Ln+1, Col 1) =====
  if want R12-COMP; then
    fresh; rfile_body COMP c.ts
    res RFILE-FOCUS-COMP "editor focus before the gated Ctrl+Shift+R for c.ts (COMP arm)" "$RF_OK" "focus=$RF_SEEN from the app's dpad-key line"
    [ "$RF_OK" = 1 ] || { echo "r12: no editor focus before Ctrl+Shift+R for c.ts (COMP arm, focus=$RF_SEEN) - stopping the arm instead of blaming the feature" >&2; exit 2; }
    rfile_open c.ts; tapup
    # Prime the server: one throwaway o. on the last (empty) line, wait 5s for a cold tsserver, then delete it.
    adb shell input keycombination $CTRL 123; sleep 1; key enter; key o; adb shell input keyevent 56; sleep 5
    adb shell input keyevent 67; sleep 0.4; adb shell input keyevent 67; sleep 1
    adb shell input keycombination $CTRL 123; sleep 1; key enter; key o; adb shell input keyevent 56; key a; key l; sleep 4
    shot r12-comp-before; LB=$(stlnr r12-cb)
    adb shell input keyevent 66; sleep 1.5; shot r12-comp-after; LA=$(status r12-ca)
    res R12-COMP "c.ts, new line, 'o.al' -> popup from the server (r12-comp-before.png) -> Enter commits alpha (status '$LA', expect Ln $LB, Col 8; a plain newline would be Ln $((LB+1)), Col 1)" $(echo "$LA" | grep -q "Ln $LB, Col 8" && echo 1 || echo 0) "see r12-comp-before.png r12-comp-after.png"
  fi
else
  for t in R12-DIAG R12-HOVER R12-DEF R12-COMP R12-OUTLINE R12-RENAME R12-FORMAT; do want $t && res $t "needs ssh + typescript-language-server (prereq failed)" 0 "R12PRE/R12INSTALL failed"; done
fi
# ===== Go leg: the same runner host, gopls instead of typescript-language-server (RemoteLsp.kt:19-20) =====
if [ "$SSHOK" = 0 ] && [ -n "$GOBIN" ]; then
  # R12-GO-DIAG: gopls starts over SSH, didOpen syncs, the deliberate type error lands in Problems.
  if want R12-GO-DIAG; then
    fresh; rfile_body GO-DIAG main.go
    res RFILE-FOCUS-GO-DIAG "editor focus before the gated Ctrl+Shift+R for main.go (GO-DIAG arm)" "$RF_OK" "focus=$RF_SEEN from the app's dpad-key line"
    [ "$RF_OK" = 1 ] || { echo "r12: no editor focus before Ctrl+Shift+R for main.go (GO-DIAG arm, focus=$RF_SEEN) - stopping the arm instead of blaming the feature" >&2; exit 2; }
    rfile_open main.go; tapup
    GOT=""; for i in $(seq 1 12); do cshift m; sleep 2; texts r12-go >/dev/null
      if grep -qi 'cannot use' "$OUT/r12-go.xml"; then GOT=1; break; fi
      adb shell input keyevent 111; sleep 6; done
    shot r12-go-problems; GD=$(grep -o 'E [0-9]*:[0-9]*  [^"]*' "$OUT/r12-go.xml" | head -1 | cut -c1-90)
    adb shell input keyevent 111; sleep 1
    res R12-GO-DIAG "remote main.go (var n int = \"x\") opened over SFTP with gopls ($GOBIN, go $GOVER): the Go diagnostic shows in Problems ('$GD', expect a 'cannot use' entry on line 4)" $([ "$GOT" = 1 ] && echo 1 || echo 0) "see r12-go-problems.png"
  fi
  # R12-GO-DEF: F12 on add(1, 2) in main.go opens util.go at the definition (cross-file, same package).
  if want R12-GO-DEF; then
    fresh; rfile_body GO-DEF main.go
    res RFILE-FOCUS-GO-DEF "editor focus before the gated Ctrl+Shift+R for main.go (GO-DEF arm)" "$RF_OK" "focus=$RF_SEEN from the app's dpad-key line"
    [ "$RF_OK" = 1 ] || { echo "r12: no editor focus before Ctrl+Shift+R for main.go (GO-DEF arm, focus=$RF_SEEN) - stopping the arm instead of blaming the feature" >&2; exit 2; }
    rfile_open main.go; tapup; goto 5; rights 10
    adb shell input keyevent 142; sleep 10; shot r12-go-def      # F12 = 142
    texts r12-god >/dev/null; GT=$(tabtitle r12-god); GL=$(stlnr r12-godl)
    GH=$(grep -cE 'text="(● )?util\.go"' "$OUT/r12-god.xml")
    res R12-GO-DEF "F12 on add(1, 2) in main.go opens util.go (tabs '$GT', util.go tab=$GH) at the definition (status '$GL', expect 3)" $([ "$GH" -ge 1 ] && [ "$GL" = 3 ] && echo 1 || echo 0) "see r12-go-def.png"
  fi
else
  for t in R12-GO-DIAG R12-GO-DEF; do want $t && res $t "needs ssh + gopls on the qa PATH (prereq failed)" 0 "ssh ok=$([ "$SSHOK" = 0 ] && echo yes || echo no) gopls='$GOBIN' go='$GOVER' gofx=$GOFX; see gopls.log"
  done
fi
kill $LCPID 2>/dev/null; cat "$OUT/results.md"

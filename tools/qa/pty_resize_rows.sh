#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal PTY rows: is the local terminal a real shell on a real PTY?
# Usage: pty_rows.sh app-debug.apk out-dir
# Each row asserts a device-side effect (a file the shell wrote, a terminal state) and fails if
# the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-pty-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
dump() { dump_to "$1"; }   # this script read the file and never the stream
texts() { dump "$1"; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res()   { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# NO-SIGNAL: the row could not reach its subject - no keyboard to hide, no loop that wrote, no size that changed because
# nothing resized. The evidence is prefixed so a reader grepping results.md sees it, and it is never a PASS.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn()  { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
resm()  { local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. Same rule as res() above: a MANUAL row citing a file this run never
  # wrote is a promise about an artifact nothing opened, so it abstains instead and keeps its own measurement in the cell.
  if ! row_evidence_missing "$4"; then
    local measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
rd()    { adb shell cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
rmf()   { for f in "$@"; do adb shell rm -f "/sdcard/Download/$f"; done; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
waithdr() { for k in $(seq 1 12); do dump hdr >/dev/null; grep -q 'Terminal [0-9]/[0-9]' "$OUT/hdr.xml" && return 0; sleep 1; done; return 1; }
# THE KEYBOARD HAS TO ACTUALLY GO DOWN, OR NOTHING RESIZED. hideime used to be silent: `imeup && { BACK }` does nothing
# when the IME is already down, and the row then reported the resize that never happened as a product failure. It returns 0
# only when the keyboard was up and is down afterwards, and it says which of the three it saw.
# PER CALL, NOT IN A GLOBAL. The reason used to live in one variable, HIDE_WHY, which the second call overwrote: CONVERGE's
# PASS cell then read "the keyboard was already down, so nothing resized" twice while the numbers beside it showed 22 -> 39 -
# a cell contradicting its own evidence in the reassuring direction, which reads like an explanation and is worse than a blank
# one. Each call now writes its reason and the time it sent BACK into variables the caller names, so the sentence in a cell is
# built from the call that produced the verdict beside it.
hideime() { # <why-var> <back-epoch-ms-var>: sets both, returns 0 only when the keyboard was up and is down afterwards
  local wy=$1 t0=$2
  printf -v "$t0" '%s' ''
  imeup || { printf -v "$wy" '%s' "the keyboard was already down, so nothing resized"; return 1; }
  printf -v "$t0" '%s' "$(date +%s%3N)"
  adb shell input keyevent 4; sleep 1
  imeup && { printf -v "$wy" '%s' "the keyboard was still up after BACK, so nothing resized"; return 1; }
  printf -v "$wy" '%s' "the keyboard was up and went down"; return 0; }
startlive() { rmf live.txt; line 'T=$(tty); while :; do stty size < $T > /sdcard/Download/live.txt; sleep 0.3; done &'; sleep 2; }
# THE SIZE READING HAS TO BE A READING. live() was one `sleep 1; cat` against a loop that rewrites live.txt every 0.3 s
# through a truncating redirect: a read landing mid-write came back empty, and an empty value reds every assertion under it.
# These poll for a non-empty value and then for two consecutive reads that agree, so a loaded pool costs the row time
# instead of a false FAIL. Nothing here waits for the value the row is about to assert - the change is still the product's.
live_ready() { local v; for i in $(seq 1 20); do v=$(rd live.txt); [ -n "$v" ] && { printf '%s\n' "$v"; return 0; }; sleep 0.5; done; return 1; }
stable() { local a b; a=$(live_ready) || return 1
  for i in $(seq 1 10); do b=$(live_ready) || return 1; [ "$b" = "$a" ] && { printf '%s\n' "$a"; return 0; }; a=$b; sleep 0.5; done
  printf '%s\n' "$a"; return 0; }
# 0 = the reading changed from $1 within about 10 s (echoes the stable new value); 1 = it never did (echoes the stable one).
wait_change() { local v; for i in $(seq 1 20); do v=$(rd live.txt); [ -n "$v" ] && [ "$v" != "$1" ] && { stable; return 0; }; sleep 0.5; done; stable; return 1; }

now_ms() { date +%s%3N; }
secs()   { printf '%d.%02d' $(( ${1:-0} / 1000 )) $(( (${1:-0} % 1000) / 10 )); }
# THE READING GOES INTO THE ARTIFACT. These cells cited live.txt, which lives on the device and was in none of the run's 11
# artifact files, so the citation read as proof and could not be followed. Every reading a row takes is appended here with its
# label and the time it was taken, and the cells cite this file instead.
live_rec() { # <artifact-name> <label> <value>
  printf '%s %s %s\n' "$(now_ms)" "$2" "${3:-no stable size}" >> "$OUT/$1"; }
# WHEN THE CHANGE LANDED IS PART OF THE MEASUREMENT. RESIZE-CAP used to sleep a fixed 5 s and take one reading at the end, so a
# change at 1 s, a change at 6 s and no change at all produced the same cell: the row could not say whether its own window was
# too short or the PTY was slow. This polls and echoes "<ms since BACK> <stable new size>", returning 0 changed, 1 never
# changed inside the window, 2 no readable size at all, so the row can print the seconds and say which side of its old window
# the change fell on. The product defers a resize while a partial line is in the shell and lets go after capMs = 3000 from that
# line's first character (LocalShell.kt:167 ResizeGate; TerminalPane.kt:198 applyResize retries every 100 ms), so a landing
# near 3 s is the gate honouring its cap, while a landing at 6-7 s is the PTY being slow - a latency finding, not this row's
# verdict to swallow.
# AND SO IS THE KEYBOARD'S STATE AT THAT MOMENT. RESIZE-CAP types a partial line between the hide and the read, so the row's
# own keystroke can raise the IME again and leave the pane at keyboard-up size: a cell that says "the keyboard was up and went
# down" describes the BACK, not the reading, and on the 13:58 arm both CAP frames showed the IME up while the cell still said
# it had gone down. The keyboard is read at the same instant as the size it sits beside and echoed as the first field, so a row
# that finds it up reports NO-SIGNAL naming its own typing instead of a verdict about a size the keyboard explains. It has to
# be echoed rather than set in a variable: this runs inside a command substitution, so a variable set here never reaches the
# caller - the same trap that made the first cut of this probe read WT_IME as 0 in every case.
wait_change_t() { # <from> <back-epoch-ms> <polls>: echoes "<keyboard up at the reading 0|1> <ms since BACK> <stable size>"
  local v i s; for i in $(seq 1 "${3:-20}"); do v=$(rd live.txt)
    if [ -n "$v" ] && [ "$v" != "$1" ]; then s=$(stable) || { printf '%s %s\n' "$(imeup && echo 1 || echo 0)" "$(( $(now_ms) - $2 ))"; return 2; }
      printf '%s %s %s\n' "$(imeup && echo 1 || echo 0)" "$(( $(now_ms) - $2 ))" "$s"; return 0; fi
    sleep 0.5; done
  s=$(stable) || { printf '%s %s\n' "$(imeup && echo 1 || echo 0)" "$(( $(now_ms) - $2 ))"; return 2; }
  printf '%s %s %s\n' "$(imeup && echo 1 || echo 0)" "$(( $(now_ms) - $2 ))" "$s"; return 1; }
ssize() { rmf "$1"; line "stty size > /sdcard/Download/$1"; sleep 2; rd "$1"; }
orient() { if [ "$1" = land ]; then adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; else adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 0; fi; sleep 3; }
tapterm() { dump tt >/dev/null; local b; b=$(grep -o 'text="Terminal [0-9]/[0-9][^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/tt.xml" | head -1 | grep -o 'bounds="[^"]*"' | tr -dc '0-9,[]' ); local x1 y2; x1=$(echo "$b" | sed 's/\[\([0-9]*\),.*/\1/'); y2=$(echo "$b" | sed 's/.*,\([0-9]*\)\]$/\1/'); adb shell input tap $((x1+300)) $((y2+80)); sleep 2; }
open_ready() { fresh clear; orient "$1"; ctrl j; waithdr; sleep 8; imeup || tapterm; }

for O in port land; do
  # RESIZE-DURING-TYPING: half a line typed, the keyboard goes down (PTY resize, SIGWINCH) while the line is unfinished, then the rest and Enter.
  # The shell must run ONE command with the exact text. Red when SIGWINCH splits the line (ash runs the first half, then the rest).
  # TIMING-SENSITIVE, AND THE CELL SAYS SO. The resize exists only if the keyboard was up before BACK and down after it,
  # and the file is the product's own write, which this row now waits for instead of racing it: a loaded pool that needs
  # longer than the old fixed 3 s is slow, not a split line. A red here on a pool shared with other jobs is not evidence
  # of a regression either way until the resize leg has happened.
  open_ready $O; rmf rz.txt; U=$(imeup && echo up || echo down)
  adb shell "input text 'echo%sfirst%s>%s/sdcard/Do'; input keyevent 4; sleep 0.3; input text 'wnload/rz.txt'; input keyevent 66"; D=$(imeup && echo up || echo down)
  F=""; for i in $(seq 1 20); do F=$(rd rz.txt); [ -n "$F" ] && break; sleep 0.5; done; shot RZ-$O
  printf '%s\n' "${F:-absent}" > "$OUT/rz-$O.txt"
  if [ "$U" != up ]; then
    resn RESIZE-DURING-TYPING-$O "$O: half a line typed with the keyboard up, keyboard hidden mid-line (resize), the rest typed and Enter: one command ran and wrote its text" 0 "the keyboard was not up before the line was typed (IME up: $U), so BACK resized nothing and the mid-line resize this row exists for never happened; rz.txt reads '${F:-absent}'. Timing-sensitive: open_ready raises the keyboard by tapping the pane, and a pool under load can leave that tap without effect"
  elif [ "$D" = up ]; then
    resn RESIZE-DURING-TYPING-$O "$O: half a line typed with the keyboard up, keyboard hidden mid-line (resize), the rest typed and Enter: one command ran and wrote its text" 0 "the keyboard was still up after BACK (IME up: $D), so the line was never resized mid-way and there is nothing to judge; rz.txt reads '${F:-absent}'. Timing-sensitive: a pool that swallows the BACK event makes this row unmeasurable, not red"
  else
    res RESIZE-DURING-TYPING-$O "$O: half a line typed with the keyboard up, keyboard hidden mid-line (resize), the rest typed and Enter: one command ran and wrote its text ('${F:-nothing}', expect 'first'); keyboard up before ($U) and down after ($D), so the resize really happened. Timing-sensitive: rz.txt is polled for up to 10 s, so a slow pool reads as slow and not as a split line" $([ "$F" = first ] && echo 1 || echo 0) "rz-$O.txt RZ-$O.png"
  fi

  # RESIZE-CAP: partial line, keyboard down, NO Enter: the resize is held while the line stays partial, so the pane has to let
  # it through on its own and stty size must follow the taller pane. THE CELL CARRIES WHEN IT LANDED, relative to the keyboard
  # event and to the partial line, because a fixed window cannot tell the answers apart: a change the old row could have read
  # at 1-2 s means that row's single reading was the defect, and a change at 6-7 s means the PTY is slow, which is a latency
  # finding against the product that gets its own row instead of being swallowed by this one. The product defers a resize while
  # a partial line is in the shell and lets go after capMs = 3000 from that line's first character (LocalShell.kt:167
  # ResizeGate, applied by TerminalPane.kt:198 applyResize, which retries every 100 ms), so a landing near 3 s is the gate
  # honouring its own cap: the cell prints the number rather than asserting a story about it.
  open_ready $O; startlive; LCR=live-CAP-$O.txt; : > "$OUT/$LCR"
  if ! B=$(stable); then
    resn RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter: the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive, and the cell says when the change landed" 0 "the background loop never wrote a readable live.txt, so there was no size to read: the typing did not reach the shell or the loop died. Timing-sensitive: the loop writes every 0.3 s and this row waits for a stable read instead of taking one"
  elif ! hideime HWC CAPT0; then
    resn RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter: the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive, and the cell says when the change landed" 0 "$HWC, so the pane was never asked to resize and the size it reports is the one it already had ('$B'); timing-sensitive: a pool that leaves the IME down makes this row unmeasurable, not red"
  else
    live_rec "$LCR" "keyboard up (B)" "$B"
    TYP0=$(now_ms); txt "echo x"; A=$(wait_change_t "$B" "$CAPT0" 40); WC=$?
    WT_IME=${A%% *}; A=${A#* }; EL=${A%% *}; AV=${A#* }; PL=$(( TYP0 - CAPT0 )); DL=$(( EL - PL ))
    [ "$WC" = 2 ] && AV=""    # no second size was ever read, so there is nothing for the record to carry
    key enter; sleep 1; shot CAP-$O
    BR=${B%% *}; AR=${AV%% *}
    live_rec "$LCR" "keyboard down, $(secs "$EL") s after BACK (A)" "$AV"
    if [ "$WT_IME" = 1 ]; then
      resn RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter: the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive, and the cell says when the change landed" 0 "the keyboard was up again when this row took its reading ($(secs "$EL") s after the BACK, where $HWC), so this row's own typing raised the IME and '$AV' is a keyboard-up size: the row measured its own keystroke, not the resize it hid the keyboard for. Readings in $LCR"
    elif [ "$WC" = 2 ]; then
      resn RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter: the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive, and the cell says when the change landed" 0 "live.txt stopped being readable while this row waited for the resize (still no stable second size after $(secs "$EL") s), so there was nothing to compare and nothing was judged; $HWC. Readings in $LCR"
    elif [ "$WC" != 0 ]; then
      res RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter: the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive, and the cell says when the change landed" 0 "live.txt stayed '$AV' for $(secs "$EL") s after the keyboard went down ($HWC), so the pane never converged while a partial line was held; the keyboard was down when this size was read, in the same probe that read it. Readings in $LCR"
    else
      if [ "$EL" -lt 5000 ]; then CAPW="landed inside the 5 s window this row used to take its one reading in, so that fixed sleep and single read was the defect here, not the product's speed"
      else CAPW="landed past that 5 s window, so the PTY took that long to resize: a latency finding against the product on its own row, not a verdict this row should decide"; fi
      if [ "$DL" -ge 0 ]; then CAPL="and $(secs "$DL") s after the partial line was typed"; else CAPL="before the partial line was typed, so the resize was already through and the partial line never held it back"; fi
      res RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter: the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive, and the cell says when the change landed" $([ -n "$AR" ] && [ -n "$BR" ] && [ "$AR" -gt "$BR" ] 2>/dev/null && echo 1 || echo 0) "$LCR '$AV' vs '$B' with the keyboard up (more rows expected, $AR > $BR); the change landed $(secs "$EL") s after the keyboard went down $CAPL, $CAPW; $HWC at the BACK, and the keyboard was down when this size was read, in the same probe that read it. Timing-sensitive: both readings are stable ones, so a slow pool costs time rather than a verdict"
    fi
  fi

  # RESIZE-CONVERGE: clean line, keyboard up then down: stty size follows, columns unchanged, and it stays put.
  open_ready $O; startlive; LCV=live-CONVERGE-$O.txt; : > "$OUT/$LCV"
  if ! B=$(stable); then
    resn RESIZE-CONVERGE-$O "$O: clean line, keyboard up then down: the PTY size follows the taller pane, columns stay equal and it stays put" 0 "the background loop never wrote a readable live.txt, so there was no size to read: the typing did not reach the shell or the loop died. Timing-sensitive: the loop writes every 0.3 s and this row waits for a stable read instead of taking one"
  elif ! hideime HWC1 C1T0; then
    resn RESIZE-CONVERGE-$O "$O: clean line, keyboard up then down: the PTY size follows the taller pane, columns stay equal and it stays put" 0 "$HWC1, so the pane was never asked to resize and there is nothing to follow ('$B'); timing-sensitive: a pool that leaves the IME down makes this row unmeasurable, not red"
  else
    live_rec "$LCV" "keyboard up (B)" "$B"
    A=$(wait_change "$B"); WC=$?; IMEA=$(imeup && echo 1 || echo 0)
    live_rec "$LCV" "keyboard down (A)" "$A"
    if [ "$IMEA" = 1 ]; then
      resn RESIZE-CONVERGE-$O "$O: clean line, keyboard up then down: the PTY size follows the taller pane, columns stay equal and it stays put" 0 "the keyboard was up again when this row read the size ($HWC1 at the BACK), so '$A' is a keyboard-up size and not the one the keyboard going down asked for. Readings in $LCV"
    elif [ "$WC" != 0 ]; then
      res RESIZE-CONVERGE-$O "$O: clean line, keyboard up '$B' then down: the PTY size follows the taller pane" 0 "live.txt stayed '$A' for 10 s after the keyboard went down ($HWC1), so the pane did not converge; the keyboard was down when this size was read. Readings in $LCV"
    else
      hideime HWC2 C2T0 || :
      sleep 2; A2=$(stable); IME2=$(imeup && echo 1 || echo 0)
      live_rec "$LCV" "after the second BACK (A2)" "$A2"
      BR=${B%% *}; BC=${B##* }; AR=${A%% *}; AC=${A##* }
      if [ "$IME2" = 1 ]; then
        resn RESIZE-CONVERGE-$O "$O: clean line, keyboard up then down: the PTY size follows the taller pane, columns stay equal and it stays put" 0 "the keyboard was up again when this row read the size after the second BACK ($HWC2 at that BACK), so '$A2' is a keyboard-up size and the stay-put comparison has no keyboard-down reading to make. Readings in $LCV"
      else
        res RESIZE-CONVERGE-$O "$O: clean line, keyboard up '$B' then down '$A' then again '$A2': rows grow (expect $AR > $BR), columns equal ($AC = $BC), and stay put (A = A2); first BACK: $HWC1, second BACK: $HWC2, and the keyboard was down when both sizes were read, in the same probes that read them. Timing-sensitive: every reading here is a stable one, so a slow pool costs time rather than a verdict" $([ -n "$AR" ] && [ -n "$BR" ] && [ "$AR" -gt "$BR" ] 2>/dev/null && [ "$AC" = "$BC" ] && [ "$A" = "$A2" ] && echo 1 || echo 0) "$LCV: keyboard up '$B', down '$A', still '$A2' (rows $AR > $BR, columns $AC = $BC)"
      fi
    fi
  fi
done
kill $LCPID 2>/dev/null
P=$(grep -c '| PASS |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "pty_resize_rows: $P PASS / $F FAIL" | tee -a "$OUT/results.md"

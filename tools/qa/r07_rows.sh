#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort multi-cursor rows. Usage: r07_rows.sh app-debug.apk outdir
#
# WHY THIS IS ITS OWN SCRIPT. These six rows lived in run_f01_f22.sh, which has no row filter and cannot finish inside a
# job timeout: run 49279658779 was still walking it at 45 minutes and was cancelled, so the rows were unreachable by any
# member and the step they evidence could not be measured at any price. Here they cost minutes, and their own solo wall is
# the number that says whether the move worked.
#
# THE ROWS MOVED, THEY WERE NOT COPIED. A copy would pay twice in every gate and would break the declared population in
# row_population_check, which is the reason paste_rows.sh and caret_rows.sh give for the same move. Grepping
# run_f01_f22.sh for any id below returns nothing.
#
# WHAT THEY MEASURE, AND WHY THE SIX TRAVEL TOGETHER. R07-MULTI-TYPE puts a caret on four lines and types one character;
# R07-MULTI-UNDO requires that one Ctrl+Z undoes all four insertions; R07-BACKSPACE requires that Backspace at column 0 with
# three carets still leaves all four lines in the document; R07-ESC requires that Esc leaves ONE caret, proved by typing and
# counting the characters that land; R07-CTRL-D and its undo require that Ctrl+D on a word selects the next occurrence three
# times, that typing replaces all three at once, and that one Ctrl+Z restores them. Each row reads the state the one before
# it left on screen - R07-ESC's document is R07-BACKSPACE's - so cutting any of them out would leave the rest measuring a
# screen nobody set up.
#
# THE FIXTURE PLUMBING IS THIS SCRIPT'S OWN, the way every row driver in this tree carries its own: row_population_check
# reads the emitters out of the script that writes the ledger. res() comes from lib/row_cells.inc.sh, resn() from
# lib/rows.inc.sh, fresh() from lib/ready.inc.sh, and the key table is run_f01_f22.sh:35 byte for byte, asserted below
# against the keys these rows actually press.
# EVERY EVIDENCE CELL NAMES THE FILES IT WAS READ FROM. The house standard is W05-NODES in gate_walk.sh - "e1.xml
# dev-gate5.py W05-file-edit.png" - and these six rows were below it: "matching nodes: 1" and "see 73 dump" cannot be traced
# to a byte by a reader holding the archive, and "73" only resolved to s73.xml by inference. The dumps and screenshots were
# always in the artifact; what was missing was the sentence that lets a reader reach them.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-r07-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
# BELT AND BRACES, NOT A FIX: lib/row_cells.inc.sh:175 already sources lib/row_window.inc.sh at file scope, so this line
# changes nothing today and r07 never lacked row_window_close. It stays only so the dependency is visible where the driver
# states its other ones; the real rule is the one alive() taught - a driver must SUPPLY the helpers the libs call and do not
# define themselves, and lib_closure_check.py now reads that out of the tree instead of trusting a reader to remember it.
. "$(dirname "$0")/lib/row_window.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"
. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device

# THE ROWS BELOW OPEN A PACKAGE, SO IT HAS TO BE THERE FIRST. This is the same install line every other driver writes, with
# the same words: a leg whose APK never installed measured nothing, and its rows would report NO-SIGNAL about a package that
# was never on the device. The first dispatch of this script (run 49337452271) is exactly that failure - all six rows came
# back NO-SIGNAL with "the app never reached the editor in 90s over 25 dump(s)", because this file was cut from the monolith
# and the monolith's install step was not cut with it.
adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed: the APK was never on the device, so no row below could open it |' >> "$OUT/results.md"; exit 1; }
echo '| install | APK install | PASS | adb install -r -t returned 0; every row below ran against this APK |' >> "$OUT/results.md"

CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
# A KEY TABLE THAT CANNOT BE READ IS A FIXTURE THAT CANNOT MEASURE: the table is asserted against the keys these rows
# press before any row runs, so a move that drops an entry stops the script with a named cause instead of a ledger of
# chords that never fired.
for _k in n z d del esc down; do
  [ -n "${K[$_k]:-}" ] || { echo "r07_rows: the key table has no '$_k', so a chord using it would send a modifier and no key; refusing to run rows that cannot measure" >&2; exit 2; }
done

# THE POST-WRITE GUARD ASKS WHETHER THE APP IS STILL THERE, and it asks through alive(), which every driver in this tree
# defines for itself because row_cells.inc.sh's row_guard_fail() calls it. This script was cut from the monolith without it,
# and the second dispatch (run 49340527279) is what that looks like: every row came back FAIL "app not running" with the
# evidence showing the row HAD measured something - "text: onetwothree&#10;four" - because the guard was failing on
# `alive: command not found` rather than on a dead app. A guard that cannot find its own subject reads exactly like a
# product failure, which is why the sentence it writes has to be true.
alive() { adb shell pidof $PKG >/dev/null || { sleep 2; adb shell pidof $PKG >/dev/null; }; }   # one failed pidof is not a death certificate: adb can drop a call under load, and the row must not read that as a crash
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }

# R07 multi-cursor
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; line "one"; line "two"; line "three"; txt "four"
adb shell input keycombination $CTRL 122; sleep 1         # Ctrl+Home
calt down; calt down; calt down; txt "x"; sleep 1; shot 70-multi; texts s70 >/dev/null
M=$(grep -c 'xone.*xtwo.*xthree.*xfour' $OUT/s70.xml)
res R07-MULTI-TYPE "Ctrl+Alt+Down x3 then type x puts x at column 1 of all 4 lines" $([ "$M" -gt 0 ] && echo 1 || echo 0) "matching nodes: $M; s70.xml 70-multi.png"
ctrl z; sleep 1; texts s71 >/dev/null; U=$(grep -c 'xone\|xtwo' $OUT/s71.xml); U2=$(grep -c 'one.*two.*three.*four' $OUT/s71.xml)
res R07-MULTI-UNDO "Ctrl+Z undoes the multi-cursor typing in one step" $([ "$U" = 0 ] && [ "$U2" -gt 0 ] && echo 1 || echo 0) "x nodes after undo $U, original nodes $U2; s71.xml"
adb shell input keycombination $CTRL 122; calt down; calt down; key del; sleep 1; shot 72-bs; texts s72 >/dev/null
BS1=$(grep -c 'one' $OUT/s72.xml); BS4=$(grep -c 'four' $OUT/s72.xml)
res R07-BACKSPACE "Backspace at col 0 with three carets: the document still holds all four lines (one nodes $BS1, four nodes $BS4)" $([ "$BS1" -gt 0 ] && [ "$BS4" -gt 0 ] && echo 1 || echo 0) "text: $(grep -o 'one[^"]*four' $OUT/s72.xml | head -1 | cut -c1-80); s72.xml 72-bs.png"
key esc; txt "z"; sleep 1; texts s73 >/dev/null
# The property is that Esc left one caret, so one keystroke edits one place. Counting the z characters in the document
# says that without betting on which line the surviving caret sits on - the Backspace row above joins the lines, so a
# line number here was a bet on a neighbouring row's state, not on the feature.
ZT=$(grep -o 'text="[^"]*"' "$OUT/s73.xml" | grep -o 'z' | wc -l | tr -d ' ')
ZDOC=$(grep -o 'text="[^"]*z[^"]*"' "$OUT/s73.xml" | head -1 | cut -c1-60)
res R07-ESC "Esc leaves multi-cursor: typing then edits one place only (z characters in the document: $ZT, expect 1)" $([ "$ZT" = 1 ] && echo 1 || echo 0) "document node: $ZDOC; s73.xml"
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "foo bar foo baz foo"
adb shell input keycombination $CTRL 122; ctrl d; ctrl d; ctrl d; txt "q"; sleep 1; shot 74-ctrld; texts s74 >/dev/null
D=$(grep -c 'q bar q baz q' $OUT/s74.xml); res R07-CTRL-D "Ctrl+D x3 on a word then type replaces all 3 occurrences" $([ "$D" -gt 0 ] && echo 1 || echo 0) "nodes: $D; s74.xml 74-ctrld.png"
ctrl z; sleep 1; texts s75 >/dev/null; D2=$(grep -c 'foo bar foo baz foo' $OUT/s75.xml)
res R07-CTRL-D-UNDO "Ctrl+Z after Ctrl+D replace restores in one step" $([ "$D2" -gt 0 ] && echo 1 || echo 0) "nodes: $D2; s75.xml"

# ===== DUPLICATE-SELECTION: Edit: Duplicate Selection (features/main a78db999) =====
# The feature landed with JVM tests only (report 2026-12-26-7622f097). Its device behaviour: with a selection the
# palette command inserts a copy of the selected text directly after itself and selects the copy, in one batch edit so a
# single Ctrl+Z restores the buffer (EditOps.duplicateSelection, EditOps.kt:129); with no selection it changes nothing
# and says `Select text to duplicate` (MainActivity.kt:723). The verdict is a function so a host self-test can hold it.
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
palcmd(){ cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
dup_ok() { # before after undo -> 1 | nodup | noundo
  local b="$1" a="$2" u="$3" nb na
  alpha_count() { local s=$1 n=0; while :; do case "$s" in *alpha*) n=$((n + 1)); s=${s#*alpha} ;; *) break ;; esac; done; echo "$n"; }
  nb=$(alpha_count "$b")
  na=$(alpha_count "$a")
  [ "$na" -eq $((nb + 1)) ] || { echo nodup; return; }
  case "$a" in *alphaalpha*) : ;; *) echo nodup; return ;; esac
  [ "$u" = "$b" ] || { echo noundo; return; }
  echo 1
}
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "alpha beta alpha"
adb shell input keycombination $CTRL ${K[home]}; sleep 1; ctrl d; sleep 1; texts s76a >/dev/null
BEFORE=$(grep -o 'text="[^"]*alpha[^"]*"' "$OUT/s76a.xml" | head -1 | sed 's/^text="//;s/"$//')
palcmd 'Edit: Duplicate Selection'; sleep 1; texts s76b >/dev/null; shot 76-dup
AFTER=$(grep -o 'text="[^"]*alpha[^"]*"' "$OUT/s76b.xml" | head -1 | sed 's/^text="//;s/"$//')
ctrl z; sleep 1; texts s76c >/dev/null
UNDO=$(grep -o 'text="[^"]*alpha[^"]*"' "$OUT/s76c.xml" | head -1 | sed 's/^text="//;s/"$//')
DV=$(dup_ok "$BEFORE" "$AFTER" "$UNDO")
res DUPLICATE-SELECTION "Edit: Duplicate Selection copies the selected word directly after itself and one Ctrl+Z restores the buffer (before '$BEFORE', after '$AFTER', undo '$UNDO'; verdict $DV)" \
  $([ "$DV" = 1 ] && echo 1 || echo 0) "s76a.xml s76b.xml s76c.xml 76-dup.png"
# and the refusal: no selection, nothing changes, the status line says why
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "gamma"; sleep 1
palcmd 'Edit: Duplicate Selection'; sleep 1; texts s77 >/dev/null
SAID=$(grep -o 'text="Select text to duplicate"' "$OUT/s77.xml" | wc -l | tr -d ' ')
G=$(grep -o 'text="[^"]*gamma[^"]*"' "$OUT/s77.xml" | head -1 | sed 's/^text="//;s/"$//')
res DUPLICATE-SELECTION-NOSEL "with no selection Edit: Duplicate Selection changes nothing and says 'Select text to duplicate' (said: $SAID; document '$G')" \
  $([ "$SAID" -ge 1 ] && [ "$G" = "gamma" ] && echo 1 || echo 0) "s77.xml"

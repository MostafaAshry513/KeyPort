#!/usr/bin/env bash
# KeyPort fast-tap rows: what a keystroke that lands inside the syntax-grammar window does.
# Usage: fast_tap_rows.sh app-debug.apk out-dir
#
# THE WINDOW THESE ROWS ARE ABOUT. The grammars load off the startup thread (Syntax.init), so between the first frame
# and "syntax: grammars ready" the editor is legitimately plain text: Syntax.language() returns EmptyLanguage() until
# the flag is set, and Syntax.onReady re-applies the language to whatever the editor holds when the indexes arrive.
# Cold start was measured at 4151 -> 3150 ms with that change, and the window is the part of the win a user can touch:
# a tap and a keystroke in the first second of a session land in it. Nobody had measured what they do.
#
# WHAT IS ASSERTED, AND WHY THESE TWO THINGS.
#   FASTTAP-TYPE   Every character of every keystroke burst that landed strictly inside the window is still in the
#                  document after the language is applied. The risk this exists for: setEditorLanguage() destroys the
#                  old language's formatter and analyze manager and resets the style delegate, so a swap under a live
#                  document is exactly where typed text could be lost. A row that only checked the end state would pass
#                  on a build that lost the in-window characters and then re-highlighted the rest.
#   FASTTAP-LANG   The document that was on screen during the window has its grammar after it: the ready line, then a
#                  "tm: <scope> -> resolved" line, then the re-apply line naming at least one editor. The risk: onReady
#                  runs once, and a doc whose open path asked for its language before the flag was set (and whose
#                  re-apply found no tag to attach to) would stay plain text for the life of the session.
#
# HOW "INSIDE THE WINDOW" IS DECIDED WITHOUT A CLOCK. Device time and the host's clock are different clocks, and a
# timestamp comparison between them is the kind of evidence that looks precise and is not. Instead each burst is
# classified by the app's own log, read before AND after the burst: a burst that saw no ready line before it and no
# ready line after it is strictly inside the window. A burst that straddles the line is counted as neither, because it
# is not evidence for either side.
#
# THE CONTROL IS THE SAME INJECTION AFTER THE WINDOW. `adb shell input text` drops characters under load
# (lib/type_verified.inc.sh documents 184 of 200 arriving in run 48763204498), so a short count on its own proves
# nothing about the app. The bursts that landed after the ready line are typed by the same command into the same
# editor in the same run: when those all arrive and the in-window ones do not, the difference is the window and not
# the injection. When the post-window bursts are short too, the row says NO-SIGNAL and names the counts.
#
# THE READER IS THE STATUS BAR'S SELECTION COUNT. Ctrl+A puts the whole document in the selection and the status bar
# reports "(N selected)"; the fixture is written here, so its length is known and every character the injection
# delivered shows up in N. That is a count of the document, not of the visible screen, so a long file cannot truncate
# it. The dump and a screenshot are kept as evidence either way.
#
# WHAT THIS SCRIPT DOES NOT DO. It does not test the file picker, and it does not change the app: it installs the APK it
# is given, drives the UI, and writes rows. A row it could not measure says NO-SIGNAL and says why.
APK=$1; OUT=${2:-fast-tap-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"     # res(): the emitter, and the evidence-file check under it
. "$(dirname "$0")/lib/row_window.inc.sh"                    # crashed(), row_window_close(): the per-row log window
. "$(dirname "$0")/lib/anr.inc.sh"                           # the one copy of the ANR-dialog suppression
. "$(dirname "$0")/lib/storage.inc.sh"                       # the one copy of the all-files grant
. "$(dirname "$0")/lib/provenance.inc.sh"                    # stamp_provenance: the ledger names the build it measured
stamp_provenance || true
anr_suppress "$OUT" setup || true
adb wait-for-device
CTRL=113
declare -A K=([a]=29 [p]=44 [enter]=66 [esc]=111)
ctrl()  { adb shell input keycombination $CTRL "${K[$1]}"; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
# THE STATUS LINE IS ONE NODE, and its shape is "<language>   Ln n, Col m   <theme>   <chords>". A reader that greps
# only "Ln n, Col m" out of it throws away the language, which is the one thing FASTTAP-LANG needs to see: the first
# version of this script did exactly that and read "Ln 1, Col 1" off a status line that said "Plain text". So the whole
# node is kept, and the language and the selection count are cut out of it.
STLINE() { texts "st$RANDOM" | grep -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
LANG_OF() { printf '%s' "$1" | sed -E 's/ +Ln [0-9]+, Col.*$//' | sed -E 's/ +$//'; }
SELN()  { printf '%s' "$1" | grep -o '([0-9]* selected)' | grep -o '[0-9]*' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }
# A ROW THAT COULD NOT MEASURE SAYS SO. Same shape as the other members: MANUAL is never a PASS, and the two hooks the
# emitter calls are called here too, so a NO-SIGNAL path neither leaves the row unwritten nor leaks its log window.
resn() { # id feature why
  row_flatten "$1"; local i0=$ROWCELL
  row_flatten "$2"; local f0=$ROWCELL
  row_flatten "$3"; local e0=$ROWCELL
  printf '| %s | %s | NO-SIGNAL | %s |\n' "$i0" "$f0" "$e0" >> "$OUT/results.md"; echo "$1 NO-SIGNAL"
  mark_written "$1"; row_post_write
}

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | NO-SIGNAL | adb install failed: nothing on the device to type into |' >> "$OUT/results.md"; exit 0; }

# THE FIXTURE, the same bytes fold_open_probe.sh and fold_rows.sh use, so a reader can compare runs. Its length is the
# base every count below is measured against.
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3  # zz_hidden\n        return item\n\ndef tail():\n    return item\n' > /tmp/fasttap_fold.py
BASE_CHARS=$(python3 -c 'import sys; print(len(open(sys.argv[1]).read()))' /tmp/fasttap_fold.py)
adb shell mkdir -p /sdcard/Documents/kpproj
adb push /tmp/fasttap_fold.py /sdcard/Documents/kpproj/fold.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/fold.py >/dev/null 2>&1

# ---- STAGE 1: open the file once, warm, through the app's own Ctrl+P palette.
# restoreSession() rebuilds the open tabs from prefs, so the way to have a document on screen during a cold start is to
# have had one open before it. pm clear first, so an earlier run's tabs cannot be what this run restores.
# THE FILE IS OPENED BY INTENT, NOT THROUGH THE PALETTE. The palette's "open file by name" is an index over the open
# project, and on a fresh install with no folder open it answers nothing: run 50552620466 typed fold.py into it, pressed
# Enter, got focus back in the editor and was still on the Welcome tab (scope null, status "Plain text"), so the warm
# stage could never have opened the fixture that way. The activity declares a VIEW filter for content://, and the
# all-files grant makes the SAF document URI readable, so the intent opens the file the same way a tap in Documents
# would and puts it in the session the cold start restores.
adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 0.3
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
trap 'kill $LCPID 2>/dev/null' EXIT
AFG=$(storage_grant | grep -c 'allow' || true)
DOCURI='content://com.android.externalstorage.documents/document/primary%3ADocuments%2Fkpproj%2Ffold.py'
# THE READ GRANT IS THE WHOLE TRICK. Run 50553086407 sent the intent without it and the app answered on screen with
# "Cannot open file - No permission to read this file. The app that sent it did not grant read access (SecurityException)":
# a SAF document URI is not readable just because the caller holds the all-files appop, it is readable because the sender
# granted the read, which is what a tap in Documents does and what --grant-read-uri-permission reproduces.
adb shell am start --grant-read-uri-permission -a android.intent.action.VIEW -d "'$DOCURI'" -t text/x-python -n $PKG/.MainActivity >/dev/null
sleep 6
ST_WARM_LINE=$(STLINE)
LANG_WARM=$(LANG_OF "$ST_WARM_LINE")
shot 100-warm-open
# HOME FIRST, so the session is written before the process is killed: force-stop skips the lifecycle callbacks that save
# the open tabs, and a cold start with nothing to restore would measure an empty editor instead of the window.
key home; sleep 2
if [ "$LANG_WARM" != "Python" ]; then
  echo "| FASTTAP-SETUP | fold.py open by VIEW intent, then restored by a cold start | NO-SIGNAL | the fixture did not open, so a cold start had nothing to restore: status reads '${ST_WARM_LINE}', expect a line beginning 'Python'; all-files grant reads ${AFG:-0}; frame 100-warm-open.png |" >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; exit 0
fi

# ---- STAGE 2: the cold start these rows are about. The tab is restored by the app itself, so the document is on screen
# without a picker, a palette or a tap: the first thing that can reach it is an injected keystroke.
adb shell am force-stop $PKG; sleep 0.5
LINE0=$(wc -l < "$OUT/logcat-full.txt")
adb shell am start -n $PKG/.MainActivity >/dev/null
SENT='Qzq7'      # alphanumeric on purpose: input text has no escape problem with it
W=0; P=0; S=0; i=0
while [ "$i" -lt 16 ]; do
  r0=$(tail -n +"$LINE0" "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'syntax: grammars ready' || true)
  txt "$SENT"
  r1=$(tail -n +"$LINE0" "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'syntax: grammars ready' || true)
  if [ "$r0" = 0 ] && [ "$r1" = 0 ]; then W=$((W + 1))
  elif [ "$r0" = 0 ]; then S=$((S + 1))
  else P=$((P + 1)); fi
  i=$((i + 1))
  sleep 0.15
done
sleep 3
tail -n +"$LINE0" "$OUT/logcat-full.txt" > "$OUT/cold.txt" 2>/dev/null
READY=$(grep -c 'syntax: grammars ready' "$OUT/cold.txt" 2>/dev/null || true)
RESOLVED=$(grep -c 'tm: source.python -> resolved' "$OUT/cold.txt" 2>/dev/null || true)
REAPPLIED=$(grep -o 'language re-applied to [0-9]* editor' "$OUT/cold.txt" 2>/dev/null | tail -1 | grep -o '[0-9]*' || true)

# ---- THE COUNT. Ctrl+A selects the whole document and the status bar reports how much is selected.
ctrl a; sleep 1
shot 200-selected
ST_SEL=$(STLINE)
key esc; sleep 0.5
N=$(SELN "$ST_SEL")
DELIVERED=""
[ -n "$N" ] && DELIVERED=$((N - BASE_CHARS))
TYPED_IN_WINDOW=$((W * ${#SENT}))
TYPED_AFTER=$((P * ${#SENT}))
COUNTS="bursts strictly inside the window=${W}, straddling the ready line=${S}, after it=${P}; characters sent in-window=${TYPED_IN_WINDOW}, after it=${TYPED_AFTER}; document reads ${N:-unreadable} chars against a ${BASE_CHARS}-char fixture, so ${DELIVERED:-unknown} delivered (status '${ST_SEL}', language '$(LANG_OF "$ST_SEL")')"

# ---- FASTTAP-LANG: the document that was on screen during the window has its grammar after it.
if [ "$READY" -ge 1 ] && [ "$RESOLVED" -ge 1 ] && [ "${REAPPLIED:-0}" -ge 1 ]; then
  res FASTTAP-LANG "the document on screen during the grammar window has its grammar after it: ready, resolved and a re-apply naming an editor" 1 \
    "cold.txt: 'syntax: grammars ready' x${READY}, 'tm: source.python -> resolved' x${RESOLVED}, 'language re-applied to ${REAPPLIED} editor(s)'; ${COUNTS}; frames 100-warm-open.png and 200-selected.png"
elif [ "$READY" -eq 0 ]; then
  resn FASTTAP-LANG "the document on screen during the grammar window has its grammar after it: ready, resolved and a re-apply naming an editor" \
    "the cold start never logged 'syntax: grammars ready', so the window never closed and there is nothing to say about what follows it; ${COUNTS} cold.txt"
else
  res FASTTAP-LANG "the document on screen during the grammar window has its grammar after it: ready, resolved and a re-apply naming an editor" 0 \
    "ready x${READY} but resolved x${RESOLVED} and re-applied-to ${REAPPLIED:-none}: the grammars arrived and this document did not take one, so it stays plain text for the session; ${COUNTS} cold.txt"
fi

# ---- FASTTAP-TYPE: nothing typed inside the window is lost when the language is applied.
if [ -z "$DELIVERED" ]; then
  resn FASTTAP-TYPE "every character typed inside the grammar window survives the language being applied" \
    "the document's own count could not be read, so nothing here can be attributed to the window: ${COUNTS}; 200-selected.xml"
elif [ "$W" -eq 0 ]; then
  resn FASTTAP-TYPE "every character typed inside the grammar window survives the language being applied" \
    "no burst landed strictly inside the window (${S} straddled it, ${P} came after), so this run typed nothing into the state it is about: ${COUNTS}"
elif [ "$DELIVERED" -eq $((TYPED_IN_WINDOW + TYPED_AFTER)) ]; then
  res FASTTAP-TYPE "every character typed inside the grammar window survives the language being applied" 1 \
    "every character of every burst arrived, the in-window ones included: ${COUNTS}"
elif [ "$DELIVERED" -lt "$TYPED_AFTER" ]; then
  resn FASTTAP-TYPE "every character typed inside the grammar window survives the language being applied" \
    "even the bursts after the window did not all arrive, so the injection is short here and a short total says nothing about the window: ${COUNTS}"
elif [ "$DELIVERED" -eq "$TYPED_AFTER" ]; then
  res FASTTAP-TYPE "every character typed inside the grammar window survives the language being applied" 0 \
    "the bursts after the window all arrived and every in-window burst was lost: the injection works and the window drops what it is sent: ${COUNTS}"
else
  res FASTTAP-TYPE "every character typed inside the grammar window survives the language being applied" 0 \
    "the bursts after the window arrived complete, and the in-window ones arrived short, so the difference is the window and not the injection: ${COUNTS}"
fi

# ---- FASTTAP-WINDOW: the precondition, written as a row so a run that never reached the state cannot look like a
# measurement of it. This is the row a reader checks first when FASTTAP-TYPE says NO-SIGNAL.
res FASTTAP-WINDOW "the injection reached the editor while the grammars were still loading, so the two rows above are about the window" \
  $([ "$W" -ge 1 ] && [ -n "$DELIVERED" ] && [ "$DELIVERED" -ge 1 ] && echo 1 || echo 0) \
  "${COUNTS}; ready line x${READY} in cold.txt"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
grep -E '^\| FASTTAP-' "$OUT/results.md"
exit 0

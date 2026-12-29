#!/usr/bin/env bash
# KeyPort markdown link rows (adb on an emulator). Usage: md_link_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THE SIGNAL IS THE FOREGROUND ACTIVITY
#   MdPiece has carried a link's url since the flattener was written and the pane never made it tappable, so a
#   README's links were decoration on the one device where tapping is the only way to follow one. The feature is
#   a tap that does something, so the row watches what the tap did rather than what the screen looked like: an
#   http link hands off to a browser and the resumed activity is no longer KeyPort. That is a surface the app
#   produces only when the link worked, and a pane that draws the link and ignores the touch cannot satisfy it.
#
#   The second row is the other half of "name it rather than go silently dead": a link the preview cannot open
#   (ftp://) must leave the app where it was and alive. The explanation is a toast, which no dump carries
#   reliably, so the row asserts the state and says in its own text that the explanation is not what it measures.
#
#   No binary fixture: the markdown is two links and nothing else.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
TXT_WAIT=0.7   # this driver waited 0.7 before the lib existed; the number is kept here
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_pick_root(): a picker row, read on both sides
. "$(dirname "$0")/lib/screen.inc.sh"   # tapt_effect(): the tap, and the screen read that proves it landed
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_finish_grant(): the grant's last steps, with the read-back
. "$(dirname "$0")/lib/logcount.inc.sh"   # dev_bytes(): a device byte count that can say it was not taken
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# lib_closure_check NAMED THIS MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS: the lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time.
. "$(dirname "$0")/lib/rows.inc.sh"     # resn(): the one shared NO-SIGNAL emitter text_attrs_row() calls
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
goto()  { ctrl g; txt "$1"; key enter; sleep 1; }   # goto.line, the same helper the other row scripts define for themselves
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
alive() { adb shell pidof $PKG >/dev/null; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"   # crashed(): row_cells calls it on every cell and nothing else defines it
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"   # the all-files grant the picker needs
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_tap(): the node reader, quote-aware
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
descs() { dump "$1" | grep -o 'content-desc="[^"]*"' | sed 's/content-desc="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# the tree is a toggle, so pressing Ctrl+B blindly inverts it: read the state first, as the other rows do
tree_open() { dump tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
want_open() { tree_open || { ctrl b; sleep 1; }; return 0; }
# THE TAP READER IS THE LIBRARY'S. This file carried its own `<node [^>]*>` parse, which stops at the first '>' -
# and a markdown document's own text holds those, so a node whose text or description carried one parsed as if it
# carried nothing. window_lint refused it, correctly; text_attrs_tap() is the quote-aware reader that replaces it.
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
tapt() { dump "$1" >/dev/null 2>&1; tap_text "$1" "$2"; }

# The fixture: a markdown file whose two links are the two answers that matter - one that opens something and
# one that cannot be opened. No image, no binary, nothing to generate.
printf '# Links\n\n[example](https://example.com/)\n\n[gone](ftp://x.io/a)\n' > "$OUT/notes.md"
echo "== fixture on the host:"; ls -l "$OUT/notes.md" 2>&1
if [ ! -s "$OUT/notes.md" ]; then
  echo "| MD-LINK-CONTROL | the fixture markdown exists on the runner | FAIL | the generator wrote no notes.md; no row below it can mean anything |" >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; exit 1
fi

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell mkdir -p /sdcard/Documents/kpproj
adb push "$OUT/notes.md" /sdcard/Documents/kpproj/notes.md >/dev/null
adb shell am force-stop com.google.android.documentsui; fresh clear

if ! dev_bytes /sdcard/Documents/kpproj/notes.md; then DEV_MD=0; DEV_WHY="$LC_WHY"; else DEV_MD=$LC_N; DEV_WHY=""; fi
if [ -n "$DEV_WHY" ]; then
  resn MD-LINK-FIXTURE "precondition, read from the device: notes.md is on the device with bytes in it" "$DEV_WHY"
else
  res MD-LINK-FIXTURE "precondition, read from the device: notes.md is $DEV_MD bytes there. Every row below is conditional on it" $([ "$DEV_MD" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "see the ls output in this run's log"
fi

# THE PICKER IS CHECKED BEFORE THE FOLDER IS GRANTED, not inferred afterwards from the arms. Run 51751167474 pressed
# "USE THIS FOLDER" while the picker was still at the root of storage - mdl-preview.png from that run is
# sdk_gphone64_x86_64 with "Can't use this folder - To protect your privacy, choose another folder" and a Files ANR
# dialog over it - so the grant never reached kpproj, notes.md was never opened and the preview never drew. The three
# rows below then judged the FTP refusal on a screen that carried no links at all. md-snippet has carried this guard
# since run 51053153126 for the same reason; this script is the one that did not.
PICK_STATE=none
for try in 1 2 3; do
  PICK_SINCE=$(saf_since)   # taken BEFORE the chord: an earlier open in this run must not answer for this grant
  cshift o; sleep 12
  dismiss_anr anrw 4
  picker_pick_root pk '^Documents$'; picker_pick_root pk '^kpproj$'; sleep 2   # both rows read the picker on either side
  dump picker >/dev/null 2>&1
  # THE PICKER DUMP IS THE INSTRUMENT, AND A MISSING DUMP IS NOT A REFUSAL. Both counts below read $OUT/picker.xml
  # through a command that tolerates a missing file, so a dump that was never written gives 0 for "kpproj" and 0 for
  # the refusal - which this row would then read as "not inside and not refused" and judge the picker on nothing at
  # all. The file is tested before it is counted, and a run where it is absent says so by name instead of judging.
  IN_PICK=0; REFUSED=0; PICK_DUMP=""
  if [ -s "$OUT/picker.xml" ]; then
    IN_PICK=$(grep -o 'text="kpproj"' "$OUT/picker.xml" | wc -l)
    REFUSED=$(grep -o 'Can.t use this folder' "$OUT/picker.xml" | wc -l)
  else
    PICK_DUMP="the picker dump this row reads was not written ($OUT/picker.xml, attempt $try), so neither 'kpproj' nor the refusal was read"
  fi
  if [ "$IN_PICK" -ge 1 ] && [ "$REFUSED" = 0 ]; then
    PICK_STATE=inside
    saf_finish_grant kpproj "${PICK_SINCE:-0}" safopen || SAF_OPEN_WHY="$SAF_WHY"
  elif [ "$REFUSED" -ge 1 ]; then
    PICK_STATE=refused
  fi
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
if [ -n "$PICK_DUMP" ] && [ "$PICK_STATE" != inside ]; then
  resn MD-LINK-PICKER "the folder grant is taken inside kpproj, not at the root of storage" "$PICK_DUMP on $try attempt(s); nothing was measured, so this is the harness and not the grant - see the picker screenshots"
else
  res MD-LINK-PICKER "the folder grant is taken inside kpproj, not at the root of storage: the picker dump carries 'kpproj' and does not carry Android's 'Can't use this folder' refusal, read before 'USE THIS FOLDER' is pressed. Run 51751167474 pressed it at the root, was refused, and the Files app then hung on an ANR dialog, so the rows below reported on a screen the fixture never reached" $([ "$PICK_STATE" = inside ] && echo 1 || echo 0) "picker state: $PICK_STATE (kpproj nodes: ${IN_PICK:-0}, refusal: ${REFUSED:-0}); see $OUT/picker.xml"
fi

# A ROUTE THAT NEVER GOT INSIDE kpproj MEASURES THE PICKER, so the three rows below say that by name instead of judging
# links on a screen that has none.
if [ "$PICK_STATE" != inside ]; then
  resn MD-LINK-CONTROL "control: the preview shows both links as their own text" "the folder grant never reached kpproj (picker state '$PICK_STATE'), so notes.md was never opened and the preview never drew: nothing was measured. Not a product finding - see MD-LINK-PICKER"
  resn MD-LINK-OPENS "tapping the http link leaves the app for a browser" "the folder grant never reached kpproj (picker state '$PICK_STATE'), so there was no link on screen to tap. Not a product finding - see MD-LINK-PICKER"
  resn MD-LINK-UNSUPPORTED "tapping a link the preview cannot open (ftp://) leaves the app where it was and does not kill it" "the folder grant never reached kpproj (picker state '$PICK_STATE'), so there was no link on screen to tap and the app's survival says nothing about the refusal. Not a product finding - see MD-LINK-PICKER"
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 1
fi
want_open
tapt_effect tree '^kpproj$' >/dev/null 2>&1; sleep 1
tapt_effect tree '^notes\.md$'; [ $? = 2 ] && tapt_effect tree 'notes'; sleep 3
cshift v; sleep 5; shot mdl-preview; texts mdl-preview >/dev/null
# OCCURRENCE COUNTS, not line counts: a uiautomator dump is ONE line, so `grep -c` here returns 1 for one match and
# 1 for fifty - a number that can never be anything but 0 or 1. single_line_count_check refused it in the tree it
# landed in, correctly: `grep -o | wc -l` counts matches and can tell the difference.
HAS_EX=$(grep -o 'text="example"' "$OUT/mdl-preview.xml" | wc -l)
HAS_GONE=$(grep -o 'text="gone"' "$OUT/mdl-preview.xml" | wc -l)
res MD-LINK-CONTROL "control: the preview shows both links as their own text - 'example' ($HAS_EX) and 'gone' ($HAS_GONE) - so the taps below have something to hit" $([ "$HAS_EX" -ge 1 ] && [ "$HAS_GONE" -ge 1 ] && echo 1 || echo 0) "see mdl-preview.png"

# THE TAP THAT MUST LEAVE THE APP: an http link is handed to the browser, so the resumed activity is no longer
# KeyPort. That is the surface the app produces when the link worked - not a toast, not a screenshot.
BEFORE=$(fgsnap focus | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
tapt_effect mdl-preview '^example$'; sleep 6
AFTER=$(fgsnap focus | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
LEFT=$(echo "$AFTER" | grep -q 'app.keyport.ide' && echo 0 || echo 1)
res MD-LINK-OPENS "tapping the http link leaves the app for a browser: resumed before '$BEFORE', after '$AFTER'. KeyPort still resumed would mean the tap did nothing" $([ "$LEFT" = 1 ] && [ -n "$AFTER" ] && echo 1 || echo 0) "see mdl-preview.png"

# and back, then the link that cannot be opened: the app must stay, say why, and not die
adb shell input keyevent 4; sleep 3
tapt_effect mdl-preview '^gone$'; sleep 4
AFTER2=$(fgsnap focus | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r')
STAY=$(echo "$AFTER2" | grep -q 'app.keyport.ide' && echo 1 || echo 0)
res MD-LINK-UNSUPPORTED "tapping a link the preview cannot open (ftp://) leaves the app where it was ('$AFTER2') and does not kill it - a dead link that looks live must at least say so rather than crash" $([ "$STAY" = 1 ] && echo 1 || echo 0) "see the resumed-activity line above"


# ===== MARKDOWN FEATURE COMMANDS (2026-12-26 features, report 2026-12-26-584e5f3.md) =====
# Rows for the five markdown commands that landed with the markdown block. Each drives the palette command and judges
# the app's own log id (mdhtml.copy / mdhtml.export / mdtoc / mdrename / mdlink.check) or the saved file.
mdmark() { MDMK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0); }
mdtail() { tail -n +$((MDMK + 1)) "$OUT/logcat-full.txt" 2>/dev/null; }
mdpal() { # id  command ; 0 when the palette opened and the command was submitted
  cshift p; sleep 2
  local i ok=0
  for i in 1 2 3 4 5; do texts "$1" | grep -qE '^> ?$' && { ok=1; break; }; sleep 1; done
  [ "$ok" = 1 ] || { key esc; return 1; }
  txt "$2"; sleep 1; key enter; sleep 2; return 0
}
printf '# Title\n\n## First Heading\n\n[jump to first](#first-heading)\n\n[ok](https://example.com/)\n\n[dead](missing.md)\n\n## Second Heading\n' > "$OUT/mdrows.md"
adb push "$OUT/mdrows.md" /sdcard/Documents/kpproj/mdrows.md >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/mdrows.md >/dev/null 2>&1; sleep 2
want_open
# 2 IS "NOTHING WAS PRESSED" AND 1 IS "THE PRESS DID NOTHING": only the first one is the looser pattern's business.
  tapt_effect tree '^mdrows\.md$' >/dev/null 2>&1; [ $? = 2 ] && tapt_effect tree 'mdrows' >/dev/null 2>&1; sleep 3

# MD-COPY-HTML: palette command on the open markdown document logs the exported document size.
mdmark
if mdpal mdh1 'Markdown: Copy HTML'; then
  sleep 2; CL=$(mdtail | grep -o 'mdhtml.copy chars=[0-9]*' | tail -1)
  res MD-COPY-HTML "Copy HTML exports the document from the same parse the preview draws: the app logged '$CL'" \
    $([ -n "$CL" ] && echo 1 || echo 0) "logcat-full.txt mdhtml.copy line; mdrows.md"
else
  resn MD-COPY-HTML "Copy HTML exports the document from the same parse the preview draws" "the palette did not open or the command row was not found, so nothing was typed"
fi

# MD-INSERT-TOC: the list is inserted into the document; proof is the log id and the saved file.
mdmark
if mdpal mdh2 'Markdown: Insert Table of Contents'; then
  sleep 2; TL=$(mdtail | grep -o 'mdtoc.done[^,]*' | tail -1); TB=$(mdtail | grep -c 'mdtoc.build changed=true')
  ctrl s; sleep 4; TOCF=$($ADB exec-out cat /sdcard/Documents/kpproj/mdrows.md 2>/dev/null | tr -d '\r')
  printf '%s\n' "$TOCF" > "$OUT/mdrows-toc.md"
  TOCOK=$(printf '%s\n' "$TOCF" | grep -cE '^[-*] \[First Heading\]\(#')
  res MD-INSERT-TOC "Insert Table of Contents builds the list from the preview's own anchors: mdtoc.build changed=true ($TB), mdtoc.done logged ('$TL') and the saved file carries a ']-[First Heading](#...)' row ($TOCOK)" \
    $([ "$TB" -ge 1 ] && [ -n "$TL" ] && [ "$TOCOK" -ge 1 ] && echo 1 || echo 0) "mdrows-toc.md; logcat mdtoc lines"
else
  resn MD-INSERT-TOC "Insert Table of Contents builds the list from the preview's own anchors" "the palette did not open or the command row was not found"
fi

# MD-RENAME-HEADING: caret on the heading, palette command, replace the preset with 'Intro', Enter; the log names links kept.
mdmark
read -r MDHL _ <<<"$(grep -n '^## First Heading$' "$OUT/mdrows.md" | head -1 | cut -d: -f1)"
goto "${MDHL:-3}"; sleep 1
if mdpal mdh3 'Markdown: Rename Heading...'; then
  sleep 2; texts mdh3 >/dev/null 2>&1
  key enter; sleep 1
  ctrl a; sleep 0.5; txt 'Intro'; sleep 1; key enter; sleep 3
  RL=$(mdtail | grep -o 'mdrename changed=[a-z]* links=[0-9]*' | tail -1)
  res MD-RENAME-HEADING "Rename Heading renames the heading under the caret and keeps every link that named it: the app logged '$RL' (expect changed=true links=1)" \
    $([ "$RL" = 'mdrename changed=true links=1' ] && echo 1 || echo 0) "logcat-full.txt mdrename line; mdrows.md"
else
  resn MD-RENAME-HEADING "Rename Heading renames the heading under the caret and keeps every link that named it" "the palette did not open or the command row was not found"
fi

# MD-LINK-CHECK: the dead relative link is named by line; the app logs checked / broken / skipped.
mdmark
if mdpal mdh4 'Markdown: Check Links'; then
  sleep 2; LK=$(mdtail | grep -o 'mdlink.check checked=[0-9]* broken=[0-9]* skipped=[0-9]*' | tail -1)
  LKB=$(printf '%s' "$LK" | sed -n 's/.*broken=\([0-9]*\).*/\1/p')
  res MD-LINK-CHECK "Check Links names the dead link by line: the app logged '$LK' (broken >= 1 for missing.md)" \
    $([ -n "$LK" ] && [ "${LKB:-0}" -ge 1 ] && echo 1 || echo 0) "logcat-full.txt mdlink.check line; mdrows.md"
else
  resn MD-LINK-CHECK "Check Links names the dead link by line" "the palette did not open or the command row was not found"
fi

# MD-EXPORT-HTML: a document with no relative targets is written beside the markdown; the log and the file are the proof.
printf '# Export\n\nJust text and [a site](https://example.com/).\n' > "$OUT/mdexport.md"
adb push "$OUT/mdexport.md" /sdcard/Documents/kpproj/mdexport.md >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/mdexport.md >/dev/null 2>&1; sleep 2
adb shell rm -f /sdcard/Documents/kpproj/mdexport.html
tapt_effect tree '^mdexport\.md$' >/dev/null 2>&1; [ $? = 2 ] && tapt_effect tree 'mdexport' >/dev/null 2>&1; sleep 3
mdmark
if mdpal mdh5 'Markdown: Export HTML...'; then
  sleep 3; EL=$(mdtail | grep -o "mdhtml.saved to=beside name='[^']*'" | tail -1)
  EF=$(adb shell ls /sdcard/Documents/kpproj/mdexport.html 2>/dev/null | tr -d '\r')
  res MD-EXPORT-HTML "Export HTML writes the file beside the markdown when no relative target needs asking about: logged '$EL' and the device file exists ('$EF')" \
    $([ -n "$EL" ] && [ -n "$EF" ] && echo 1 || echo 0) "logcat mdhtml.saved line; /sdcard/Documents/kpproj/mdexport.html"
else
  resn MD-EXPORT-HTML "Export HTML writes the file beside the markdown" "the palette did not open or the command row was not found"
fi
# and when relative targets exist, the dialog ASKS before writing: the title 'Export HTML' + 'Save beside it' buttons.
printf '# Export Ask\n\n![pic](pic.png)\n' > "$OUT/mdexport.md"
adb push "$OUT/mdexport.md" /sdcard/Documents/kpproj/mdexport.md >/dev/null
adb shell rm -f /sdcard/Documents/kpproj/mdexport.html
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/mdexport.md >/dev/null 2>&1; sleep 2
want_open; ctrl w; sleep 2; tapt tree '^mdexport\.md$' >/dev/null 2>&1 || tapt tree 'mdexport'; sleep 3
mdmark
if mdpal mdh6 'Markdown: Export HTML...'; then
  sleep 3; texts mdh6 >/dev/null 2>&1; AD=$(grep -o 'text="Export HTML"' "$OUT/mdh6.xml" 2>/dev/null | wc -l); ASK=$([ -s "$OUT/mdh6.xml" ] && [ "$AD" -ge 1 ] && grep -q 'Save beside it' "$OUT/mdh6.xml" && echo 1 || echo 0)
  NW=$(adb shell ls /sdcard/Documents/kpproj/mdexport.html 2>/dev/null | tr -d '\r')
  res MD-EXPORT-HTML-ASK "with relative targets the export asks first: the Export HTML dialog with 'Save beside it' is up ($ASK) and nothing was written yet (file: '${NW:-none}')" \
    $([ "$ASK" = 1 ] && [ -z "$NW" ] && echo 1 || echo 0) "mdh6.xml; logcat mdhtml.export line"
  key esc; sleep 1
else
  resn MD-EXPORT-HTML-ASK "with relative targets the export asks first" "the palette did not open or the command row was not found"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"

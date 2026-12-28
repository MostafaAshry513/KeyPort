#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort F16 markdown-preview rows (adb on an emulator). Usage: f16_preview_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THEY ARE SHAPED THIS WAY
#   F16's acceptance is "Ctrl+Shift+V renders headings, lists, code blocks, tables, links; Esc returns".
#   The parser has 70 checks and the preview model has its own suite, so what was never asserted is that the
#   key opens the pane and that the pane draws those five things. That is a device fact and nothing else.
#
#   THE FIXTURE IS A REAL .md FILE ON THE DEVICE, opened through the tree, and it has to be. It used to be typed into
#   a Ctrl+N buffer, which is named untitled.txt: its scope is plain text, and showPreview refuses anything that is
#   not text.html.markdown with a toast (MainActivity.kt:4893). The pane could never open, so the three rows below it
#   read zero on a build that was working - run 51096543916, where the control's own status line said "Plain text, no
#   grammar for .txt". A fixture the feature refuses to act on is not a fixture.
#
#   The route is the snippet rows' route, guarded the same way: the picker must be inside kpproj with no "Can't use
#   this folder" refusal before the grant is pressed (run 51053153126 pressed it at the root and the Files app hung).
#   kpproj is under DCIM and not under Documents, because Android 11+ refuses Documents and Download as trees: the fixture
#   has to be somewhere the picker will actually grant.
#   The code block is indented rather than fenced because backticks in a device shell command are one quoting layer
#   too many.
#
#   The distinguishing signal is the raw text: in the editor the heading line reads "# Heading" and every
#   table line carries a "|". In the preview neither exists, and the words do. F16-PREVIEW-CONTROL records
#   the editor dump BEFORE the key, so a build whose preview never opened cannot pass the three rows below
#   it - the "#" and the "|" would still be there.
#
#   res, resm, dump and fresh are the library's, not this file's: lib/row_cells.inc.sh flattens the cells and
#   carries the app-death and lost-device guards, lib/dump.inc.sh makes a failed dump a named failure instead
#   of an empty screen, lib/ready.inc.sh owns the cold start, and lib/row_window.inc.sh gives crashed() a
#   window that starts at this row. A private copy of any of them is a line the next reader has to review
#   twice, which is why there is none here.
# Keep the decision in one place: the device rows and --self-test call the same functions.
# THE EDITOR'S OWN TEXT, NOT THE WHOLE TREE. Every counter below used to grep the entire dump, so a marker anywhere - a tab
# title, a status line, another pane - was counted as the editor's, and a dump whose editor node was empty could still look
# populated. This reads the one node whose class is the sora editor and answers its text attribute, nothing else (main's
# code-only backlog, item 5: the F16 rows count the whole tree, so the editor looks empty).
edtext() { # dumpname -> the text attribute of the CodeEditor node, empty when the dump has none
  grep -o '<node[^>]*class="io\.github\.rosemoe\.sora\.widget\.CodeEditor"[^>]*>' "$OUT/$1.xml" 2>/dev/null \
    | head -1 | grep -o 'text="[^"]*"' | head -1 | sed 's/^text="//;s/"$//'
}
# A COUNT INSIDE THE EDITOR'S TEXT, with the same meaning the whole-tree grep had for a single node.
edcount() { # dumpname pattern -> how many times the pattern occurs in the editor's own text
  local t; t=$(edtext "$1") || return 0
  [ -n "$t" ] || { echo 0; return 0; }
  printf '%s' "$t" | grep -o -- "$2" | wc -l
}

anchor_miss_ok() { # top, late, alive
  [ "$1" -ge 1 ] && [ "$2" -eq 0 ] && [ "$3" = 1 ]
}
anchor_emoji_ok() { # emoji after emoji tap, plain after emoji tap, plain after plain tap, emoji after plain tap
  [ "$1" -ge 1 ] && [ "$2" -eq 0 ] && [ "$3" -ge 1 ] && [ "$4" -eq 0 ]
}

# AT FILE SCOPE, NOT INSIDE THE --self-test BRANCH. It was written nested in the branch, which bash accepts and which
# helper_defs_check cannot see: the checker reads a definition as a name at the start of a line, so a call to it read as
# a call to nothing and the patch would have landed a script with a dead call in it. One definition, visible to the
# checker and to any future caller.
expect_anchor_verdict() { # name expected fn args...
  local name=$1 expected=$2 actual=0
  shift 2
  if "$@"; then actual=1; fi
  if [ "$actual" = "$expected" ]; then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL %s: got %s, expected %s\n' "$name" "$actual" "$expected" >&2
    failed=1
  fi
}

if [ "${1:-}" = --self-test ]; then
  failed=0
  expect_anchor_verdict 'emoji: both taps reach their own heading' 1 anchor_emoji_ok 1 0 1 0
  expect_anchor_verdict 'emoji: stripped hyphen lands on the plain heading' 0 anchor_emoji_ok 0 1 1 0
  expect_anchor_verdict 'emoji: neither tap moves' 0 anchor_emoji_ok 0 0 0 0
  expect_anchor_verdict 'emoji: both taps land on the emoji heading' 0 anchor_emoji_ok 1 0 0 1
  expect_anchor_verdict 'emoji: first tap shows neither body' 0 anchor_emoji_ok 0 0 1 0
  expect_anchor_verdict 'emoji: first tap still shows the plain body' 0 anchor_emoji_ok 1 1 1 0
  expect_anchor_verdict 'emoji: second tap shows neither body' 0 anchor_emoji_ok 1 0 0 0
  expect_anchor_verdict 'emoji: second tap still shows the emoji body' 0 anchor_emoji_ok 1 0 1 1
  expect_anchor_verdict 'miss: the pane stays at the top and the app lives' 1 anchor_miss_ok 1 0 1
  expect_anchor_verdict 'miss: a bad fragment jumps to a later section' 0 anchor_miss_ok 0 1 1
  expect_anchor_verdict 'miss: the app dies after the dump' 0 anchor_miss_ok 1 0 0
  expect_anchor_verdict 'miss: nothing remains on screen' 0 anchor_miss_ok 0 0 1
  expect_anchor_verdict 'miss: a late section appears alongside the top marker' 0 anchor_miss_ok 1 1 1
  exit "$failed"
fi

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/logcount.inc.sh"   # dev_bytes(): a device byte count that can say it was not taken
APK=$(apk_arg "$@") || exit 2
# OUT IS THE SECOND ARGUMENT, AND AN EXPORTED OUT IS THE DEFAULT. It used to be ${2:-qa-out}, so `OUT=/tmp/x bash
# f16_preview_rows.sh apk` put the results in ./qa-out and said nothing - a parameter that looks like it works and does not
# (same family as the other defects main named on 28 Dec). Now an exported OUT is honoured when no second argument is given,
# and the script prints where it is writing so the reader never has to guess.
OUT=${2:-${OUT:-qa-out}}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"; echo "== writing to $OUT"   # so a reader never has to guess where the ledger went
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }   # single-quoted for the device shell: ( ) & ; < > | are literal
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
alive() { adb shell pidof $PKG >/dev/null; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"        # dump(): a failed dump is a named failure, not an empty screen
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"  # crashed(): the log window this row owns
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm()
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"        # resn(): NO-SIGNAL with its cause named, for a row that measured nothing
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"       # fresh(): the cold start, bounded by time and able to fail
# tapt_effect(): the tap helper that dumps before, taps, dumps after and compares md5 - 0 changed, 1 unchanged, 2 unreadable,
# with TAP_EFFECT_WHY separating the tool's failure from the product's. ONE helper, not a second copy: two of them would replace
# each other on main and whichever landed second would erase the first (main, 28 Dec 2026).
. "$(cd "$(dirname "$0")" && pwd)/lib/screen.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"         # crashed(): row_cells calls it on every cell and nothing else defines it
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"     # the all-files grant the picker needs
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"  # text_attrs_tap(): the node readers
. "$(cd "$(dirname "$0")" && pwd)/lib/download_fixture.inc.sh"   # fixture_push(): the fixture leaves when the leg does
. "$(cd "$(dirname "$0")" && pwd)/lib/saf_picker_state.inc.sh"   # picker_state(): a refusal on screen is not a listing

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# The status line is "<language>  Ln x, Col y" (StatusLine.text(Syntax.languageName(...), cursorText, ...)), so the
# language is everything before "Ln". A row that does not check which language came up measures whatever buffer won.
status_node() { texts "$1" | grep -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
editor_lang() { status_node "$1" | sed -E 's/[[:space:]]*Ln [0-9]+, Col.*$//'; }
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
# THE RIGHT EDGE OF A NODE, by its exact text. A presence grep cannot see a column that is drawn past the right edge of
# the screen, and that is exactly the failure this reader exists for: prints the right edge in pixels, or "none".
right_edge() { # xml word
  python3 - "$1" "$2" <<'PYX'
import html, re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
want = sys.argv[2]
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(r' text="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if t and b and html.unescape(t.group(1)) == want:
        print(b.group(3)); sys.exit(0)
print("none")
PYX
}

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
fresh

# THE FIXTURES ARE FILES, and they are written on the host so the markdown in them is exactly what a user would write.
# Two of them: the short one for the five block types, and a long one for the scroll row, which cannot measure a
# position on a document that never fills a screen.
printf '# Heading\n- item one\n\n    code line\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n\n[link](https://x.io)\n' > "$OUT/f16.md"
{ printf '# Long\n\n'; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24; do printf '## section %s\n\n' "$i"; done; } > "$OUT/f16long.md"
# THE TABLE FIXTURE has four columns with a distinct word in each. Every cell used to be a fixed 110dp wide, so on a
# phone the fourth column lay past the pane's right edge and nothing could scroll to it: the author's fourth column was
# unreadable. Four words, four columns, one row, so the row below can name which one left the screen.
printf '# Table\n\n| alpha | bravo | charlie | delta |\n| --- | --- | --- | --- |\n| one | two | three | four |\n' > "$OUT/f16table.md"
# THE COMMENT FIXTURE carries an authoring note, the shape a template README opens with, and a task item AFTER it - so
# the row can also show that blanking the note did not move the line the checkbox ticks.
printf '# Comments\n\n<!-- a note to the author\nspanning two lines -->\n\nReal words after the note.\n\n- [ ] boxed item\n' > "$OUT/f16comment.md"
# THE FILLER BETWEEN THE SECTIONS IS LOAD-BEARING. The second assertion reads that the emoji section is NOT on screen
# after a jump to the plain heading, and with four short paragraphs between them the emoji body marker sat five items
# below the top of the pane - on a phone that is the same screen, so a CORRECT build would have reded the row. Sixteen
# paragraphs put it well past a screenful.
# THE EMOJI FIXTURE PUTS THE PLAIN HEADING FIRST ON PURPOSE. GitHub slugs a heading whose title starts with an emoji as
# "-utilities" (the emoji is dropped and the space after it becomes a hyphen, nothing trims it), and a build that trimmed
# that hyphen would resolve "#-utilities" to the FIRST heading whose trimmed slug matches - the plain "## Utilities"
# above it. So the wrong build lands on the plain section and the row reads the body marker it must not.
printf '# Anchors\n\n[jump to the emoji heading](#-utilities)\n\n## Utilities\n\nplain body marker\n\nfiller line 1\n\nfiller line 2\n\nfiller line 3\n\nfiller line 4\n\nfiller line 5\n\nfiller line 6\n\nfiller line 7\n\nfiller line 8\n\nfiller line 9\n\nfiller line 10\n\nfiller line 11\n\nfiller line 12\n\nfiller line 13\n\nfiller line 14\n\nfiller line 15\n\nfiller line 16\n\n## \xf0\x9f\x94\xa8 Utilities\n\nemoji body marker\n\n[plain spelling](#utilities)\n' > "$OUT/f16emoji.md"
# THE ANCHOR FIXTURE has a table of contents at the top and its target twenty sections down, with a paragraph under each
# heading so the two cannot both be on one screen. A jump that does nothing and a jump that works are therefore told
# apart by what is on screen afterwards, not by whether the pane moved at all.
{ printf '# Contents\n\n[jump to twenty](#section-20)\n\n[jump nowhere](#no-such-heading)\n\n'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24; do
    printf '## section %s\n\nbody of section %s, one line of prose so the heading above it is not the whole screen.\n\n' "$i" "$i"
  done; } > "$OUT/f16anchor.md"
echo "== fixtures on the host:"; ls -l "$OUT/f16.md" "$OUT/f16long.md" "$OUT/f16anchor.md" "$OUT/f16table.md" "$OUT/f16comment.md" "$OUT/f16emoji.md" 2>&1
# THE FIXTURES LIVE IN DCIM, BECAUSE THE ROWS REACH THEM THROUGH THE PICKER. Android 11+ refuses /sdcard/Documents and
# /sdcard/Download as a tree: the picker draws "Can't use this folder" where kpproj's contents would be, the grant is never
# pressed, and every row below abstains with opened=0 and an empty status line - which is what happened on 2026-12-28, with
# the renderer never asked. DCIM is grantable and the provider reads the filesystem directly, so the fixture is a real file
# in a real tree. The push goes through lib/download_fixture.inc.sh with that root, so it is also removed when the leg exits
# - a leftover kpproj is the shape that once made the device box read a dialog as a pass.
F16_ROOT=/sdcard/DCIM
F16_DIR=$F16_ROOT/kpproj
adb shell mkdir -p "$F16_DIR"
fixture_push "$OUT/f16.md" kpproj/f16.md "$F16_ROOT" || true
fixture_push "$OUT/f16long.md" kpproj/f16long.md "$F16_ROOT" || true
fixture_push "$OUT/f16anchor.md" kpproj/f16anchor.md "$F16_ROOT" || true
fixture_push "$OUT/f16table.md" kpproj/f16table.md "$F16_ROOT" || true
fixture_push "$OUT/f16comment.md" kpproj/f16comment.md "$F16_ROOT" || true
fixture_push "$OUT/f16emoji.md" kpproj/f16emoji.md "$F16_ROOT" || true
# THE PRECONDITION IS A MEASUREMENT OR IT IS NOT A PRECONDITION: adb failing, the file being absent, wc failing and a truly
# empty file all used to reach the row as 0 bytes there, and the row then reds on its own instrument.
if ! dev_bytes "$F16_DIR/f16.md"; then DEV_MD=0; DEV_WHY="$LC_WHY"; else DEV_MD=$LC_N; DEV_WHY=""; fi
if ! dev_bytes "$F16_DIR/f16long.md"; then DEV_LONG=0; DEV_LONG_WHY="$LC_WHY"; else DEV_LONG=$LC_N; DEV_LONG_WHY=""; fi
if [ -n "$DEV_WHY$DEV_LONG_WHY" ]; then
  resn F16-PREVIEW-FIXTURE "precondition, read from the device: both fixtures are on the device with bytes in them" "${DEV_WHY:-$DEV_LONG_WHY}"
else
  res F16-PREVIEW-FIXTURE "precondition, read from the device: f16.md is $DEV_MD bytes there and f16long.md is $DEV_LONG, so the rows below have a file to open" $([ "$DEV_MD" -gt 0 ] && [ "$DEV_LONG" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "see the ls output in this run's log"
fi

# OPEN A .md THROUGH THE TREE, with the folder grant guarded: the picker must be inside kpproj and must not be showing
# Android's refusal before the grant is pressed, or the Files app hangs and every row after it measures nothing.
# THE PICKER OPENS WHERE IT LAST WAS, AND THAT CAN BE A LOCATION THE OS REFUSES - a run whose last grant came from
# Download reopens inside it. So the first screen is backed out of, twice at most, before DCIM is looked for: a refusal the
# leg can walk out of is a waypoint and never a row, and the guard below still refuses to press USE THIS FOLDER on one.
open_md() { # $1 = file name as a regex, $2 = text that must appear in the editor once it is open
  local try k j inp ref
  for try in 1 2 3; do
    cshift o; sleep 12
    dismiss_anr anrw 4
    for k in 1 2; do
      dump picker >/dev/null 2>&1
      [ "$(picker_state "$OUT/picker.xml")" = REFUSED ] || break
      key back; sleep 2   # the shared key map's [back]=4, so the press is the same one every other row sends
    done
    tapt a '^DCIM$'; sleep 2; tapt b '^kpproj$'; sleep 2
    dump picker >/dev/null 2>&1
    inp=$(grep -o 'text="kpproj"' "$OUT/picker.xml" 2>/dev/null | wc -l)
    ref=$(grep -o 'Can.t use this folder' "$OUT/picker.xml" 2>/dev/null | wc -l)
    if [ "$inp" -lt 1 ] || [ "$ref" -ne 0 ]; then continue; fi
    tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
    for k in 1 2 3; do
      dump tree >/dev/null 2>&1
      # A TAP THAT DID NOT CHANGE THE SCREEN IS THE TOOL'S FACT, NOT THE PRODUCT'S. tapt_effect returns 1 for it and 2 when the
      # screen could not be read, and TAP_EFFECT_WHY separates the two; the reason is carried out of here so the row can say
      # what happened instead of "did not open as a markdown buffer" (28 Dec 2026, 15 rows that night).
      if grep -q "text=\"$1\"" "$OUT/tree.xml"; then
        tapt_effect tree "^$1\$" || { OPEN_MD_WHY="$TAP_EFFECT_WHY"; return 1; }
      else
        # THE FILE'S ROW HAS TO EXIST BEFORE IT CAN BE TAPPED. On 28 Dec 2026 the tree dump carried kpproj and none of its
        # files (the folder was collapsed), so this branch tapped ^kpproj$ and stopped - a tap on the folder cannot open the
        # file, the screen never changed, and the row blamed the product. The folder tap is now followed by a fresh dump and,
        # when the file's row has appeared, a tap on it; only when it still is not there does the loop go round again.
        tapt_effect tree '^kpproj$' || { OPEN_MD_WHY="$TAP_EFFECT_WHY"; return 1; }
        sleep 1
        dump tree-open >/dev/null 2>&1
        if grep -q "text=\"$1\"" "$OUT/tree-open.xml"; then
          tapt_effect tree-open "^$1\$" || { OPEN_MD_WHY="$TAP_EFFECT_WHY"; return 1; }
        else
          OPEN_MD_WHY="the tree did not list $1 after the folder row was tapped (tree.xml and tree-open.xml)"
          continue
        fi
      fi
      for j in 1 2 3 4 5 6; do
        texts ed-open-$try-$k >/dev/null 2>&1
        grep -q "text=\"[^\"]*$2" "$OUT/ed-open-$try-$k.xml" && return 0
        sleep 1
      done
    done
  done
  return 1
}

OPENED=0; open_md 'f16\.md' 'Heading' && OPENED=1
shot f16-before; texts f16-before >/dev/null
LANG_MD=$(editor_lang f16-before)
res F16-PREVIEW-FILE "the fixture is open and it is a MARKDOWN buffer before anything is pressed: the editor carries the fixture ($OPENED) and the status line reads '$LANG_MD'. A Ctrl+N buffer is untitled.txt, which showPreview refuses with a toast, so a plain-text buffer has to fail here by name rather than produce four zeros below" $([ "$OPENED" = 1 ] && [ "$LANG_MD" = "Markdown" ] && echo 1 || echo 0) "see f16-before.png; status: $(status_node f16-before)"
# EVERY COUNT BELOW IS AN OCCURRENCE COUNT. A uiautomator dump is ONE LINE, so `grep -c` on it returns 1 for a
# screen with one match and 1 for a screen with fifty - a number that can only be 0 or 1. `grep -o PAT | wc -l` counts
# matches. These are presence/absence assertions (-ge 1, -eq 0), so no verdict changes; what changes is that the reader
# can now tell a word drawn twice from a word drawn once.
#
# ALL THIRTEEN CALL SITES IN THIS FILE ARE FIXED, not the seven single_line_count_check can see, because THE DEFECT IS
# THE CALL AND NOT THE CHECKER'S VISIBILITY. The three the lint cannot see are `grep -c 'text="[^"]*|'`, whose pattern
# contains a pipe: the lint's GREP_C capture excludes `|` and so stops matching before the flags, and the site is
# invisible to it. If you are reading this in a month and wondering why those three lines changed when no checker
# named them, that is why - do not read their absence from a lint report as evidence that they were ever correct.
# THE READER MUST MATCH THE WAY THE EDITOR PUBLISHES ITS TEXT, and run 51096543916 showed it did not: the status line
# read "Ln 10, Col 25" - the whole fixture was in the buffer - while an EXACT grep for text="# Heading" found nothing and
# a SUBSTRING grep for a "|" found one node. That is what a single node carrying the whole buffer looks like from here,
# and every exact grep in this file would fail against it while the substring ones pass. So the presence greps are
# substrings, and the first nodes are printed in the cell: the next reader should be able to see the shape of the dump
# rather than infer it from four zeros.
RAW_H=$(edcount f16-before '# Heading')
NODES=$(texts f16-before | head -3 | cut -c1-60 | tr '\n' ' ')
RAW_P=$(edcount f16-before '|')
RAW_ST=$(status f16-before)
res F16-PREVIEW-CONTROL "control: before the key the editor holds the raw markdown - the '# Heading' line is in the dump ($RAW_H) and a table line carries '|' ($RAW_P), status '$RAW_ST'" $([ "$RAW_H" -ge 1 ] && [ "$RAW_P" -ge 1 ] && echo 1 || echo 0) "see f16-before.png; first nodes: ${NODES:-none}"

cshift v; sleep 4; shot f16-preview; texts f16-preview >/dev/null
HASH=$(edcount f16-preview '# Heading')
HEAD=$(grep -o 'text="[^"]*Heading' "$OUT/f16-preview.xml" | wc -l)
PIPE=$(edcount f16-preview '|')
res F16-PREVIEW-HEADING "Ctrl+Shift+V renders the heading: the 'Heading' node is present ($HEAD) and the '#' is gone ($HASH, expect 0)" $([ "$HEAD" -ge 1 ] && [ "$HASH" -eq 0 ] && echo 1 || echo 0) "see f16-preview.png"

ITEM=$(grep -o 'text="item one"' "$OUT/f16-preview.xml" | wc -l); DASH=$(grep -o 'text="- item one"' "$OUT/f16-preview.xml" | wc -l)
CODE=$(grep -o 'text="code line"' "$OUT/f16-preview.xml" | wc -l)
CELL1=$(grep -o 'text="1"' "$OUT/f16-preview.xml" | wc -l); CELLA=$(grep -o 'text="a"' "$OUT/f16-preview.xml" | wc -l)
LINK=$(grep -o 'text="link"' "$OUT/f16-preview.xml" | wc -l); RAWLINK=$(grep -o 'text="\[link\](https://x.io)"' "$OUT/f16-preview.xml" | wc -l)
res F16-PREVIEW-BLOCKS "the pane draws the other four: list item 'item one' ($ITEM, no '- item one' bullet text $DASH), the indented code line ($CODE), table cells ($CELLA 'a', $CELL1 '1') with no '|' anywhere in the pane ($PIPE), link text 'link' ($LINK, no raw URL $RAWLINK)" $([ "$ITEM" -ge 1 ] && [ "$DASH" -eq 0 ] && [ "$CODE" -ge 1 ] && [ "$CELL1" -ge 1 ] && [ "$PIPE" -eq 0 ] && [ "$LINK" -ge 1 ] && echo 1 || echo 0) "see f16-preview.png"

key esc; sleep 2; shot f16-after-esc; texts f16-after-esc >/dev/null
BACK_P=$(grep -o 'text="[^"]*|' "$OUT/f16-after-esc.xml" | wc -l)
BACK_ST=$(status f16-after-esc)
# NON-EMPTINESS IS THIS ROW'S SIGNAL, NOT A LAZY TEST. The app clears cursorText to "" on a doc-less
# editor (MainActivity.kt:2363), so a non-empty status line is what proves that the status bar came back after Esc here. If that
# behaviour changes, revisit this row; do not "tighten" it into a value comparison on its own.
res F16-PREVIEW-ESC "Esc returns to the editor: the raw text is back ('|' in the dump $BACK_P, expect >=1) and the status bar with it ('$BACK_ST')" $([ "$BACK_P" -ge 1 ] && [ -n "$BACK_ST" ] && echo 1 || echo 0) "see f16-after-esc.png"

# ---------- F16-PREVIEW-A11Y ----------
# THE EDITOR MUST LEAVE THE ACCESSIBILITY TREE WHILE THE PREVIEW IS UP, AND COME BACK WHEN IT CLOSES (item
# todo-01MAWXCFK83E00SGMF9N3Q4V5B). The pane draws the document as its own TextViews, and the sora CodeEditor node behind
# it carried the whole buffer - heading, bullets, code line, table rows - so a screen reader read the raw markdown behind
# the rendered preview. MainActivity.applyPreviewA11y() sets IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS while
# preview != null and AUTO in closePreview().
#
# BOTH HALVES ARE ASSERTED, AND THE RESTORE IS THE ONE THAT COSTS MORE. tools/qa/ux2_rows.sh measures the editor's bounds
# from this same node (edbounds(), content-desc="Code editor"); an editor left hidden makes every later row in the session
# read "0 0", which is a broken instrument rather than a product finding. So the row fails if the node is still in the
# preview dump AND if it is missing (or has no bounds) in the dump taken after Esc.
ED_IN_PREVIEW=$(grep -c 'content-desc="Code editor"' "$OUT/f16-preview.xml" 2>/dev/null || true); ED_IN_PREVIEW=${ED_IN_PREVIEW:-0}
ED_AFTER=$(grep -c 'content-desc="Code editor"' "$OUT/f16-after-esc.xml" 2>/dev/null || true); ED_AFTER=${ED_AFTER:-0}
ED_BOX=$(grep -o 'content-desc="Code editor"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/f16-after-esc.xml" 2>/dev/null | head -1)
f16_preview_a11y_ok() { # in-preview count, after-esc count, after-esc bounds
  [ "$1" = 0 ] || { echo 0; return; }
  [ "$2" -ge 1 ] || { echo 0; return; }
  [ -n "$3" ] || { echo 0; return; }
  echo 1
}
res F16-PREVIEW-A11Y "the editor leaves the accessibility tree while the preview is up (content-desc='Code editor' nodes in the preview dump $ED_IN_PREVIEW, expect 0) and comes back with bounds when Esc closes it ($ED_AFTER node(s), bounds '${ED_BOX:-none}')" "$(f16_preview_a11y_ok "$ED_IN_PREVIEW" "$ED_AFTER" "$ED_BOX")" "f16-preview.xml f16-after-esc.xml"

# TWELVE CONSTRUCTS THE RENDERER HANDLES AND NO ROW NAMED. The renderer parses setext headings, thematic breaks,
# fenced code, blockquotes, ordered lists, reference links with their definitions, autolinks, bold/italic/strike,
# inline code spans, hard breaks and raw HTML, and until this fixture every one of them was measured by nothing: the
# suite asserted an ATX heading, a bullet, an indented code line, a table and a link. A build that dropped a blockquote
# or a fence would have kept the gate green.
#
# ONE FIXTURE, ONE CAPTURE, ONE ROW PER CONSTRUCT, AND EVERY ROW READS A STRING ONLY ITS OWN CONSTRUCT PRODUCES. That
# is the rule that makes a shared dump safe: if two rows read the same text, a build that loses one construct reds both
# and the cell cannot say which. The strings were taken from the model, not imagined - MdFlatten on this exact file
# produces a Heading "Setext Title", a Rule, Code "val x = 1", two quoted paragraphs, ordered markers "1." and "2.",
# the flattened inline words, the autolink, the hard break as its own piece, and (with raw HTML in the tree) an Image
# whose alt is "raw picture" - so each row below names a word that appears nowhere else in the file.
#
# WRITTEN WITH A HEREDOC, NOT printf: this fixture is the one that has to carry backticks, and a quoted heredoc keeps
# them literal where a printf format string would need escaping three deep.
cat > "$OUT/f16c.md" <<'F16C'
Setext Title
============

after the setext

---

after the rule

```kotlin
val x = 1
```

> quoted line
>
> > nested quote

1. first
2. second

- plain bullet

**bold** and *italic* and ~~struck~~ and `inline` and [ref link][r1]

<https://x.io/auto>

line with two trailing spaces  
next line

<img src="shot.png" alt="raw picture">

raw<br>break

[r1]: https://x.io/ref
F16C
# THE FIXTURE HAS TO REACH THE DEVICE, AND THIS ONE NEVER DID. Every other fixture above is pushed where it is written;
# f16c.md was written here and then opened by name, so the six rows that read it opened a file that was not on the device
# (plan from main, 28 Dec 2026: one fixture_push line for f16c.md, independent of the a11y fix, because it carries six rows).
fixture_push "$OUT/f16c.md" kpproj/f16c.md "$F16_ROOT" || true
C16=0; open_md 'f16c\.md' 'Setext Title' && C16=1
LANG_C16=$(editor_lang ed)
if [ "$C16" != 1 ] || [ "$LANG_C16" != "Markdown" ]; then
  for id in F16-PREVIEW-SETEXT F16-PREVIEW-RULE F16-PREVIEW-FENCE F16-PREVIEW-QUOTE F16-PREVIEW-ORDERED F16-PREVIEW-REFLINK F16-PREVIEW-AUTOLINK F16-PREVIEW-INLINE F16-PREVIEW-HARDBREAK F16-PREVIEW-RAWHTML; do
    resn $id "the constructs fixture is on screen and its pane drew it" "${OPEN_MD_WHY:+$OPEN_MD_WHY; }f16c.md did not open as a markdown buffer (opened=$C16, status line '$LANG_C16'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
  done
else
  cshift v; sleep 4; shot f16c-preview; texts f16c-preview >/dev/null
  SETEXT=$(grep -o 'text="Setext Title"' "$OUT/f16c-preview.xml" | wc -l)
  SETEXT_MARK=$(grep -o 'text="[^"]*====' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-SETEXT "a setext heading is a heading: 'Setext Title' is drawn ($SETEXT) and the '====' underline is not ($SETEXT_MARK, expect 0). Nothing else in the fixture can produce either string" $([ "$SETEXT" -ge 1 ] && [ "$SETEXT_MARK" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  RULE_MARK=$(grep -o 'text="[^"]*---' "$OUT/f16c-preview.xml" | wc -l)
  AFTER_RULE=$(grep -o 'text="after the rule"' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-RULE "a thematic break is not three hyphens: no node carries '---' ($RULE_MARK, expect 0) and the paragraph below it is drawn ($AFTER_RULE). The row cannot see the drawn divider as text, so what it proves is that the rule did not reach the pane as punctuation and did not eat what follows" $([ "$RULE_MARK" -eq 0 ] && [ "$AFTER_RULE" -ge 1 ] && echo 1 || echo 0) "see f16c-preview.png"

  FENCE_CODE=$(grep -o 'text="val x = 1"' "$OUT/f16c-preview.xml" | wc -l)
  FENCE_MARK=$(grep -o 'text="[^"]*\`\`\`' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-FENCE "a fenced block is code, not its fence: the line 'val x = 1' is drawn ($FENCE_CODE) and no node carries the backtick fence ($FENCE_MARK, expect 0). The existing F16-PREVIEW-BLOCKS row covers only an INDENTED code line, so a build that lost fences passed it" $([ "$FENCE_CODE" -ge 1 ] && [ "$FENCE_MARK" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  QUOTE=$(grep -o 'text="quoted line"' "$OUT/f16c-preview.xml" | wc -l)
  NESTED=$(grep -o 'text="nested quote"' "$OUT/f16c-preview.xml" | wc -l)
  QUOTE_MARK=$(grep -o 'text="[^"]*> quoted line' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-QUOTE "a blockquote is its text, at both depths: 'quoted line' ($QUOTE) and the nested 'nested quote' ($NESTED) are drawn and neither carries its '>' marker ($QUOTE_MARK, expect 0)" $([ "$QUOTE" -ge 1 ] && [ "$NESTED" -ge 1 ] && [ "$QUOTE_MARK" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  ORDERED=$(grep -o 'text="first"' "$OUT/f16c-preview.xml" | wc -l)
  ORDERED_RAW=$(grep -o 'text="1\. first"' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-ORDERED "an ordered list is a list: 'first' is drawn ($ORDERED) and the raw line '1. first' is not ($ORDERED_RAW, expect 0). Every list row in this tree until now was a bullet or a task item" $([ "$ORDERED" -ge 1 ] && [ "$ORDERED_RAW" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  REF=$(grep -o 'text="ref link"' "$OUT/f16c-preview.xml" | wc -l)
  REF_DEF=$(grep -o 'text="[^"]*\[r1\]' "$OUT/f16c-preview.xml" | wc -l)
  REF_URL=$(grep -o 'text="[^"]*https://x\.io/ref' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-REFLINK "a reference link is a link with its text drawn: 'ref link' ($REF), and neither the definition marker '[r1]' ($REF_DEF, expect 0) nor the definition's url ($REF_URL, expect 0) reaches the pane" $([ "$REF" -ge 1 ] && [ "$REF_DEF" -eq 0 ] && [ "$REF_URL" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  AUTO=$(grep -o 'text="[^"]*https://x\.io/auto' "$OUT/f16c-preview.xml" | wc -l)
  AUTO_TAG=$(grep -o 'text="[^"]*<https' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-AUTOLINK "an autolink is the url it names: it is drawn ($AUTO) and the angle brackets are not ($AUTO_TAG, expect 0)" $([ "$AUTO" -ge 1 ] && [ "$AUTO_TAG" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  INL_B=$(grep -o 'text="[^"]*bold' "$OUT/f16c-preview.xml" | wc -l)
  INL_I=$(grep -o 'text="[^"]*italic' "$OUT/f16c-preview.xml" | wc -l)
  INL_S=$(grep -o 'text="[^"]*struck' "$OUT/f16c-preview.xml" | wc -l)
  INL_C=$(grep -o 'text="[^"]*inline' "$OUT/f16c-preview.xml" | wc -l)
  INL_MARK=$(grep -o 'text="[^"]*\*\*' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-INLINE "the inline spans draw their words and not their markers: 'bold' ($INL_B), 'italic' ($INL_I), 'struck' ($INL_S) and the code span 'inline' ($INL_C) are drawn and no node carries '**' ($INL_MARK, expect 0)" $([ "$INL_B" -ge 1 ] && [ "$INL_I" -ge 1 ] && [ "$INL_S" -ge 1 ] && [ "$INL_C" -ge 1 ] && [ "$INL_MARK" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  HB1=$(grep -o 'text="line with two trailing spaces"' "$OUT/f16c-preview.xml" | wc -l)
  HB2=$(grep -o 'text="next line"' "$OUT/f16c-preview.xml" | wc -l)
  HB_ONE=$(grep -o 'text="line with two trailing spaces next line"' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-HARDBREAK "two trailing spaces break the line: both lines are drawn ($HB1, $HB2) and they are not one run-on node ($HB_ONE, expect 0)" $([ "$HB1" -ge 1 ] && [ "$HB2" -ge 1 ] && [ "$HB_ONE" -eq 0 ] && echo 1 || echo 0) "see f16c-preview.png"

  RAW_LABEL=$(grep -o 'text="[^"]*raw picture' "$OUT/f16c-preview.xml" | wc -l)
  RAW_IMG=$(grep -o 'text="[^"]*<img' "$OUT/f16c-preview.xml" | wc -l)
  RAW_BR=$(grep -o 'text="[^"]*<br' "$OUT/f16c-preview.xml" | wc -l)
  RAW_WORD=$(grep -o 'text="[^"]*raw' "$OUT/f16c-preview.xml" | wc -l)
  res F16-PREVIEW-RAWHTML "a README's raw HTML is drawn as what it means: the picture tag reaches the pane as its alt text ($RAW_LABEL, expect 1 - it is drawn or named, the file is not on the device) and neither '<img' ($RAW_IMG, expect 0) nor '<br' ($RAW_BR, expect 0) reaches it, with the word beside the break drawn ($RAW_WORD). A build without the raw-HTML change draws both tags literally and reds this row" $([ "$RAW_LABEL" -ge 1 ] && [ "$RAW_IMG" -eq 0 ] && [ "$RAW_BR" -eq 0 ] && [ "$RAW_WORD" -ge 1 ] && echo 1 || echo 0) "see f16c-preview.png"

  key esc; sleep 2
fi

# A LONG DOCUMENT, opened the same way and for the same reason: the fixture above never fills a phone screen, so a
# position row run on it would pass on a pane that cannot scroll at all, and a buffer the preview refuses would not
# open a pane either. The row uses the same instrument before and after the close: "section 1" is on screen at the
# top, gone after three pages, and still gone after Esc and Ctrl+Shift+V. A pane that reopened at the top would carry
# it again, which is the failure this row exists for.
LONG=0; open_md 'f16long\.md' 'section 1' && LONG=1
LANG_LONG=$(editor_lang ed)
if [ "$LONG" != 1 ] || [ "$LANG_LONG" != "Markdown" ]; then
  resn F16-PREVIEW-SCROLL "the pane reopens where the reader left it" "${OPEN_MD_WHY:+$OPEN_MD_WHY; }f16long.md did not open as a markdown buffer (opened=$LONG, status line '$LANG_LONG'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
else
cshift v; sleep 4; shot f16-scroll-top; texts f16-scroll-top >/dev/null
TOP1=$(grep -o 'text="[^"]*section 1' "$OUT/f16-scroll-top.xml" | wc -l)
key pagedown; sleep 1; key pagedown; sleep 1; key pagedown; sleep 2
shot f16-scroll-mid; texts f16-scroll-mid >/dev/null
MID1=$(grep -o 'text="[^"]*section 1' "$OUT/f16-scroll-mid.xml" | wc -l)
MIDLATE=$(grep -o -E 'text="[^"]*section (1[0-9]|2[0-4])' "$OUT/f16-scroll-mid.xml" | wc -l)
key esc; sleep 2
cshift v; sleep 4; shot f16-scroll-reopen; texts f16-scroll-reopen >/dev/null
AGAIN1=$(grep -o 'text="[^"]*section 1' "$OUT/f16-scroll-reopen.xml" | wc -l)
AGAINLATE=$(grep -o -E 'text="[^"]*section (1[0-9]|2[0-4])' "$OUT/f16-scroll-reopen.xml" | wc -l)
res F16-PREVIEW-SCROLL "the pane reopens where the reader left it: 'section 1' is on screen at the top ($TOP1), gone after three pages ($MID1) with a later heading in its place ($MIDLATE), and still gone after Esc and Ctrl+Shift+V ($AGAIN1) with the later heading still there ($AGAINLATE). The first three numbers are the control: a reader that cannot see a heading, or a pane that did not scroll, cannot satisfy them" $([ "$TOP1" -ge 1 ] && [ "$MID1" -eq 0 ] && [ "$MIDLATE" -ge 1 ] && [ "$AGAIN1" -eq 0 ] && [ "$AGAINLATE" -ge 1 ] && echo 1 || echo 0) "top: f16-scroll-top.png; after three pages: f16-scroll-mid.png; after reopen: f16-scroll-reopen.png"
# A PICTURE IS THE BLOCK WHEN IT IS ALL THERE IS, and a picture inside a list item is drawn at all. Both were wrong: a
# heading whose only content was an image drew a blank heading line above the picture, and an image in a bullet or a task
# item was never drawn - the row took the text pieces and the item's own images() call was missing. The alts are distinct
# words so the count cannot be about the prose around them.
# THE PICTURES ARE REAL FILES ON THE DEVICE. Without them the pane draws its "cannot read" label, whose text carries
# the alt - so an alt count alone cannot tell a drawn picture from a label, and a row that only counted alts would pass
# on a build that drew nothing. The generator is the image rows' own, and the row below reads 'cannot read' as well.
python3 - "$OUT/l.png" <<'PYX'
import struct, sys, zlib
w = h = 64
row = bytes(v for x in range(w) for v in ((x * 4) % 256, 80, 160))
raw = b''.join(b'\x00' + row for _ in range(h))
def chunk(t, d):
    c = t + d
    return struct.pack('>I', len(d)) + c + struct.pack('>I', zlib.crc32(c) & 0xffffffff)
png = (b'\x89PNG\r\n\x1a\n'
       + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
       + chunk(b'IDAT', zlib.compress(raw))
       + chunk(b'IEND', b''))
open(sys.argv[1], 'wb').write(png)
PYX
# AN IMAGE-ONLY BULLET IS THE SHAPE A REAL README HAS, not a fixture invention: Best-README-Template flattens to 94 items
# with 9 of them text-empty, and they are exactly these - a bullet or a paragraph whose whole content is a picture.
printf -- '## ![logoimg](l.png)\n\n- see ![bulletimg](b.png) here\n\n- [x] done ![taskimg](t.png)\n\n- ![bulletonly](b.png)\n' > "$OUT/imgblock.md"
fixture_push "$OUT/l.png" kpproj/l.png "$F16_ROOT" || true
fixture_push "$OUT/l.png" kpproj/b.png "$F16_ROOT" || true
fixture_push "$OUT/l.png" kpproj/t.png "$F16_ROOT" || true
fixture_push "$OUT/imgblock.md" kpproj/imgblock.md "$F16_ROOT" || true
if ! dev_bytes "$F16_DIR/imgblock.md"; then DEV_IB=0; DEV_IB_WHY="$LC_WHY"; else DEV_IB=$LC_N; DEV_IB_WHY=""; fi
IB=0; open_md 'imgblock\.md' 'bulletimg' && IB=1
if [ "$IB" = 1 ]; then
  cshift v; sleep 4; shot f16-imgblock; texts f16-imgblock >/dev/null
  # grep -o | wc -l, not grep -c: a uiautomator dump is ONE line, so grep -c can only ever answer 0 or 1 and a word
  # drawn three times reads the same as a word drawn once. The pane's own rows above say the same thing.
  IH=$(grep -o 'logoimg' "$OUT/f16-imgblock.xml" | wc -l); IBU=$(grep -o 'bulletimg' "$OUT/f16-imgblock.xml" | wc -l)
  IT=$(grep -o 'taskimg' "$OUT/f16-imgblock.xml" | wc -l); IBO=$(grep -o 'bulletonly' "$OUT/f16-imgblock.xml" | wc -l)
  IBAD=$(grep -o 'cannot read' "$OUT/f16-imgblock.xml" | wc -l)
  key esc; sleep 2
  if [ -n "$DEV_IB_WHY" ]; then
    resn F16-PREVIEW-IMG-BLOCK "the picture block fixture is on the device with bytes in it" "$DEV_IB_WHY"
  else
  res F16-PREVIEW-IMG-BLOCK "a picture that is the whole block draws as the picture and a picture inside a list item is drawn at all: imgblock.md is ${DEV_IB} bytes and the pane carries the heading's image ('logoimg' $IH), the bullet's ('bulletimg' $IBU), the task item's ('taskimg' $IT) and the image-only bullet's ('bulletonly' $IBO), with no 'cannot read' label in the dump ($IBAD, expect 0 - the four pictures are on the device, so a label would mean they were resolved to nothing). Before this, the heading drew an empty heading line above its picture and the list images were dropped entirely" $([ "$DEV_IB" -gt 0 ] 2>/dev/null && [ "${IH:-0}" -ge 1 ] 2>/dev/null && [ "${IBU:-0}" -ge 1 ] 2>/dev/null && [ "${IT:-0}" -ge 1 ] 2>/dev/null && [ "${IBO:-0}" -ge 1 ] 2>/dev/null && [ "${IBAD:-1}" -eq 0 ] 2>/dev/null && echo 1 || echo 0) "see f16-imgblock.png; logoimg ${IH:-0}, bulletimg ${IBU:-0}, taskimg ${IT:-0}, bulletonly ${IBO:-0}, cannot-read ${IBAD:-0}"
  fi
else
  resn F16-PREVIEW-IMG-BLOCK "a picture that is the whole block draws as the picture and a picture inside a list item is drawn at all" "${OPEN_MD_WHY:+$OPEN_MD_WHY; }imgblock.md did not open as a markdown buffer (status line '$LANG_LONG'), so no pane was measured. Not a product finding"
fi

fi

# A TABLE OF CONTENTS IS A LIST OF THESE. Before this row a tap on `[jump to twenty](#section-20)` said "This document,
# near #section-20" and left the reader at the top: MainActivity's MdLinkTarget.Anchor branch was a toast, so every
# README's contents links did nothing. The fixture puts the link at the top and its target twenty sections down with a
# paragraph under each heading, so the row cannot pass on a pane that was already at the bottom or on a tap that landed
# on prose: the control reads the top of the document AND the absence of the target, then the tap is aimed at the link's
# own node, and the reading afterwards is the target heading on screen with the top of the document gone.
ANCH=0; open_md 'f16anchor\.md' 'jump to twenty' && ANCH=1
LANG_ANCH=$(editor_lang ed)
if [ "$ANCH" != 1 ] || [ "$LANG_ANCH" != "Markdown" ]; then
  resn F16-PREVIEW-ANCHOR "a link to a heading in the same document moves the pane to that heading" "${OPEN_MD_WHY:+$OPEN_MD_WHY; }f16anchor.md did not open as a markdown buffer (opened=$ANCH, status line '$LANG_ANCH'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
else
cshift v; sleep 4; shot f16-anchor-top; texts f16-anchor-top >/dev/null
A_TOP1=$(grep -o 'text="[^"]*section 1"' "$OUT/f16-anchor-top.xml" | wc -l)
A_LATE=$(grep -o -E 'text="[^"]*section 2[0-4]"' "$OUT/f16-anchor-top.xml" | wc -l)
A_LINK=$(grep -o 'text="[^"]*jump to twenty' "$OUT/f16-anchor-top.xml" | wc -l)
A_XY=$(text_attrs_tap "$OUT/f16-anchor-top.xml" 'jump to twenty' || true)
if [ -z "$A_XY" ]; then
  resn F16-PREVIEW-ANCHOR "a link to a heading in the same document moves the pane to that heading" "the pane drew no node carrying 'jump to twenty' (link nodes $A_LINK, top-of-document heading $A_TOP1, target heading $A_LATE), so there was nothing to tap. A pane that drew the link as raw markdown would fail the preview rows above first"
else
adb shell input tap $A_XY; sleep 2
shot f16-anchor-after; texts f16-anchor-after >/dev/null
A_AFTER_LATE=$(grep -o -E 'text="[^"]*section 2[0-4]"' "$OUT/f16-anchor-after.xml" | wc -l)
A_AFTER_TOP1=$(grep -o 'text="[^"]*section 1"' "$OUT/f16-anchor-after.xml" | wc -l)
A_AFTER_RAW=$(grep -o 'text="[^"]*# Contents' "$OUT/f16-anchor-after.xml" | wc -l)
res F16-PREVIEW-ANCHOR "a link to a heading in the same document moves the pane to that heading: before the tap the pane is at the top ('section 1' on screen $A_TOP1, no 'section 2x' heading $A_LATE, the link's own node $A_LINK) and after tapping it at ($A_XY) a heading from section 20-24 is on screen ($A_AFTER_LATE) and 'section 1' is gone ($A_AFTER_TOP1). The pane stayed open - the raw '# Contents' line is still absent from the dump ($A_AFTER_RAW, expect 0), so this is a jump inside the pane and not Esc back to the editor" $([ "$A_TOP1" -ge 1 ] && [ "$A_LATE" -eq 0 ] && [ "$A_LINK" -ge 1 ] && [ "$A_AFTER_LATE" -ge 1 ] && [ "$A_AFTER_TOP1" -eq 0 ] && [ "$A_AFTER_RAW" -eq 0 ] && echo 1 || echo 0) "before: f16-anchor-top.png; after the tap: f16-anchor-after.png"
fi
fi

# A TABLE WIDER THAN THE PANE. Every cell was a fixed 110dp wide (MdPreviewView.kt's TableRow), so a four-column table
# was 440dp inside a pane 32dp narrower than the screen: the fourth column lay past the right edge with nothing to
# scroll to it, and the author's fourth column could not be read at all. The fixture's four columns carry four distinct
# words, and the cell reads each word's right edge against the screen width, in order, so a build that clips the last
# column fails on either half - the word missing from the dump, or present with an edge past the screen. The ordering is
# a control: four numbers that came from one node cannot be strictly increasing.
TABW=0; open_md 'f16table\.md' 'charlie' && TABW=1
LANG_TAB=$(editor_lang ed)
if [ "$TABW" != 1 ] || [ "$LANG_TAB" != "Markdown" ]; then
  resn F16-PREVIEW-TABLE-WIDTH "a four-column table is readable inside the pane" "${OPEN_MD_WHY:+$OPEN_MD_WHY; }f16table.md did not open as a markdown buffer (opened=$TABW, status line '$LANG_TAB'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
else
cshift v; sleep 4; shot f16-table; texts f16-table >/dev/null
SW=$(adb shell wm size | grep -o -E '[0-9]+x[0-9]+' | head -1 | cut -dx -f1); SW=${SW:-0}
RA=$(right_edge "$OUT/f16-table.xml" alpha); RB=$(right_edge "$OUT/f16-table.xml" bravo)
RC=$(right_edge "$OUT/f16-table.xml" charlie); RD=$(right_edge "$OUT/f16-table.xml" delta)
BODY=$(grep -o -E 'text="(one|two|three|four)"' "$OUT/f16-table.xml" | wc -l)
NUM=1; for v in "$RA" "$RB" "$RC" "$RD" "$SW"; do case "$v" in ''|*[!0-9]*) NUM=0;; esac; done
ORDER=0
if [ "$NUM" = 1 ] && [ "$RA" -lt "$RB" ] && [ "$RB" -lt "$RC" ] && [ "$RC" -lt "$RD" ]; then ORDER=1; fi
FIT=0
if [ "$NUM" = 1 ] && [ "$RD" -le "$SW" ]; then FIT=1; fi
res F16-PREVIEW-TABLE-WIDTH "a four-column table is readable inside the pane: the header's four words are on screen and strictly left to right (alpha $RA, bravo $RB, charlie $RC, delta $RD) and every one ends at or before the screen edge ($SW wide, fit=$FIT), with the four body cells drawn too ($BODY of one/two/three/four). A build that gives each cell a fixed 110dp width puts 'delta' past the edge or drops it from the dump; the ordering control fails if the four numbers came from one node, and the body count fails if the table drew only its header" $([ "$ORDER" = 1 ] && [ "$FIT" = 1 ] && [ "$BODY" -ge 4 ] && echo 1 || echo 0) "see f16-table.png; right edges: alpha=$RA bravo=$RB charlie=$RC delta=$RD screen=$SW"
fi

# AN AUTHORING NOTE IS NOT CONTENT. A README written from a template opens with HTML comments - Best-README-Template
# carries 13 of them and the pane drew every one as a paragraph, so the first screen was the template talking to itself.
# THE GREP HAS TO MATCH THE DUMP'S ESCAPING: uiautomator writes '<' as &lt;, so a grep for a bare '<!--' finds nothing
# even on a build that draws the comment - a check that could not fail. Both spellings are counted.
CMT=0; open_md 'f16comment\.md' 'boxed item' && CMT=1
LANG_CMT=$(editor_lang ed)
if [ "$CMT" != 1 ] || [ "$LANG_CMT" != "Markdown" ]; then
  resn F16-PREVIEW-COMMENT "an HTML comment is not drawn as a paragraph" "${OPEN_MD_WHY:+$OPEN_MD_WHY; }f16comment.md did not open as a markdown buffer (opened=$CMT, status line '$LANG_CMT'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
else
cshift v; sleep 4; shot f16-comment; texts f16-comment >/dev/null
CM=$(grep -o -e '&lt;!--' -e '<!--' "$OUT/f16-comment.xml" | wc -l)
CWORDS=$(grep -o 'Real words after the note' "$OUT/f16-comment.xml" | wc -l)
CBOX=$(grep -o '\u2610' "$OUT/f16-comment.xml" | wc -l)
res F16-PREVIEW-COMMENT "an HTML comment is not drawn as a paragraph: the pane carries no node with the marker in it ($CM, expect 0, both the raw and the &lt;-escaped spelling), the sentence after the comment is on screen ($CWORDS) and the task item below it still draws its box ($CBOX). The two positive counts are the control - a pane that drew nothing would pass the marker count alone" $([ "$CM" -eq 0 ] && [ "$CWORDS" -ge 1 ] && [ "$CBOX" -ge 1 ] && echo 1 || echo 0) "see f16-comment.png; marker nodes $CM, sentence $CWORDS, box glyph $CBOX"
fi

# THE REFUSAL HALF. F16-PREVIEW-ANCHOR above asserts that a contents link MOVES the pane; nothing asserted what a link
# to a heading that does not exist does. The behaviour is a toast and no movement, and a toast nobody asserts is the thing
# that rots. The fixture carries a second link, [jump nowhere](#no-such-heading); this row taps it and reads the two facts
# a user would notice - the pane is still at the top of the document, and the app is alive. The toast's own text is
# counted as evidence and is NOT the criterion: a Toast lives in its own window and some builds never expose it to the
# dump, so a cell that required it would red on a working app.
# THE PAIR IS THE CONTROL: this row alone would pass on a build where anchors do nothing at all, and the row above alone
# would pass on a build where a bad anchor also jumps. Together they say a good anchor moves and a bad one does not.
if [ ! -s "$OUT/f16-anchor-top.xml" ]; then
  resn F16-PREVIEW-ANCHOR-MISS "a link to a heading that does not exist moves nothing and says so" "the pane dump this row reads was not written ($OUT/f16-anchor-top.xml), so nothing was measured. Not a product finding - see F16-PREVIEW-ANCHOR, which needs the same fixture"
else
MISS_TOP=$(grep -o 'text="[^"]*section 1"' "$OUT/f16-anchor-top.xml" | wc -l)
MISS_LATE=$(grep -o -E 'text="[^"]*section 2[0-4]"' "$OUT/f16-anchor-top.xml" | wc -l)
MISS_XY=$(text_attrs_tap "$OUT/f16-anchor-top.xml" 'jump nowhere' || true)
if [ -z "$MISS_XY" ]; then
  resn F16-PREVIEW-ANCHOR-MISS "a link to a heading that does not exist moves nothing and says so" "the pane drew no node carrying 'jump nowhere', so there was nothing to tap. Not a product finding - the fixture and the pane are checked by F16-PREVIEW-ANCHOR"
else
adb shell input tap $MISS_XY; sleep 2
shot f16-anchor-miss; texts f16-anchor-miss >/dev/null
MM_TOP=$(grep -o 'text="[^"]*section 1"' "$OUT/f16-anchor-miss.xml" | wc -l)
MM_LATE=$(grep -o -E 'text="[^"]*section 2[0-4]"' "$OUT/f16-anchor-miss.xml" | wc -l)
MM_TOAST=$(grep -o 'No heading in this document matches' "$OUT/f16-anchor-miss.xml" | wc -l)
MM_ALIVE=0; alive && MM_ALIVE=1
res F16-PREVIEW-ANCHOR-MISS "a link to a heading that does not exist moves nothing and says so: after tapping it the pane is still at the top ('section 1' on screen $MM_TOP, no section-2x heading $MM_LATE - both were true before the tap too: $MISS_TOP / $MISS_LATE) and the app is alive ($MM_ALIVE). The toast 'No heading in this document matches #no-such-heading' is counted as evidence ($MM_TOAST) and is not the criterion, because a Toast lives in its own window and some builds never expose it to the dump. Read together with F16-PREVIEW-ANCHOR this pair says a good anchor moves and a bad one does not; this row alone would pass on a build where anchors do nothing" "$(anchor_miss_ok "$MM_TOP" "$MM_LATE" "$MM_ALIVE" && echo 1 || echo 0)" "see f16-anchor-miss.png; top $MM_TOP, late $MM_LATE, toast nodes $MM_TOAST"
fi
fi

# AN EMOJI HEADING'S ANCHOR, BOTH DIRECTIONS. GitHub slugs "## \xf0\x9f\x94\xa8 Utilities" as "-utilities" - read off the rendered
# page for microsoft/PowerToys, where the id is "user-content--utilities" - and a build that trims the hyphen resolves
# "#-utilities" to the first heading whose trimmed slug matches, which in this fixture is the PLAIN "## Utilities" placed
# above it. So one tap discriminates: the right build shows the emoji section's body marker and not the plain one.
# The second tap is the other direction: "#utilities" must land on the PLAIN heading, so a build that resolves anything
# to anything fails here instead of passing the first assertion.
EMO=0; open_md 'f16emoji\.md' 'emoji body marker' && EMO=1
LANG_EMO=$(editor_lang ed)
if [ "$EMO" != 1 ] || [ "$LANG_EMO" != "Markdown" ]; then
  resn F16-PREVIEW-ANCHOR-EMOJI "an emoji heading's anchor resolves to that heading and the trimmed spelling does not" "${OPEN_MD_WHY:+$OPEN_MD_WHY; }f16emoji.md did not open as a markdown buffer (opened=$EMO, status line '$LANG_EMO'), so no pane was measured. Not a product finding - see F16-PREVIEW-FIXTURE and F16-PREVIEW-FILE"
else
cshift v; sleep 4; shot f16-emoji-top; texts f16-emoji-top >/dev/null
E_XY=$(text_attrs_tap "$OUT/f16-emoji-top.xml" 'jump to the emoji heading' || true)
if [ -z "$E_XY" ]; then
  resn F16-PREVIEW-ANCHOR-EMOJI "an emoji heading's anchor resolves to that heading and the trimmed spelling does not" "the pane drew no node carrying 'jump to the emoji heading', so there was nothing to tap. Not a product finding - the pane and the fixture are checked by F16-PREVIEW-ANCHOR"
else
adb shell input tap $E_XY; sleep 2
shot f16-emoji-jump; texts f16-emoji-jump >/dev/null
E_EMOJI=$(grep -o 'emoji body marker' "$OUT/f16-emoji-jump.xml" | wc -l)
E_PLAIN=$(grep -o 'plain body marker' "$OUT/f16-emoji-jump.xml" | wc -l)
P_XY=$(text_attrs_tap "$OUT/f16-emoji-jump.xml" 'plain spelling' || true)
P_PLAIN=0; P_EMOJI=0
if [ -n "$P_XY" ]; then
  adb shell input tap $P_XY; sleep 2
  shot f16-emoji-plain; texts f16-emoji-plain >/dev/null
  P_PLAIN=$(grep -o 'plain body marker' "$OUT/f16-emoji-plain.xml" | wc -l)
  P_EMOJI=$(grep -o 'emoji body marker' "$OUT/f16-emoji-plain.xml" | wc -l)
fi
res F16-PREVIEW-ANCHOR-EMOJI "an emoji heading's anchor resolves to that heading and the trimmed spelling does not: tapping '#-utilities' put the emoji section on screen ('emoji body marker' $E_EMOJI) and NOT the plain section above it ('plain body marker' $E_PLAIN, expect 0 - a build that trimmed the hyphen lands on the plain heading first, which is the failure this row exists for); and the other direction holds too, because tapping '#utilities' then put the plain section on screen ('plain body marker' $P_PLAIN) and not the emoji one ('emoji body marker' $P_EMOJI, expect 0), so a build that resolved every anchor to the same heading cannot pass both" "$(anchor_emoji_ok "$E_EMOJI" "$E_PLAIN" "$P_PLAIN" "$P_EMOJI" && echo 1 || echo 0)" "see f16-emoji-top.png, f16-emoji-jump.png, f16-emoji-plain.png; emoji tap: emoji $E_EMOJI plain $E_PLAIN; plain tap: plain $P_PLAIN emoji $P_EMOJI"
fi
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"

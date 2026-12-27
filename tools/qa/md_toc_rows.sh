#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort markdown table-of-contents rows. Usage: md_toc_rows.sh app-debug.apk outdir
#
# A DRAFT FOR QA TO ADOPT, the companion of python_tools_rows.sh: same readers, same shape, and the dispatch is QA's.
#
# WHAT THESE TWO ROWS PROVE, AND WHY THE CONTROL IS BESIDE THE ROW
#   MD-TOC       a document with several headings gets the block, with one link per heading and the anchors the preview
#                resolves - including the second of two headings that share a slug, which must be `#notes-1` - and a
#                second press updates that block in place rather than stacking a second one under it
#   MD-TOC-CTL   a document with ONE heading is refused, the reason names the count, and the bytes do not move
#
#   WITHOUT THE CONTROL the asserting row passes on a build that writes a contents list into any document it is pointed
#   at, and the refusal - which is the half a reader hits first, since most notes files have one heading - is never
#   measured. Without the second press, "updates in place" is assumed: a build that appends a second block passes the
#   first assertion and leaves the document with two contents lists.
#
#   DOES THE BLOCK LIST THE DOCUMENT'S OWN H1? YES, and that is settled from the implementation rather than assumed.
#   MdToc.build takes every heading the parser found with no level filter (MdToc.kt, build()), and MdToc.list indents from
#   the shallowest heading, so `# Title` is the first link at column 0 with the headings below it indented -
#   MdTocTest.kt:18-21 asserts exactly `- [Title](#title)` followed by `  - [First part](#first-part)`. So this fixture's
#   four headings owe four links, and the row asserts the four ANCHORS instead of counting link lines: a count cannot
#   tell "the H1 is not listed" from "one heading is missing", and a mismatch then reads "#title is not linked" rather
#   than "4 != 3".
#
# THE READERS ARE QA'S AND NEITHER PRINTS: logmark(), logcount_capture <pattern> <mark|-> and count_read <file> <pattern>
# set LC_N and return 1 with the reason in LC_WHY. Every read here is `if ! reader ...; then NOSIG="$LC_WHY"; else
# n=$LC_N; fi`, and the reason lines are read from the mark window (tail -n +$((MARK+1))), so a rejection written by an
# earlier row cannot answer this row's question.
#
# THE FIXTURES are two markdown files in /sdcard/Documents/kpproj, pushed and opened with Ctrl+P inside the workspace the
# other row drivers establish; a fixture that never opened is NO-SIGNAL by name rather than a verdict about the feature.

# --- the decisions, at file scope so helper_defs_check can see them ------------------------------------------------
# THE FIXTURE HAS FOUR HEADINGS (Title, Notes, Other, Notes), so a correct contents list links four anchors:
# #title, #notes, #other, and #notes-1 for the second Notes, which is what the preview numbers it to. Each is asserted
# by name, and the one that is missing is named in the evidence, because "#other is not linked" tells a reader which
# heading was dropped and "3 != 4" does not.
TOC_ANCHORS="title notes other notes-1"
toc_ok() { # title(1/0) notes(1/0) other(1/0) repeated_anchor(1/0) single_open_marker(1/0) said_done(n)
  [ "$1" = 1 ] && [ "$2" = 1 ] && [ "$3" = 1 ] && [ "$4" = 1 ] && [ "$5" = 1 ] && [ "$6" -ge 1 ]
}
toc_refused_ok() { # block_absent(1/0) headings_kept(1/0) said_none(n)
  [ "$1" = 1 ] && [ "$2" = 1 ] && [ "$3" -ge 1 ]
}
expect() { # label want got
  if [ "$2" = "$3" ]; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s (want %s got %s)\n' "$1" "$2" "$3"; SELF_TEST_FAILED=$((SELF_TEST_FAILED+1)); fi
}
SELF_TEST_FAILED=0

if [ "${1:-}" = "--self-test" ]; then
  expect 'all four anchors, the repeat numbered, one marker, the said line' 1 "$(toc_ok 1 1 1 1 1 1 && echo 1 || echo 0)"
  expect 'the H1 not listed: #title is not linked'                    0 "$(toc_ok 0 1 1 1 1 1 && echo 1 || echo 0)"
  expect 'half the headings linked: #other is missing'                0 "$(toc_ok 1 1 0 1 1 1 && echo 1 || echo 0)"
  expect 'the repeat not numbered: #notes-1 is a dead link'            0 "$(toc_ok 1 1 1 0 1 1 && echo 1 || echo 0)"
  expect 'two opening markers: the block was stacked'                 0 "$(toc_ok 1 1 1 1 0 1 && echo 1 || echo 0)"
  expect 'nothing said on the channel'                                0 "$(toc_ok 1 1 1 1 1 0 && echo 1 || echo 0)"
  expect 'a refusal with the bytes held and the reason said'          1 "$(toc_refused_ok 1 1 1 && echo 1 || echo 0)"
  expect 'a refusal that wrote a block anyway'                        0 "$(toc_refused_ok 0 1 1 && echo 1 || echo 0)"
  expect 'a refusal that ate the heading'                             0 "$(toc_refused_ok 1 0 1 && echo 1 || echo 0)"
  exit "$SELF_TEST_FAILED"
fi

. "$(dirname "$0")/lib/apk_arg.inc.sh"
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # the ledger names the build it measured (report 2026-12-26-0a6c20b0)
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/unrun_rows.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/logcount.inc.sh"    # logmark(), logcount_capture(), count_read(): QA's readers
. "$(cd "$(dirname "$0")" && pwd)/lib/screen.inc.sh"   # texts(), status(), tapt(): the readers the libs below call
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"      # crashed(): row_cells' guard asks whether the app died
# alive() IS THE DRIVER'S OWN, because it needs $PKG and every driver that uses the row guard defines it. A library that
# calls it without defining it is the silent failure lib/openfile.inc.sh's header describes: command not found at the
# first call, the guard's own read returns nothing, and the cell abstains two steps later in the product's language.
alive() { adb shell pidof "$PKG" >/dev/null 2>&1 || { sleep 2; adb shell pidof "$PKG" >/dev/null 2>&1; }; }

for _fn in logmark logcount_capture count_read; do
  command -v "$_fn" >/dev/null || {
    echo "FATAL: $_fn is not defined after sourcing lib/logcount.inc.sh, so this row has no way to read a log or a file that is not a bare grep. Refusing to run." >&2
    exit 2
  }
done

DIR=/sdcard/Documents/kpproj
adb shell mkdir -p "$DIR"
# TWO FIXTURES, TWO SUBJECTS. toc_many.md repeats the heading "Notes" on purpose: the second of the two must be linked as
# #notes-1, which is the anchor the preview numbers it to, and a contents list that links both to #notes is a list with a
# dead link in it that looks correct in the source. toc_one.md is the control's subject: one heading is not a list.
printf '# Title\n\n## Notes\n\ntext\n\n## Other\n\nmore\n\n## Notes\n\ntail\n' > "$OUT/toc_many.md"
printf '# Only\n\nbody\n' > "$OUT/toc_one.md"
adb push "$OUT/toc_many.md" "$DIR/toc_many.md" >/dev/null
adb push "$OUT/toc_one.md" "$DIR/toc_one.md" >/dev/null
PUSHED=$(adb shell "ls $DIR 2>/dev/null" | tr -d '\r')
for f in toc_many.md toc_one.md; do
  case "$PUSHED" in *"$f"*) : ;; *) echo "FATAL: $f did not reach $DIR, so the rows below would measure an empty file" >&2; exit 2 ;; esac
done

open_file() { ctrl p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }
open_name() { dump "$1" >/dev/null; grep -o "text=\"$2\"" "$OUT/$1.xml" | head -1 | sed 's/text="//;s/"$//'; }
pull() { rm -f "$OUT/$1.pulled"; adb pull "$DIR/$1" "$OUT/$1.pulled" >/dev/null 2>&1 && [ -f "$OUT/$1.pulled" ]; }
# palcmd NAME: Ctrl+Shift+P, type, Enter. The full command name, never a prefix: palcmd_targets.tsv declares it and
# palcmd_check.py fails when the ranking stops putting that command first for the query.
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }

# --- MD-TOC-CTL: one heading is not a contents list, and the document is untouched -----------------------------------
MARK=$(logmark)
fresh; open_file toc_one.md
if [ -z "$(open_name toc_ctl toc_one.md)" ]; then
  resn MD-TOC-CTL "a document with one heading is refused by name and is not changed" "the fixture never opened (no node naming toc_one.md in toc_ctl.xml), so the press below measured a screen this row did not set up"
else
  palcmd "Markdown: Insert Table of Contents"
  ctrl s; sleep 3; shot toc-ctl
  if ! pull toc_one.md; then
    resn MD-TOC-CTL "a document with one heading is refused by name and is not changed" "the file could not be pulled back from $DIR after the press, so its bytes were never read"
  else
    NOSIG=""
    if ! count_read "$OUT/toc_one.md.pulled" '<!-- toc -->'; then NOSIG="marker: $LC_WHY"; BLOCK=0; else BLOCK=$LC_N; fi
    if ! count_read "$OUT/toc_one.md.pulled" '^# Only$'; then NOSIG="${NOSIG:+$NOSIG; }heading: $LC_WHY"; HEAD=0; else HEAD=$LC_N; fi
    if ! logcount_capture 'mdtoc.none' "$MARK"; then NOSIG="${NOSIG:+$NOSIG; }log: $LC_WHY"; NONE=0; else NONE=$LC_N; fi
    if [ -n "$NOSIG" ]; then
      resn MD-TOC-CTL "a document with one heading is refused by name and is not changed" "a read failed ($NOSIG), so there is no reading to judge"
    else
      res MD-TOC-CTL "a document with one heading is refused by name and is not changed: no block was written ($BLOCK), the heading is still there ($HEAD), and the said channel carries the refusal since the mark ($NONE)" \
        "$(toc_refused_ok "$([ "$BLOCK" -eq 0 ] && echo 1 || echo 0)" "$([ "$HEAD" -ge 1 ] && echo 1 || echo 0)" "$NONE" && echo 1 || echo 0)" \
        "see toc-ctl.png; pulled bytes: marker count $BLOCK, heading count $HEAD; logcount_capture mdtoc.none from mark $MARK = $NONE"
    fi
  fi
fi

# --- MD-TOC: the list, the numbered repeat, and a second press that updates instead of stacking ----------------------
MARK=$(logmark)
open_file toc_many.md
if [ -z "$(open_name toc_many toc_many.md)" ]; then
  resn MD-TOC "a document with several headings gets the block, with the preview's anchors, and a second press updates it" "the fixture never opened (no node naming toc_many.md in toc_many.xml), so the press below measured a screen this row did not set up"
else
  palcmd "Markdown: Insert Table of Contents"
  palcmd "Markdown: Insert Table of Contents"
  ctrl s; sleep 3; shot toc
  if ! pull toc_many.md; then
    resn MD-TOC "a document with several headings gets the block, with the preview's anchors, and a second press updates it" "the file could not be pulled back from $DIR after the presses, so its bytes were never read"
  else
    NOSIG=""
    # ONE READ PER ANCHOR, EACH NAMING ITS HEADING, so a missing link is reported as the heading it dropped rather than
    # as a short count. The pattern allows the indent a nested heading gets and anchors on the line's end, so `#notes`
    # cannot be satisfied by a `#notes-1` line.
    if ! count_read "$OUT/toc_many.md.pulled" '^ *- \[.*\](#title)$'; then NOSIG="the H1 link: $LC_WHY"; TITLE=0; else TITLE=$LC_N; fi
    if ! count_read "$OUT/toc_many.md.pulled" '^ *- \[.*\](#notes)$'; then NOSIG="${NOSIG:+$NOSIG; }the first Notes: $LC_WHY"; NOTES=0; else NOTES=$LC_N; fi
    if ! count_read "$OUT/toc_many.md.pulled" '^ *- \[.*\](#other)$'; then NOSIG="${NOSIG:+$NOSIG; }Other: $LC_WHY"; OTHER=0; else OTHER=$LC_N; fi
    if ! count_read "$OUT/toc_many.md.pulled" '^ *- \[.*\](#notes-1)$'; then NOSIG="${NOSIG:+$NOSIG; }the numbered repeat: $LC_WHY"; REPEAT=0; else REPEAT=$LC_N; fi
    # THE COUNT IS OF OPENING MARKERS ONLY, AND THAT IS WHAT MAKES IT "ONE BLOCK". The block this command writes is
    # `<!-- toc -->` ... `<!-- /toc -->`, and the closing text differs from the opening one, so a document holding one
    # contents list matches `<!-- toc -->` exactly once. If the two markers ever shared a spelling this count would be
    # counting markers rather than blocks, and the verdict below would be reading 2 for a correct document.
    if ! count_read "$OUT/toc_many.md.pulled" '<!-- toc -->'; then NOSIG="${NOSIG:+$NOSIG; }opening marker: $LC_WHY"; MARKERS=0; else MARKERS=$LC_N; fi
    if ! logcount_capture 'mdtoc.done' "$MARK"; then NOSIG="${NOSIG:+$NOSIG; }log: $LC_WHY"; DONE=0; else DONE=$LC_N; fi
    if [ -n "$NOSIG" ]; then
      resn MD-TOC "a document with several headings gets the block, with the preview's anchors, and a second press updates it" "a read failed ($NOSIG), so there is no reading to judge"
    else
      # THE MARKER COUNT IS THE SECOND PRESS'S ASSERTION. One opening marker means the block was updated in place; two mean
      # the command stacked a second contents list under the first, which the first press alone cannot tell apart.
      MISSING=""
      for _pair in "title:$TITLE" "notes:$NOTES" "other:$OTHER" "notes-1:$REPEAT"; do
        [ "${_pair#*:}" -ge 1 ] || MISSING="${MISSING:+$MISSING }#${_pair%%:*}"
      done
      res MD-TOC "a document with several headings gets the block, with the preview's anchors, and a second press updates it: every heading is linked - #title ($TITLE), #notes ($NOTES), #other ($OTHER) and the second 'Notes' as #notes-1 ($REPEAT) - with exactly one opening marker after two presses ($MARKERS), and the said channel carries the update since the mark ($DONE)" \
        "$(toc_ok "$([ "$TITLE" -ge 1 ] && echo 1 || echo 0)" "$([ "$NOTES" -ge 1 ] && echo 1 || echo 0)" "$([ "$OTHER" -ge 1 ] && echo 1 || echo 0)" "$([ "$REPEAT" -ge 1 ] && echo 1 || echo 0)" "$([ "$MARKERS" -eq 1 ] && echo 1 || echo 0)" "$DONE" && echo 1 || echo 0)" \
        "see toc.png; pulled bytes: #title $TITLE, #notes $NOTES, #other $OTHER, #notes-1 $REPEAT (one per heading in the fixture, the H1 included because the block lists every heading); missing: ${MISSING:-none}; opening markers $MARKERS (closing marker is <!-- /toc -->, a different spelling, so this counts blocks and not markers); logcount_capture mdtoc.done from mark $MARK = $DONE"
    fi
  fi
fi

unrun_rows_flush
kill "$LCPID" 2>/dev/null || true
cat "$OUT/results.md"
. "$(dirname "$0")/lib/row_evidence.inc.sh"
. "$(dirname "$0")/lib/exit_tail.inc.sh"

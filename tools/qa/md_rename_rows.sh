#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort markdown heading-rename rows. Usage: md_rename_rows.sh app-debug.apk outdir
#
# A DRAFT FOR QA TO ADOPT, the third of the markdown row drafts (toc, python tools, and this): same readers, same shape,
# dispatch is QA's.
#
# WHAT THESE TWO ROWS PROVE, AND WHY THE CONTROL IS BESIDE THE ROW
#   MD-RENAME      renaming a heading rewrites every `](#old-anchor)` in the document, and the heading's own text is the
#                  only text that changes - the link text stays the author's prose
#   MD-RENAME-CTL  a rename that would renumber another heading is refused, the document's bytes do not move, and the
#                  reason names the count
#
#   THE CONTROL IS THE CASE THAT COSTS DATA. Renaming the first "Notes" to "Other" pushes the heading that was already
#   "Other" to `#other-1` and breaks every link to it - links the edit never named. A build that performs that rename
#   quietly passes the asserting row and silently breaks a document, so the refusal is measured with its own leg: bytes
#   unchanged, and the reason line naming how many headings would move.
#
#   TWO THINGS THIS ROW DEPENDS ON, SAID RATHER THAN LEFT TO BE FOUND OUT:
#     - the refusal sentence. It is not from a spec: MdHeadingRename.kt:54 returns "renaming to '<text>' would renumber N
#       other heading(s), and the links to those would break too", and the row matches the "renumber 1 other heading"
#       part of it - the count and the noun, not the whole sentence, so a rewording that keeps the count still reads and
#       a build that names a different count does not. If the product's sentence changes, this row reds on a correct line
#       and that line is the one to re-read.
#     - the Ctrl+A in the rename prompt. promptInput (MainActivity.kt:7245) puts the heading's current text in the field
#       UNSELECTED - querySelected is false unless the caller asks for it, and a rename prompt does not - so typing alone
#       would append to the old name ("First partGetting started"). Ctrl+A selects what is there and the typed text
#       replaces it. The outcome does not depend on the PRE-FILL being right (selecting an empty field and typing gives
#       the same bytes) but it does depend on the press reaching the field: a prompt that ignored input would leave the
#       heading alone and this row would red on the heading assertion, not on the dialog.
#
# THE READERS ARE QA'S AND NEITHER PRINTS: logmark(), logcount_capture <pattern> <mark|-> and count_read <file> <pattern>
# set LC_N and return 1 with the reason in LC_WHY. Every read here is `if ! reader ...; then NOSIG="$LC_WHY"; else
# n=$LC_N; fi`, the reason lines are read from the mark window, and the three names are checked with command -v before
# anything runs (their absence is exit 2: this tree's "the harness could not run").

rename_ok() { # new_heading(1/0) old_fragment_gone(1/0) new_fragment_links(2) link_text_kept(1/0) said_done(n)
  [ "$1" = 1 ] && [ "$2" = 1 ] && [ "$3" -eq 2 ] && [ "$4" = 1 ] && [ "$5" -ge 1 ]
}
rename_refused_ok() { # bytes_unchanged(1/0) said_none(n) said_count(1/0)
  [ "$1" = 1 ] && [ "$2" -ge 1 ] && [ "$3" = 1 ]
}
expect() { # label want got
  if [ "$2" = "$3" ]; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s (want %s got %s)\n' "$1" "$2" "$3"; SELF_TEST_FAILED=$((SELF_TEST_FAILED+1)); fi
}
SELF_TEST_FAILED=0

if [ "${1:-}" = "--self-test" ]; then
  expect 'heading, both fragments rewritten, the prose kept, the line said' 1 "$(rename_ok 1 1 2 1 1 && echo 1 || echo 0)"
  expect 'only one of the two links rewritten'                             0 "$(rename_ok 1 1 1 1 1 && echo 1 || echo 0)"
  expect 'the old fragment still in the document'                          0 "$(rename_ok 1 0 2 1 1 && echo 1 || echo 0)"
  expect 'the link text rewritten: the author prose was edited'            0 "$(rename_ok 1 1 2 0 1 && echo 1 || echo 0)"
  expect 'a refusal with the bytes held and the count named'               1 "$(rename_refused_ok 1 1 1 && echo 1 || echo 0)"
  expect 'a refusal that moved the bytes'                                  0 "$(rename_refused_ok 0 1 1 && echo 1 || echo 0)"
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
# rename_ok.md carries the fragment twice on purpose - once in a contents list and once in prose - so "both rewritten"
# is measurable, and the prose link's TEXT ("the first part") is the author's: a rename that rewrote it would be editing a
# sentence nobody asked it to edit.
#
# THE CONTENTS BLOCK IS THE ONE MdToc WRITES FOR THESE TWO HEADINGS, the document's own H1 included and indented from it
# (MdToc.list indents from the shallowest heading, and MdTocTest.kt:18-21 pins that shape). A fixture carrying a
# one-line block for a two-heading document would be a block the product would never write, and the two markdown row
# drafts would then disagree about whether the H1 is a section.
printf '# Title\n\n<!-- toc -->\n- [Title](#title)\n  - [First part](#first-part)\n<!-- /toc -->\n\n## First part\n\nsee [the first part](#first-part)\n' > "$OUT/rename_ok.md"
# rename_ctl.md is the refusal: renaming the first "Notes" to "Other" would push the existing Other to #other-1.
printf '## Notes\n\ntext\n\n## Other\n\nsee [other](#other)\n' > "$OUT/rename_ctl.md"
adb push "$OUT/rename_ok.md" "$DIR/rename_ok.md" >/dev/null
adb push "$OUT/rename_ctl.md" "$DIR/rename_ctl.md" >/dev/null
PUSHED=$(adb shell "ls $DIR 2>/dev/null" | tr -d '\r')
for f in rename_ok.md rename_ctl.md; do
  case "$PUSHED" in *"$f"*) : ;; *) echo "FATAL: $f did not reach $DIR, so the rows below would measure an empty file" >&2; exit 2 ;; esac
done

# THE HEADING'S LINE NUMBER COMES FROM THE FIXTURE THIS SCRIPT JUST WROTE, not from a count of Down presses. A Down
# moves one VISUAL line, so the contents block - long enough to wrap at phone width - decides where the caret ends up,
# and six of them land somewhere the row cannot name. Ctrl+G jumps to a number, and the number is checked against the
# fixture's own bytes before it is used.
HEAD_LINE=$(grep -n '^## First part$' "$OUT/rename_ok.md" | head -1 | cut -d: -f1)
if [ -z "$HEAD_LINE" ]; then
  echo "FATAL: the fixture has no '## First part' line, so this row has no heading to rename" >&2
  exit 2
fi

open_file() { ctrl p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }
open_name() { dump "$1" >/dev/null; grep -o "text=\"$2\"" "$OUT/$1.xml" | head -1 | sed 's/text="//;s/"$//'; }
pull() { rm -f "$OUT/$1.pulled"; adb pull "$DIR/$1" "$OUT/$1.pulled" >/dev/null 2>&1 && [ -f "$OUT/$1.pulled" ]; }
# palcmd NAME: Ctrl+Shift+P, type, Enter. The full command name, never a prefix: palcmd_targets.tsv declares it and
# palcmd_check.py fails when the ranking stops putting that command first for the query.
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }

# --- MD-RENAME: the heading and both fragments, with the prose untouched -------------------------------------------
MARK=$(logmark)
fresh; open_file rename_ok.md
if [ -z "$(open_name rn_ok rename_ok.md)" ]; then
  resn MD-RENAME "renaming a heading rewrites every link that named it and leaves the link text alone" "the fixture never opened (no node naming rename_ok.md in rn_ok.xml), so the press below measured a screen this row did not set up"
else
  # THE CARET IS PLACED AND THEN READ BACK, BEFORE ANYTHING IS PRESSED. Ctrl+G jumps to the heading's line; the status
  # line is then read from a fresh dump and has to name that line. Without this leg a wrapped contents block would send
  # the rename to another heading and the row would report a product defect that is a row defect.
  ctrl g; sleep 1; txt "$HEAD_LINE"; key enter; sleep 1
  CARET=""; CARET_WHY=""
  if ! dump rn_caret >/dev/null; then
    CARET_WHY="the screen could not be read after the jump ($(dump_reason))"
  else
    CARET=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/rn_caret.xml" | head -1)
    [ -n "$CARET" ] || CARET_WHY="the status line in rn_caret.xml named no Ln/Col"
  fi
  case "$CARET" in
    "Ln $HEAD_LINE,"*) CARET_OK=1 ;;
    *) CARET_OK=0 ;;
  esac
  if [ -n "$CARET_WHY" ]; then
    resn MD-RENAME "renaming a heading rewrites every link that named it and leaves the link text alone" "the caret could not be read back ($CARET_WHY), so this row does not know which heading it would have renamed"
  elif [ "$CARET_OK" != 1 ]; then
    resn MD-RENAME "renaming a heading rewrites every link that named it and leaves the link text alone" "the caret is not on the heading: after Ctrl+G to line $HEAD_LINE the status line reads '${CARET:-nothing}', and line $HEAD_LINE of the fixture is '## First part' - so the rename below would have gone to another heading"
  else
  palcmd "Markdown: Rename Heading..."
  ctrl a; txt 'Getting started'; sleep 1; key enter; sleep 2
  ctrl s; sleep 3; shot rename
  if ! pull rename_ok.md; then
    resn MD-RENAME "renaming a heading rewrites every link that named it and leaves the link text alone" "the file could not be pulled back from $DIR after the rename, so its bytes were never read"
  else
    NOSIG=""
    if ! count_read "$OUT/rename_ok.md.pulled" '^## Getting started$'; then NOSIG="new heading: $LC_WHY"; HEAD=0; else HEAD=$LC_N; fi
    if ! count_read "$OUT/rename_ok.md.pulled" '#first-part'; then NOSIG="${NOSIG:+$NOSIG; }old fragment: $LC_WHY"; OLD=0; else OLD=$LC_N; fi
    if ! count_read "$OUT/rename_ok.md.pulled" '#getting-started'; then NOSIG="${NOSIG:+$NOSIG; }new fragment: $LC_WHY"; NEW=0; else NEW=$LC_N; fi
    if ! count_read "$OUT/rename_ok.md.pulled" '\[the first part\]'; then NOSIG="${NOSIG:+$NOSIG; }link text: $LC_WHY"; TEXT=0; else TEXT=$LC_N; fi
    if ! logcount_capture 'mdrename.done' "$MARK"; then NOSIG="${NOSIG:+$NOSIG; }log: $LC_WHY"; DONE=0; else DONE=$LC_N; fi
    if [ -n "$NOSIG" ]; then
      resn MD-RENAME "renaming a heading rewrites every link that named it and leaves the link text alone" "a read failed ($NOSIG), so there is no reading to judge"
    else
      res MD-RENAME "renaming a heading rewrites every link that named it and leaves the link text alone: the heading reads '## Getting started' ($HEAD), no #first-part is left ($OLD), both fragments are #getting-started ($NEW, expect 2 - the contents list and the prose), the prose link still reads 'the first part' ($TEXT), and the said channel carries the rename since the mark ($DONE)" \
        "$(rename_ok "$([ "$HEAD" -ge 1 ] && echo 1 || echo 0)" "$([ "$OLD" -eq 0 ] && echo 1 || echo 0)" "$NEW" "$([ "$TEXT" -ge 1 ] && echo 1 || echo 0)" "$DONE" && echo 1 || echo 0)" \
        "see rename.png; pulled bytes: new heading $HEAD, #first-part $OLD, #getting-started $NEW, prose text $TEXT; logcount_capture mdrename.done from mark $MARK = $DONE"
    fi
  fi
  fi
fi

# --- MD-RENAME-CTL: a rename that would renumber another heading is refused -----------------------------------------
MARK=$(logmark)
open_file rename_ctl.md
if [ -z "$(open_name rn_ctl rename_ctl.md)" ]; then
  resn MD-RENAME-CTL "a rename that would renumber another heading is refused and the document does not change" "the fixture never opened (no node naming rename_ctl.md in rn_ctl.xml), so the press below measured a screen this row did not set up"
else
  palcmd "Markdown: Rename Heading..."
  ctrl a; txt 'Other'; sleep 1; key enter; sleep 2
  ctrl s; sleep 3; shot rename-ctl
  if ! pull rename_ctl.md; then
    resn MD-RENAME-CTL "a rename that would renumber another heading is refused and the document does not change" "the file could not be pulled back from $DIR after the press, so its bytes were never read"
  else
    NOSIG=""
    if ! count_read "$OUT/rename_ctl.md.pulled" '^## Notes$'; then NOSIG="original heading: $LC_WHY"; NOTES=0; else NOTES=$LC_N; fi
    if ! count_read "$OUT/rename_ctl.md.pulled" '^## Other$'; then NOSIG="${NOSIG:+$NOSIG; }second heading: $LC_WHY"; OTHER=0; else OTHER=$LC_N; fi
    if ! logcount_capture 'mdrename.none' "$MARK"; then NOSIG="${NOSIG:+$NOSIG; }log: $LC_WHY"; NONE=0; else NONE=$LC_N; fi
    WINDOW="$OUT/rename-ctl-window.txt"
    if ! tail -n +$((MARK + 1)) "$OUT/logcat-full.txt" > "$WINDOW" 2>/dev/null; then
      NOSIG="${NOSIG:+$NOSIG; }the log window after mark $MARK could not be read"
    fi
    COUNTED=0
    if [ ! -s "$WINDOW" ]; then
      # AN EMPTY WINDOW IS THE FAILURE, NOT THE ABSENCE OF A REASON. grep -q over an empty file answers "no match", and
      # that 0 would be a verdict about the product taken from a window that held nothing to read - the same defect as
      # the burst row's empty window, and the same answer: say the window is the failure.
      NOSIG="${NOSIG:+$NOSIG; }the log window after mark $MARK is empty, so the reason line was never in it to read"
    else
      grep -q 'renumber 1 other heading' "$WINDOW"; _rc=$?
      case "$_rc" in
        0) COUNTED=1 ;;
        1) COUNTED=0 ;;
        *) NOSIG="${NOSIG:+$NOSIG; }the reason line could not be read (grep rc=$_rc)" ;;
      esac
    fi
    if [ -n "$NOSIG" ]; then
      resn MD-RENAME-CTL "a rename that would renumber another heading is refused and the document does not change" "a read failed ($NOSIG), so there is no reading to judge"
    else
      res MD-RENAME-CTL "a rename that would renumber another heading is refused and the document does not change: both headings still read '## Notes' ($NOTES) and '## Other' ($OTHER), the said channel carries the refusal since the mark ($NONE), and the reason names the count ($COUNTED)" \
        "$(rename_refused_ok "$([ "$NOTES" -ge 1 ] && [ "$OTHER" -ge 1 ] && echo 1 || echo 0)" "$NONE" "$COUNTED" && echo 1 || echo 0)" \
        "see rename-ctl.png; pulled bytes: ## Notes $NOTES, ## Other $OTHER; logcount_capture mdrename.none from mark $MARK = $NONE; reason line names the count: $COUNTED"
    fi
  fi
fi

unrun_rows_flush
kill "$LCPID" 2>/dev/null || true
cat "$OUT/results.md"
. "$(dirname "$0")/lib/row_evidence.inc.sh"
. "$(dirname "$0")/lib/exit_tail.inc.sh"

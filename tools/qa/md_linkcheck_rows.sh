#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort "Markdown: Check Links" rows. Usage: md_linkcheck_rows.sh app-debug.apk outdir
#
# A DRAFT FOR QA TO ADOPT, the fourth of the markdown row drafts (toc, rename, snippet packs, and this). Dispatch is QA's.
#
# WHAT THESE TWO ROWS PROVE, AND WHY THE CONTROL IS BESIDE THE ROW
#   MD-LINKCHECK      a document with a dead fragment and a missing file is reported by LINE AND TARGET, not by a count,
#                     and the command writes nothing - the file is pulled back afterwards and its bytes are unchanged
#   MD-LINKCHECK-CTL  a document whose links all resolve says so AND says how many urls it did not fetch, so a document
#                     that is all urls cannot read as "no dead links" having looked at nothing
#
#   THE CONTROL IS THE SENTENCE THIS FEATURE EXISTS TO DELETE. "No dead links" reported by a check that skipped every url
#   is the same defect as a warning that always fires: the reader is told the document is fine by something that never
#   looked. The count of skipped urls is part of the answer, and the control row asserts it is there.
#
#   AND THE ASSERTING ROW IS NOT A COUNT. A count of dead links tells a reader nothing they can act on, so the notice must
#   carry the line number and the target of each one; a build that says "2 broken links" and stops fails here.
#
# NO LOGCAT READER IS USED HERE, DELIBERATELY. The answer is on the status line, which is in the accessibility tree, so
# the row reads the dump it already has to take. That keeps this script out of the logcount dependency the other drafts
# carry and lets it run in a tree that has not landed those readers yet.
#
# THE FIXTURES are two markdown files in /sdcard/Documents/kpproj, pushed and opened with the tree the other row drivers
# establish; a fixture that never opened is NO-SIGNAL by name rather than a verdict about the feature.

# --- the decisions, at file scope so helper_defs_check can see them ------------------------------------------------
# THE ASSERTING FIXTURE HAS EXACTLY TWO DEAD LINKS ON LINE 3 - one fragment naming no heading, one relative file that is
# not there - and one http url that must be counted as skipped. So a correct answer names both dead targets, both on line
# 3, and says one url was not fetched. Asserting the targets rather than the count is the point: "2 broken links" alone
# would pass a build that found the wrong two.
LINK_DEAD_COUNT=2
LINK_SKIPPED=1
# THE FILE MUST BE UNTOUCHED, AND THAT IS A TERM OF THE VERDICT RATHER THAN A LINE IN THE EVIDENCE CELL. It was computed
# and not voted once, so a build that rewrote the document could go green while its own cell said the file had changed.
link_bad_ok() { # says_broken(1/0) line(1/0) fragment(1/0) file(1/0) skipped(1/0) bytes_unchanged(1/0)
  [ "$1" = 1 ] && [ "$2" = 1 ] && [ "$3" = 1 ] && [ "$4" = 1 ] && [ "$5" = 1 ] && [ "$6" = 1 ]
}
link_ok_ok() { # says_all_resolve(1/0) names_the_skipped_count(1/0) says_no_broken(1/0)
  [ "$1" = 1 ] && [ "$2" = 1 ] && [ "$3" = 1 ]
}

# THE SENTENCE-TO-FLAGS STEP IS A FUNCTION SO THE SELF-TEST CAN FEED IT SENTENCES. Asserting the conjunction itself
# (link_bad_ok 1 1 1 1 1 1 returning 1) is true by construction and catches nothing but a typo in `&&`; the part that can
# be wrong is which words in a sentence set which flag, and that is what these two classify.
#
# THE PHRASES ARE THE PRODUCT'S OWN FORMAT, from MdLinkCheck.summary: "N broken links: line L target - reason; ..." and
# "All N link(s) resolve (K url(s) not fetched)". They are phrases rather than bare words on purpose: a bare "resolve"
# matches "the links could not resolve" and a bare "broken" reds a sentence that says "no broken links".
classify_bad() { # sentence -> B_BROKEN B_LINE B_FRAG B_FILE B_SKIP
  B_BROKEN=0; B_LINE=0; B_FRAG=0; B_FILE=0; B_SKIP=0
  case "$1" in *"$LINK_DEAD_COUNT broken link"*) B_BROKEN=1 ;; esac
  case "$1" in *"line 3 "*) B_LINE=1 ;; esac
  case "$1" in *"#nowhere"*) B_FRAG=1 ;; esac
  case "$1" in *"missing.md"*) B_FILE=1 ;; esac
  case "$1" in *"$LINK_SKIPPED url"*) B_SKIP=1 ;; esac
}
classify_ok() { # sentence -> K_ALL K_SKIP K_NOBROKEN
  K_ALL=0; K_SKIP=0; K_NOBROKEN=1
  case "$1" in *"link(s) resolve"*) K_ALL=1 ;; esac
  case "$1" in *"$LINK_SKIPPED url"*) K_SKIP=1 ;; esac
  case "$1" in *"broken link"*) K_NOBROKEN=0 ;; esac
}
expect() { # label want got
  if [ "$2" = "$3" ]; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s (want %s got %s)\n' "$1" "$2" "$3"; SELF_TEST_FAILED=$((SELF_TEST_FAILED+1)); fi
}
SELF_TEST_FAILED=0

if [ "${1:-}" = "--self-test" ]; then
  # THE SENTENCES ARE THE PRODUCT'S OWN, INCLUDING THE TWO THAT INVERT. "the links could not resolve" contains the word
  # this row used to match on, and "no broken links" contains the word it used to red on - both are here so the
  # classification is what is being tested, not the conjunction around it.
  classify_bad "2 broken links: line 3 #nowhere - no heading in this document has the anchor '#nowhere'; line 3 missing.md - nothing at /sdcard/Documents/kpproj/missing.md (1 url(s) not fetched)"
  expect 'the real sentence sets all five flags' 1 "$(link_bad_ok "$B_BROKEN" "$B_LINE" "$B_FRAG" "$B_FILE" "$B_SKIP" 1 && echo 1 || echo 0)"
  classify_bad "2 broken links: line 3 #nowhere - no heading in this document has the anchor '#nowhere' (1 url(s) not fetched)"
  expect 'the missing file not named: the fourth term fails' 0 "$(link_bad_ok "$B_BROKEN" "$B_LINE" "$B_FRAG" "$B_FILE" "$B_SKIP" 1 && echo 1 || echo 0)"
  classify_bad "2 broken links (1 url(s) not fetched)"
  expect 'a count with no line: the reader cannot go there' 0 "$(link_bad_ok "$B_BROKEN" "$B_LINE" "$B_FRAG" "$B_FILE" "$B_SKIP" 1 && echo 1 || echo 0)"
  classify_bad "the links could not resolve"
  expect 'a sentence saying they could NOT resolve is not a broken-link report' 0 "$(link_bad_ok "$B_BROKEN" "$B_LINE" "$B_FRAG" "$B_FILE" "$B_SKIP" 1 && echo 1 || echo 0)"
  classify_bad "2 broken links: line 3 #nowhere; line 3 missing.md"
  expect 'the skipped url not counted' 0 "$(link_bad_ok "$B_BROKEN" "$B_LINE" "$B_FRAG" "$B_FILE" "$B_SKIP" 1 && echo 1 || echo 0)"
  classify_bad "2 broken links: line 3 #nowhere; line 3 missing.md (1 url(s) not fetched)"
  expect 'a document that was rewritten: the sixth term fails' 0 "$(link_bad_ok "$B_BROKEN" "$B_LINE" "$B_FRAG" "$B_FILE" "$B_SKIP" 0 && echo 1 || echo 0)"
  classify_ok "All 1 link(s) resolve (1 url(s) not fetched)"
  expect 'the control sentence passes, and names the skipped url' 1 "$(link_ok_ok "$K_ALL" "$K_SKIP" "$K_NOBROKEN" && echo 1 || echo 0)"
  classify_ok "All 1 link(s) resolve"
  expect 'all resolve with the skipped count dropped' 0 "$(link_ok_ok "$K_ALL" "$K_SKIP" "$K_NOBROKEN" && echo 1 || echo 0)"
  classify_ok "the links could not resolve (1 url(s) not fetched)"
  expect 'the inverted sentence does not count as all-resolve' 0 "$(link_ok_ok "$K_ALL" "$K_SKIP" "$K_NOBROKEN" && echo 1 || echo 0)"
  classify_ok "1 broken link: line 3 #nowhere"
  expect 'a broken-link sentence is not an all-clear' 0 "$(link_ok_ok "$K_ALL" "$K_SKIP" "$K_NOBROKEN" && echo 1 || echo 0)"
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
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/unrun_rows.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/screen.inc.sh"   # texts(), status(), tapt(): the readers the libs below call
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"      # crashed(): row_cells' guard asks whether the app died
# alive() IS THE DRIVER'S OWN, because it needs $PKG and every driver that uses the row guard defines it. A library that
# calls it without defining it is the silent failure lib/openfile.inc.sh's header describes: command not found at the
# first call, the guard's own read returns nothing, and the cell abstains two steps later in the product's language.
alive() { adb shell pidof "$PKG" >/dev/null 2>&1 || { sleep 2; adb shell pidof "$PKG" >/dev/null 2>&1; }; }

DIR=/sdcard/Documents/kpproj
adb shell mkdir -p "$DIR"
# lc_bad.md: line 3 carries a fragment that names no heading, a relative file that is not there, and an http url that must
# be counted as skipped. lc_ok.md is the control: one fragment that resolves and one url, so a correct answer is "all
# resolve" AND "one url not fetched".
printf '# Title\n\nsee [gone](#nowhere) and [doc](missing.md) and [web](https://example.test)\n' > "$OUT/lc_bad.md"
printf '# Title\n\nsee [here](#title) and [web](https://example.test)\n' > "$OUT/lc_ok.md"
adb push "$OUT/lc_bad.md" "$DIR/lc_bad.md" >/dev/null
adb push "$OUT/lc_ok.md" "$DIR/lc_ok.md" >/dev/null
PUSHED=$(adb shell "ls $DIR 2>/dev/null" | tr -d '\r')
for f in lc_bad.md lc_ok.md; do
  case "$PUSHED" in *"$f"*) : ;; *) echo "FATAL: $f did not reach $DIR, so the rows below would measure an empty file" >&2; exit 2 ;; esac
done

open_file() { ctrl p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }
open_name() { dump "$1" >/dev/null; grep -o "text=\"$2\"" "$OUT/$1.xml" | head -1 | sed 's/text="//;s/"$//'; }
pull() { rm -f "$OUT/$1.pulled"; adb pull "$DIR/$1" "$OUT/$1.pulled" >/dev/null 2>&1 && [ -f "$OUT/$1.pulled" ]; }
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }
# THE ANSWER, OFF THE STATUS LINE. The command says its sentence on the said channel, and the status line is in the
# accessibility tree, so the dump the row already takes carries it: no logcat reader.
#
# THE PREFIX IS THE PRODUCT'S, NOT THIS ROW'S GUESS: MainActivity.checkMarkdownLinks emits
# say("mdlink.check", "Check Links: " + MdLinkCheck.summary(r)), so "Check Links: " is the first thing the sentence
# carries. If that prefix changes, every run here is NO-SIGNAL by name rather than a verdict - and the phrase it is
# matched with lives in one place, here, so a wording change is a one-line edit and not a hunt.
notice() { # dump-name -> the Check Links sentence, or nothing
  dump "$1" >/dev/null 2>&1 || return 1
  grep -o 'Check Links: [^"]*' "$OUT/$1.xml" | head -1 | sed 's/^Check Links: //'
}

# --- MD-LINKCHECK: the dead ones by line and target, and the document untouched --------------------------------------
MARKED=0
open_file lc_bad.md
if [ -z "$(open_name lc_bad lc_bad.md)" ]; then
  resn MD-LINKCHECK "a dead link is reported by its line and its target, and the command writes nothing" "the fixture never opened (no node naming lc_bad.md in lc_bad.xml), so the press below measured a screen this row did not set up"
else
  palcmd "Markdown: Check Links"
  shot linkcheck
  if ! pull lc_bad.md; then
    resn MD-LINKCHECK "a dead link is reported by its line and its target, and the command writes nothing" "the file could not be pulled back from $DIR after the press, so its bytes were never read"
  else
    SAID=$(notice linkcheck) || SAID=""
    NOSIG=""
    [ -n "$SAID" ] || NOSIG="the status line carried no Check Links sentence in linkcheck.xml"
    # THE DOCUMENT IS NOT THIS COMMAND'S TO CHANGE, AND THAT IS BYTES, NOT SUBSTRINGS. Two greps proved two links
    # survived; a command that reformatted the file or appended a line would pass them. cmp proves the claim the clause
    # makes, and it is a term of the verdict below rather than a line in the cell.
    UNCHANGED=0
    cmp -s "$OUT/lc_bad.md" "$OUT/lc_bad.md.pulled" && UNCHANGED=1
    if [ -n "$NOSIG" ]; then
      resn MD-LINKCHECK "a dead link is reported by its line and its target, and the command writes nothing" "a read failed ($NOSIG), so there is no reading to judge"
    else
      classify_bad "$SAID"
      res MD-LINKCHECK "a dead link is reported by its line and its target, and the command writes nothing: the sentence is \"$SAID\", which names both dead targets on line 3 and the one url it did not fetch, and the file is byte-identical afterwards" \
        "$(link_bad_ok "$B_BROKEN" "$B_LINE" "$B_FRAG" "$B_FILE" "$B_SKIP" "$UNCHANGED" && echo 1 || echo 0)" \
        "see linkcheck.png; said: \"$SAID\"; broken-count said: $B_BROKEN, line 3 said: $B_LINE, #nowhere said: $B_FRAG, missing.md said: $B_FILE, skipped url said: $B_SKIP; cmp original vs pulled: unchanged=$UNCHANGED"
    fi
  fi
fi

# --- MD-LINKCHECK-CTL: everything resolves, and the skipped count is still said ------------------------------------
open_file lc_ok.md
if [ -z "$(open_name lc_ok lc_ok.md)" ]; then
  resn MD-LINKCHECK-CTL "a document whose links resolve says so and still says how many urls it did not fetch" "the fixture never opened (no node naming lc_ok.md in lc_ok.xml), so the press below measured a screen this row did not set up"
else
  palcmd "Markdown: Check Links"
  shot linkcheck-ctl
  SAID2=$(notice linkcheck-ctl) || SAID2=""
  if [ -z "$SAID2" ]; then
    resn MD-LINKCHECK-CTL "a document whose links resolve says so and still says how many urls it did not fetch" "the status line carried no Check Links sentence in linkcheck-ctl.xml, so nothing was read"
  else
    classify_ok "$SAID2"
    res MD-LINKCHECK-CTL "a document whose links resolve says so and still says how many urls it did not fetch: the sentence is \"$SAID2\"" \
      "$(link_ok_ok "$K_ALL" "$K_SKIP" "$K_NOBROKEN" && echo 1 || echo 0)" \
      "see linkcheck-ctl.png; said: \"$SAID2\"; all-resolve said: $K_ALL, skipped url said: $K_SKIP, no broken-link phrase: $K_NOBROKEN"
  fi
fi

unrun_rows_flush
kill "$LCPID" 2>/dev/null || true
cat "$OUT/results.md"
. "$(dirname "$0")/lib/row_evidence.inc.sh"
. "$(dirname "$0")/lib/exit_tail.inc.sh"

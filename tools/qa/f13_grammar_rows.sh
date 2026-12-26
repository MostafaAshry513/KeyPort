#!/usr/bin/env bash
# KeyPort F13 rows: the grammar for each extra language actually resolves, read from the app's own log.
# Usage: f13_grammar_rows.sh app-debug.apk outdir
#
# F13's acceptance line was "C, C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile files are coloured
# (visual check per language)", which only a picture can judge. The property asserted here is the resolution
# behind it: opening a file with that extension must make the app resolve the matching TextMate grammar.
#
# The app answers that question itself. Syntax.language() logs "tm: <scope> -> resolved" only after
# TextMateLanguage.create() returned, and that call throws when the scope has no registered grammar, so a
# missing grammar logs "tm: <scope> -> not found" and then fails as it did before. Nothing falls back to plain
# text silently, and the row reads that line from logcat for the file it just opened.
#
# GRAMMAR_OFF=1 runs the same steps against a build with the extra grammars removed from the assets
# (tools/qa/mutations/grammars-off.patch). Every row must FAIL there and F13CTL passes only when all of them do:
# a grammar that quietly fails to load would look exactly like a grammar that works. The count is not written here or
# anywhere else: row() counts the rows it is given and F13CTL reads that count, so a row added below is covered by the
# control build without a second list to keep in step - this sentence used to say "all nine" and went stale the first
# time a row was added.
#
# GRAMMARS_ABSENT=1 and GRAMMARS_MISSING=1 run against builds where the index, or one grammar file the index points
# at, is not there at all (tools/qa/mutations/grammars-absent.patch, grammars-missing-grammar.patch). That is a
# different path in the loader from a file that exists and does not parse, and it produces a different exception,
# while the user sees the same thing: no grammars. F13ABSENT covers both - one row, because the property is the same
# (the failure is named, the app is up, no count is claimed) and a second row would assert the same property twice.
#
# F13BROKEN's count assertion is structural: the row reads languages-extra.json from the tree it ships in, counts the
# entries, and requires the logged number to equal that count. A literal 9 (or 14) would make adding a grammar to the
# index red the row for a reason that is not a regression, and a row that reds for the wrong reason gets disabled.
#
# GRAMMARS_BROKEN=1 runs against a build whose languages-extra.json is truncated mid-string
# (tools/qa/mutations/grammars-broken.patch). F13BROKEN then requires the app to name that file in logcat, to still
# be running, and to still resolve source.python from languages.json. On an intact build the same row requires the
# absence of that line and the presence of the count the app reports after loading. Before the fix in Syntax.init
# the parse error was swallowed by runCatching, so on the broken build the app lost every grammar of that
# index (nine languages) and said nothing at all: the row reads the one line that separates the two behaviours.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-f13-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
mkdir -p "$OUT"; : > "$OUT/results.md"
# THE COLD START IS THE LIBRARY'S NOW (kp-191), AND THIS IS THE FIRST OF THE THREE FILES WHOSE HOST SELF-TEST RUNS WITH
# ADB=false. Its copy called $ADB directly and so did the library until kp-189, which is why this file could not convert
# before it: f13_grammar_selftest.sh sources this script with ADB=false and no device, and a bare binary in the library
# would have made that test try to drive a real adb. The indirection is in the library now, so both still hold.
# What this file's copy differed in: it had no storage_grant step (and still has none - it does not source
# lib/storage.inc.sh, so the library's `command -v storage_grant` guard skips it), no ANR-dialog handling at all, forty
# dumps rather than a clock bound, and no 'Welcome' acceptance. THE MISSING DIALOG HANDLING IS THE ONE WAY A VERDICT
# COULD MOVE: a dialog left on screen used to be read as whatever came next, and the library dismisses it and restarts the
# app. A row that changes across this commit is a question for a run, not for this comment.
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v time > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
declare -A K=([o]=43 [enter]=66 [s]=47 [slash]=76)
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tap_text() { dump "$1" >/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt()  { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
alive() { $ADB shell pidof $PKG >/dev/null; }

# ---- row predicates: pure, so f13_grammar_selftest.sh can run them on synthetic logcat ----
f13_ok() { # tab  log-line  scope  -> the app resolved that scope for the file it opened
  { [ -n "$1" ] && [ "$2" = "tm: $3 -> resolved" ]; } && echo 1 || echo 0; }
f13count_ok() { # logged-count  index-entries  -> the number reported is the number the index lists
  # structural, not a literal: adding a grammar to languages-extra.json must not red this row, a log that reports a
  # different number than the file lists must. An unreadable index (no number at all) is never a match.
  { [ -n "$1" ] && [ -n "$2" ] && [ "$1" = "$2" ]; } && echo 1 || echo 0; }
f13intact_ok() { # unreadable-lines  logged-count  index-entries
  { [ "$1" = 0 ] && [ "$(f13count_ok "$2" "$3")" = 1 ]; } && echo 1 || echo 0; }
f13broken_ok() { # unreadable-lines  alive  python-resolved
  # the file is there and does not parse: the app must name it, must stay up, and the other index must still work
  { [ "$1" -ge 1 ] && [ "$2" = 1 ] && [ "$3" -ge 1 ]; } && echo 1 || echo 0; }
f13gone_ok() { # unreadable-lines  count-lines  alive  python-resolved
  # the file is not there at all: same user-visible state (no grammars), different exception, and a build that still
  # reports a count is claiming it loaded something it did not
  { [ "$1" -ge 1 ] && [ "$2" = 0 ] && [ "$3" = 1 ] && [ "$4" -ge 1 ]; } && echo 1 || echo 0; }

# THE PICKER IS SCROLLED BY THE LIST'S OWN BOUNDS AND THE LIST'S OWN MOVEMENT (lib/safpick.inc.sh). The old loop swiped
# a fixed 400,1300 -> 400,500 five times and assumed the target was within five swipes of the top of a list it never
# measured: on a 1080x2340 device it stopped at f13.go..f13.sql and F13-RS / F13-DOCKER reported tab none / log none
# while every row passed on 1080x2400. The library derives the swipe from the scrollable node, stops when two successive
# dumps are identical (a list that ended), and tells that apart from a scroll that ran out - with the count, the
# movement and the bounds in PICKER_WHY, which every F13 row already carries in its cell.
. "$(cd "$(dirname "$0")" && pwd)/lib/safpick.inc.sh"
if [ "${F13_PREDICATES_ONLY:-0}" = 1 ]; then return 0 2>/dev/null || exit 0; fi
HERE=$(cd "$(dirname "$0")" && pwd)
# the index the count is measured against: read from the tree this script ships in, never written here
INDEX_JSON=$HERE/../../app/src/main/assets/textmate/languages-extra.json
ENTRIES=$(python3 -c "import json,sys;print(len(json.load(open(sys.argv[1]))['languages']))" "$INDEX_JSON" 2>/dev/null || echo "")

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif ADB get-state >/dev/null 2>&1; then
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
ROWN=0; ROWPASS=0
row() { ROWN=$((ROWN+1)); [ "$3" = 1 ] && ROWPASS=$((ROWPASS+1))
  if [ "${GRAMMAR_OFF:-0}" = 1 ]; then
    if [ "$3" = 1 ]; then res "$1-CTRL" "$2 [control build: extra grammars removed]" 0 "$4"; else res "$1-CTRL" "$2 [control build: extra grammars removed]" 1 "$4"; fi
  else res "$1" "$2" "$3" "$4"; fi; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logtail(){ tail -n +${LOGMARK:-1} "$OUT/logcat-full.txt"; }
# HIGHLIGHTING IS NOT THERE AT THE FIRST FRAME ANY MORE. The grammar indexes load off the startup thread, so a document
# opened before they register is drawn as plain text and takes its language when the app says so. A row that judged the
# first frame, or that slept a fixed number of seconds and hoped, would pass on a build where the grammars never arrive
# at all - so every row in this file that reads a "tm: <scope> ->" line waits on the app's own ready line first, and a
# run where that line never appears is a FAIL of the wait, not a quiet pass of the row. Bounded, and it says how long
# it waited.
GRAMMAR_READY_WAIT=${GRAMMAR_READY_WAIT:-40}
grammar_ready() { # 1 when the app said the grammars are in, 0 when the wait ran out
  local n=0
  while [ "$n" -lt "$GRAMMAR_READY_WAIT" ]; do
    grep -q 'syntax: grammars ready' "$OUT/logcat-full.txt" 2>/dev/null && { GRAMMAR_READY_S=$n; return 0; }
    sleep 1; n=$((n+1))
  done
  GRAMMAR_READY_S=$n; return 1
}
catfile() { $ADB exec-out cat "/sdcard/Download/$1" 2>/dev/null; }
# The file is pushed, then opened through the SAF picker (the app has no VIEW intent filter).
# THE PICKER IS SCROLLED FROM THE DUMP'S OWN BOUNDS, NOT A FIXED COORDINATE. The list is a scrollable node; its
# bounds give the swipe start/end (inside the list), and the target is looked for in each fresh dump until it is
# present, with a bounded number of swipes. When the target never appears the failure names it (PICKER_WHY) instead
# of returning 1 silently. The old code swiped a hard-coded 400,1300 -> 400,500 five times, which on a 1080x2340
# picker left the list at f13.go..f13.sql and never reached f13.rs / Dockerfile.
# NOT lib/openfile.inc.sh's function and deliberately not renamed to it: this leg opens a file that was pushed to
# /sdcard/Download and scrolled to inside the picker, which is a different route from the tree picker the shared
# openfile() takes. It carries the name openfile_download() so it cannot shadow the lib's function in a script that
# sources both.
openfile_download() { # name  (fixture already in /tmp/f13in/)
  $ADB push "/tmp/f13in/$1" "/sdcard/Download/$1" >/dev/null
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///sdcard/Download/$1" >/dev/null 2>&1; sleep 2
  $ADB shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
  picker_scroll_to "$1" && return 0
  tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Download$'
  picker_scroll_to "$1" && return 0
  return 1; }
mkdir -p /tmp/f13in
printf 'package main\n\nfunc main() {\n\tprintln("hi")\n}\n' > /tmp/f13in/f13.go
printf 'const n: number = 1\nfunction add(a: number, b: number) { return a + b }\n' > /tmp/f13in/f13.ts
printf 'name: keyport\nlist:\n  - one\n  - two\n' > /tmp/f13in/f13.yaml
printf '[section]\nname = "keyport"\ncount = 3\n' > /tmp/f13in/f13.toml
printf 'SELECT id, name FROM files WHERE id = 1;\n' > /tmp/f13in/f13.sql
printf 'x = 1\n' > /tmp/f13in/f13.rb
# THE REACT FIXTURES ARE WHAT THE TWO ROWS BELOW OPEN. openfile pushes /tmp/f13in/<name>; without these two lines the
# rows would push nothing and report NO-SIGNAL on every run, which reads like an unproven build instead of a missing
# fixture. Both files are JSX on purpose: the point of the two grammars is the tags.
printf 'import React from "react"\n\nexport function App() {\n  return <div className="app">hi</div>\n}\n' > /tmp/f13in/f13.tsx
printf 'export function App() {\n  return <div className="app">hi</div>\n}\n' > /tmp/f13in/f13.jsx
printf '#include <stdio.h>\n\nint main(void) { return 0; }\n' > /tmp/f13in/f13.c
printf '#include <iostream>\n\nint main() { std::cout << 1; return 0; }\n' > /tmp/f13in/f13.cpp
printf 'fn main() {\n    let x: i32 = 1;\n    println!("{}", x);\n}\n' > /tmp/f13in/f13.rs
printf 'FROM alpine:3.19\nRUN apk add --no-cache curl\n' > /tmp/f13in/Dockerfile
# THE FIXTURE HAS TO BE LONGER THAN THE LIST, OR THE ROW NEVER SCROLLS. The first proof run's eleven cells all read
# "picker no scroll needed (the row was on the picker's first dump)": nine targets fit on a 1080x2340 list, so every one
# was above the fold and the derived swipe was never exercised - the fix was unproven exactly where the red appeared, and
# only the cell said so. These fillers sort before every target in both orderings (a digit sorts before 'D' and before
# 'f' whether or not the comparator ignores case), so f13.rs and Dockerfile are below the fold and a scroll is the only
# way to reach them.
#
# THEY MUST NOT MOVE ANY OTHER ROW. Nothing in this script counts the folder's files, and the rows below open their own
# file by name, so the only thing the fillers change is how far the picker has to scroll - which is the point.
for i in $(seq -w 1 28); do printf 'filler %s\n' "$i" > "/tmp/f13in/0-filler-$i.txt"; done
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
# PUSHED ONCE, BEFORE THE FIRST ROW, and they stay for the run. The count is checked, because a fixture that did not land
# would put every target back above the fold and produce eleven green cells that prove nothing.
# THE NAMESPACE IS CLEARED BEFORE IT IS PLANTED, AND THE COUNT IS OF WHAT THIS RUN PLANTED. The count below was a glob
# over /sdcard/Download/0-filler-*.txt, so a run that died before its cleanup left fillers that the next run counted as
# its own: the precondition passed on files this row never pushed, which is a green on a setup it did not establish.
# Clearing first makes the glob and the planting the same set, and the per-name check after it makes the count exact
# rather than a threshold with slack.
$ADB shell 'rm -f /sdcard/Download/0-filler-*.txt' >/dev/null 2>&1
for f in /tmp/f13in/0-filler-*.txt; do $ADB push "$f" "/sdcard/Download/$(basename "$f")" >/dev/null 2>&1; done
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download >/dev/null 2>&1
FILLERS=0; FILLER_MISSING=""
for i in $(seq -w 1 28); do
  if $ADB shell "ls /sdcard/Download/0-filler-$i.txt 2>/dev/null" | grep -q .; then FILLERS=$((FILLERS + 1)); else FILLER_MISSING="$FILLER_MISSING $i"; fi
done
printf '\nFixture: %s of 28 filler file(s) this run planted are in /sdcard/Download before the rows (the picker must scroll past them to reach any target)%s\n' "${FILLERS:-0}" "${FILLER_MISSING:+; missing:$FILLER_MISSING}" >> "$OUT/results.md"
if [ "${FILLERS:-0}" -lt 28 ]; then
  echo "PRECONDITION NOT ESTABLISHED: ${FILLERS:-0} of the 28 filler files this run planted reached /sdcard/Download (missing:$FILLER_MISSING), so the picker's list may still fit the screen and the derived scroll would never run; nothing below this line measured anything" >&2
  echo '| FIXTURE | the picker fixture is longer than the list | NO-SIGNAL: the filler files did not land, so no row below could exercise the scroll | results.md |' >> "$OUT/results.md"
  kill $LCPID 2>/dev/null
  exit 3
fi
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
$ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 15

# ===== one row per language: the app resolved that scope's grammar for that file =====
grammar_row() { # id  file  scope  label
  markl
  openfile_download "$2"; local opened=$?
  # the grammar for this file may still be loading: wait on the app's ready line, never on a fixed sleep
  grammar_ready || { row "$1" "$4: the app never said its grammars were ready inside ${GRAMMAR_READY_WAIT}s, so nothing about $3 was measured" 0 "$1.xml; logcat has no 'syntax: grammars ready' line"; return 0; }
  sleep 2
  local line; line=$(logtail | grep -F "tm: $3 ->" | tail -1 | sed -E 's/.*(tm: [^ ]+ -> [a-z ]+).*/\1/')
  local tab; tab=$(texts "$1" >/dev/null; grep -oE "text=\"(● )?$2\"" "$OUT/$1.xml" | head -1 | sed 's/text="//;s/"$//;s/^● //')
  local ok; ok=$(f13_ok "$tab" "$line" "$3")
  [ "$opened" = 0 ] || ok=0
  # THE BOUNDS ARE IN THE CELL ON A PASS TOO. lib/safpick.inc.sh derives the swipe from the scrollable node and keeps the
  # old constant for a dump that carries none - and a pass that used the constant reads exactly like a pass that derived,
  # which is a green that tells you nothing. So every F13 row states the bounds it scrolled over, and a run where the
  # derivation did not happen says DERIVATION-NOT-RUN in its own words instead of leaving it to a log line.
  # picker_cell() IS THE LIBRARY'S, and it tells three cases apart: the bounds that were scrolled, a first-dump pass where
  # no scroll was needed, and a run where the old constant was used. My inline version said "the old constant was used" when
  # PICKER_BOUNDS was empty, which is also what a row found on the picker's first dump looks like - a cell asserting a
  # fallback that never happened. The fixer caught that; this uses the same helper the five swept scripts use.
  local deriv; deriv=$(picker_cell)
  row "$1" "$4: a $2 file opens and the app resolves $3 (tab '${tab:-none}', log '${line:-none}'; picker $deriv${PICKER_WHY:+; picker: $PICKER_WHY})" \
    "$ok" "$1.xml; logcat '$PKG' tm line: ${line:-none}; picker $deriv${PICKER_WHY:+; picker: $PICKER_WHY}"
}
# EVERY FIXTURE A ROW OPENS HAS TO EXIST BEFORE THE FIRST ROW RUNS. openfile pushes /tmp/f13in/<name>, so a name with
# no printf above is a row that pushes nothing and reports NO-SIGNAL on every run - which reads like an unproven build
# rather than a missing fixture. That is how F13-TSX and F13-JSX were first written: the rows were added and the two
# printf lines were not, and the only thing that would have said so is a device run that opened nothing.
#
# THE LIST COMES FROM THE ROWS THEMSELVES, not from a second list to keep in step: every grammar_row call names the file
# it opens, so a row added without its fixture fails here, by name, before a device is touched.
for _f in $(grep -oE '^grammar_row [A-Za-z0-9-]+[[:space:]]+[A-Za-z0-9._-]+' "$0" | awk '{print $3}'); do
  [ -f "/tmp/f13in/$_f" ] || { echo "harness: grammar_row opens '$_f' and /tmp/f13in/$_f is never written - the row would push nothing and report NO-SIGNAL" >&2; exit 2; }
done

grammar_row F13-GO    f13.go     source.go         "Go grammar"
grammar_row F13-TS    f13.ts     source.ts         "TypeScript grammar"
grammar_row F13-YAML  f13.yaml   source.yaml       "YAML grammar"
grammar_row F13-TOML  f13.toml   source.toml       "TOML grammar"
grammar_row F13-SQL   f13.sql    source.sql        "SQL grammar"
grammar_row F13-C     f13.c      source.c          "C grammar"
grammar_row F13-CPP   f13.cpp    source.cpp        "C++ grammar"
grammar_row F13-RS    f13.rs     source.rust       "Rust grammar"
grammar_row F13-DOCKER Dockerfile source.dockerfile "Dockerfile grammar"
grammar_row F13-RUBY  f13.rb     source.ruby       "Ruby grammar"
# THE REACT GRAMMARS ARE THEIR OWN SCOPES, and JavaScript React's is vscode's source.js.jsx: a row that named
# source.jsx would assert a scope no grammar declares and pass on a build that resolved nothing.
grammar_row F13-TSX   f13.tsx    source.tsx        "TypeScript React grammar"
grammar_row F13-JSX   f13.jsx    source.js.jsx     "JavaScript React grammar"

# ===== the line-comment prefix for a language the app has no grammar for =====
# 0068 put the line-comment prefix in one table keyed by scope and named .rb as source.ruby. It was source.rb, which no
# grammar answers, so the table returned null for every Ruby file; Ctrl+/ reads that table (EditOps.toggleComment ->
# commentPrefix -> CommentSyntax.linePrefix(scope)) and with a null prefix it returned false and did nothing, while the
# file still opened and looked fine. The row reads the BUFFER, not the status line: it types a digit, saves, and reads
# the bytes back off the device, so the save path is proven before the chord is judged - a chord that did nothing and a
# save that did nothing read the same from the outside, and only the digit tells them apart.
# The id does not go through row(), so the control build's F13CTL count is untouched: none of these three asserts that a
# grammar is present, and on a build with the extra grammars removed they must still pass.
printf 'x = 1\n' > /tmp/f13in/f13.rb
markl
if openfile_download f13.rb; then
  sleep 3
  RB_SCOPE=$(logtail | grep -F 'tm: source.ruby ->' | tail -1 | sed -E 's/.*(tm: [^ ]+ -> [a-z ]+).*/\1/')
  RB_OLD=$(logtail | grep -F 'tm: source.rb ->' | tail -1 | sed -E 's/.*(tm: [^ ]+ -> [a-z ]+).*/\1/')
  res F13-RB-SCOPE "a .rb file opens and the app names its scope source.ruby, the key the comment table and the grammar index both use, rather than source.rb (line: '${RB_SCOPE:-none}')" \
    "$([ -n "$RB_SCOPE" ] && [ -z "$RB_OLD" ] && echo 1 || echo 0)" \
    "logcat: ${RB_SCOPE:-no 'tm: source.ruby ->' line}${RB_OLD:+; also '${RB_OLD}'}; f13.rb opened through the picker"
  $ADB shell input text '7'; sleep 1; ctrl s; sleep 3
  RB_W=$(catfile f13.rb | sed -n '1p')
  if [ "$RB_W" != "x = 17" ]; then
    echo "| F13-RB-CMT | Ctrl+/ in a .rb file inserts the table's line prefix, read back from the saved file | NO-SIGNAL: the typed digit did not reach the saved file (line 1 reads '${RB_W:-<no file>}' after typing 7 and Ctrl+S), so the save path is unproven and the chord was not judged | results.md; f13.rb on the device |" >> "$OUT/results.md" ; row_window_close
    echo "| F13-RB-TOGGLE | a second Ctrl+/ takes the prefix back off rather than adding a second one | NO-SIGNAL: same unproven save path as F13-RB-CMT | results.md |" >> "$OUT/results.md" ; row_window_close
  else
    ctrl slash; sleep 1; ctrl s; sleep 3
    RB_C=$(catfile f13.rb | sed -n '1p')
    # THE SCOPE NOW HAS A GRAMMAR, AND THE ROW DOES NOT PRETEND OTHERWISE. It read "a scope with no grammar of its own"
    # because when it was written the app had no Ruby grammar and the point was that the comment table is keyed by scope,
    # not by grammar. The Ruby grammar ships now, so that sentence would be a claim about the tree that the tree
    # contradicts, and a reader of a device result could not tell whether the row had tested the old world or this one.
    # What the row proves is unchanged and does not depend on a grammar either way: the chord reads the prefix the table
    # holds for the scope the app names, which is why it still passes on the control build with the grammars removed.
    res F13-RB-CMT "Ctrl+/ in a .rb file inserts the line prefix the scope table holds for source.ruby, read back from the saved file: the saved line reads '# x = 17'" \
      "$([ "$RB_C" = "# x = 17" ] && echo 1 || echo 0)" "line 1 after Ctrl+/ and Ctrl+S: '${RB_C}'"
    ctrl slash; sleep 1; ctrl s; sleep 3
    RB_T=$(catfile f13.rb | sed -n '1p')
    res F13-RB-TOGGLE "a second Ctrl+/ takes the prefix back off rather than adding a second one: the saved line reads 'x = 17' again" \
      "$([ "$RB_T" = "x = 17" ] && echo 1 || echo 0)" "line 1 after the second Ctrl+/ and Ctrl+S: '${RB_T}'"
  fi
else
  echo "| F13-RB-SCOPE | a .rb file opens and the app names its scope source.ruby | NO-SIGNAL: the .rb file never opened, so nothing about its scope was measured | results.md; PICKER_WHY |" >> "$OUT/results.md" ; row_window_close
  echo "| F13-RB-CMT | Ctrl+/ in a .rb file inserts the table's line prefix | NO-SIGNAL: the .rb file never opened, so the chord was pressed in whatever document was in front | results.md |" >> "$OUT/results.md" ; row_window_close
  echo "| F13-RB-TOGGLE | a second Ctrl+/ takes the prefix back off | NO-SIGNAL: the .rb file never opened | results.md |" >> "$OUT/results.md" ; row_window_close
fi

# ===== the control build for the comment table: one row red, one row green =====
# mutations/comment-off.patch makes CommentSyntax.linePrefix answer nothing, so Ctrl+/ in a .rb file falls through to the
# block delimiters - there are none for ruby - and the chord does nothing. That is the state the comment table was in for
# every Ruby file before 0068, and it is a regression rather than a sabotage: nothing throws, the file still opens and
# still looks right. The leg exists because F13-RB-CMT could otherwise be shown to fail only against old code.
# MEANT TO RED: F13-RB-CMT (and F13-RB-TOGGLE, which reads the same chord twice). MUST STAY GREEN: F13-RUBY, which
# asserts the grammar resolved and never reads the comment table - if that one reds too, the mutation reached a mechanism
# it was not aimed at and this leg stops meaning anything. This cell states the pair; the two rows keep their verdicts.
if [ "${COMMENT_OFF:-0}" = 1 ]; then
  CC_CMT=$(grep -c '^| F13-RB-CMT | .*| FAIL |' "$OUT/results.md" 2>/dev/null || true)
  CC_RUBY=$(grep -c '^| F13-RUBY | .*| PASS |' "$OUT/results.md" 2>/dev/null || true)
  # THE SAME RULE AS THE OTHER TWO CONTROL CELLS: a row that could not measure is not a mutation that missed. The chord
  # row abstains when the .rb file never opened or the saved bytes never came back, and this cell then has no reading of
  # the mutation, so it abstains too rather than blaming comment-off.patch for the harness.
  CC_NS=$(grep -c '^| F13-RB-CMT | .*| NO-SIGNAL |' "$OUT/results.md" 2>/dev/null || true)
  if [ ! -s "$OUT/results.md" ] || [ -z "$CC_CMT" ] || [ -z "$CC_RUBY" ] || [ -z "$CC_NS" ] || [ "${CC_NS:-0}" -ge 1 ]; then
    echo "| F13-RB-CTRL | control build (the comment table answers nothing): the row aimed at by comment-off.patch goes red and the grammar row stays green | NO-SIGNAL: the aimed row ABSTAINED on this build (${CC_NS:-0} NO-SIGNAL cell(s)), so the mutation has no reading here - see F13-RB-CMT's own cell | results.md |" >> "$OUT/results.md"; row_window_close
  else
    res F13-RB-CTRL "control build (the comment table answers nothing): the row aimed at by comment-off.patch goes red and the grammar row stays green, which is what makes the mutation narrow enough to mean something" "$([ "${CC_CMT:-0}" -ge 1 ] && [ "${CC_RUBY:-0}" -ge 1 ] && echo 1 || echo 0)" "F13-RB-CMT FAIL cells: ${CC_CMT:-0} (expect >= 1); F13-RUBY PASS cells: ${CC_RUBY:-0} (expect >= 1)"
  fi
fi

# ===== the definition file itself: a broken one must be reported, not swallowed =====
printf 'def main():\n    print("hi")\n' > /tmp/f13in/f13.py
markl
grammar_ready || true   # the ready line is absent by design when the index is broken; the wait is bounded either way
UNREAD=$(grep -c 'languages-extra\.json -> unreadable' "$OUT/logcat-full.txt")
COUNT=$(grep -o 'languages-extra\.json -> [0-9]* grammars' "$OUT/logcat-full.txt" | tail -1)
COUNTN=$(printf '%s' "$COUNT" | grep -o '[0-9]*' | head -1)
if [ "${GRAMMARS_BROKEN:-0}" = 1 ]; then
  # the app came up with a file it could not parse: it must say which file, and must still work otherwise
  ALIVE=0; alive && ALIVE=1
  markl; openfile_download f13.py; sleep 2
  PYRES=$(logtail | grep -c 'tm: source.python -> resolved')
  res F13BROKEN "broken languages-extra.json: the app names the file it could not parse instead of losing all $ENTRIES grammars quietly (unreadable lines: $UNREAD, app running: $ALIVE, python still resolved: $PYRES)" \
    "$(f13broken_ok "$UNREAD" "$ALIVE" "$PYRES")" "logcat-full.txt; count line: '${COUNT:-none}'"
else
  # the intact build: no failure line, and the number the app reports is the number the index actually lists, so
  # adding a grammar to languages-extra.json does not red this row
  res F13BROKEN "intact languages-extra.json: no 'unreadable' line, and the app reports the $ENTRIES grammars the index lists" \
    "$(f13intact_ok "$UNREAD" "$COUNTN" "$ENTRIES")" "logcat-full.txt; count line: '${COUNT:-none}', index lists ${ENTRIES:-?} entries, unreadable lines: $UNREAD"
fi

# conditional row: F13ABSENT-MISSING - written only when a grammar mutation is applied (GRAMMARS_ABSENT=1 or GRAMMARS_MISSING=1), where control_assert.py requires it against grammars-absent.patch and grammars-missing-grammar.patch; never due on a normal run, and a solo dispatch cannot produce it.
# conditional row: F13CTL - written only on the control build (GRAMMAR_OFF=1), where control_assert.py requires it
# against grammars-off.patch; never due on a normal run.

# ===== a file that is not there at all: same user-visible state, a different failure =====
# tools/qa/mutations/grammars-absent.patch deletes the index; grammars-missing-grammar.patch deletes one grammar file
# the intact index points at. Both must end in the app naming what it could not read, still running, still colouring
# python from the built-in index - and NOT reporting a count, because it registered nothing.
ALIVE2=0; alive && ALIVE2=1
PYRES2=$(grep -c 'tm: source.python -> resolved' "$OUT/logcat-full.txt")
if [ "${GRAMMARS_ABSENT:-0}" = 1 ] || [ "${GRAMMARS_MISSING:-0}" = 1 ]; then
  res F13ABSENT-MISSING "languages-extra.json or a grammar it points at is missing: the app names the failure, stays up and reports no count (unreadable lines: $UNREAD, count line: '${COUNT:-none}', app running: $ALIVE2, python resolved: $PYRES2)" \
    "$(f13gone_ok "$UNREAD" "$([ -n "$COUNT" ] && echo 1 || echo 0)" "$ALIVE2" "$PYRES2")" \
    "logcat-full.txt; the absent file case: ${GRAMMARS_ABSENT:+index deleted}${GRAMMARS_MISSING:+one grammar file deleted}"
else
  res F13ABSENT-CONTROL "intact tree (control for the missing-file case): no 'unreadable' line and a count line is reported" \
    "$(f13intact_ok "$UNREAD" "$COUNTN" "$ENTRIES")" "logcat-full.txt; count line: '${COUNT:-none}'"
fi

if [ "${GRAMMAR_OFF:-0}" = 1 ]; then
  CTRL_OK=1; [ "$ROWPASS" = 0 ] || CTRL_OK=0
  res F13CTL "control build (extra grammars removed): all $ROWN F13 rows must go red (they passed: $ROWPASS)" $CTRL_OK \
    "each row above is inverted; a grammar that silently falls back to plain text would pass and fail this control"
fi
# THE FILLERS GO WHEN THE ROWS ARE DONE, so a later script in the same job sees the folder it expects.
# ===== the grammar that arrives after the document was already bound =====
# The indexes load off the startup thread, so a RESTORED document binds to a pane before the grammars are in. Syntax's
# onReady re-applies the language then, and the re-apply says which way it went: "syntax: grammars ready, language
# re-applied to N editor(s), M skipped with the reason logged above". Without the re-apply the restored document stays
# plain text for the life of the session; without the line nothing says whether it was re-applied or skipped, which is
# why a mutation that removed the line survived. The precondition is the restore itself: if the tab does not come back
# there was nothing to re-apply, and the row says NO-SIGNAL instead of reding the app for a session that never restored.
# Runs last: it restarts the app, and the rows above read logcat windows from a run that had one cold start.
printf 'def main():\n    print("hi")\n' > /tmp/f13in/f13.py
markl
if openfile_download f13.py; then
  sleep 2
  markl
  $ADB shell am force-stop $PKG >/dev/null 2>&1; sleep 2
  fresh || true
  RESTORED=0
  for i in 1 2 3 4 5 6 7 8; do
    TAB=$(texts reappeared 2>/dev/null | grep -m1 'f13\.py' || true)
    [ -n "$TAB" ] && { RESTORED=1; break; }
    sleep 2
  done
  # THE LINE THE APP ACTUALLY LOGS, read off the tree rather than from the patch that was supposed to add it: the
  # re-apply landed with the count of editors it took and no skipped count, so a grep expecting ", N skipped" would find
  # nothing on a build where the re-apply works and the row would red on a working build.
  REAPP=$(logtail | grep -o 'syntax: grammars ready, language re-applied to [0-9]* editor(s)' | tail -1)
  RE_N=$(printf '%s' "$REAPP" | sed -n 's/.*re-applied to \([0-9]*\) editor.*/\1/p')
  RE_S=$(printf '%s' "$REAPP" | sed -n 's/.*, \([0-9]*\) skipped/\1/p')
  PY_AFTER=$(logtail | grep -c 'tm: source.python -> resolved')
  if [ "$RESTORED" != 1 ]; then
    echo "| F13-REAPPLY | a document restored before the grammars were ready is re-languaged, and the re-apply says how many editors it took | NO-SIGNAL: the tab did not come back after the restart (no 'f13.py' in the tab strip across eight dumps), so there was no document bound before the grammars were ready and nothing to re-apply | reappeared.xml; logcat-full.txt |" >> "$OUT/results.md" ; row_window_close
  elif [ -z "$REAPP" ]; then
    res F13-REAPPLY "a document restored before the grammars were ready is re-languaged, and the re-apply says how many editors it took" 0 \
      "the tab came back but logcat carries no 'language re-applied to N editor(s)' line, so the re-apply either did not run or did not say what it did; python resolved after the restart: $PY_AFTER"
  else
    res F13-REAPPLY "a document restored before the grammars were ready is re-languaged, and the re-apply says how many editors it took: '${REAPP}'" \
      "$([ "${RE_N:-0}" -ge 1 ] && [ "$PY_AFTER" -ge 1 ] && echo 1 || echo 0)" \
      "line: '${REAPP}' (re-applied ${RE_N:-none}, skipped ${RE_S:-none}); 'tm: source.python -> resolved' after the restart: $PY_AFTER; reappeared.xml"
  fi
else
  echo "| F13-REAPPLY | a document restored before the grammars were ready is re-languaged, and the re-apply says how many editors it took and how many it skipped | NO-SIGNAL: the python file never opened, so there was no document to restore | results.md; PICKER_WHY |" >> "$OUT/results.md" ; row_window_close
fi


$ADB shell 'rm -f /sdcard/Download/0-filler-*.txt' >/dev/null 2>&1
kill $LCPID 2>/dev/null
echo; echo "results: $OUT/results.md"

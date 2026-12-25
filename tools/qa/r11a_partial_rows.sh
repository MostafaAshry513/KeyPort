#!/usr/bin/env bash
# KeyPort R11a partial rows: a person can stage SOME of a change block's lines, not only the whole block.
# Usage: r11a_partial_rows.sh app-debug.apk outdir
# Needs the throwaway sshd on the runner (qa@10.0.2.2, never the user's VPS) and owns its fixture at /home/qa/r11a-part.
#
# WHY THESE ROWS EXIST. A block is one contiguous change run, and until now the pane could stage a block and nothing
# finer: a debug print written inside the same run as a real fix forced the reader to stage both or edit the file by
# hand. `m` marks the changed line under the view and Enter stages the marked lines only; the index content is built
# from the pane's two sides and written with `git hash-object` + `git update-index`, so no patch geometry is involved.
#
# THE ROUTE IS THE PANEL'S. `Git: Diff View (working tree vs HEAD)` opens a pane with no staging at all, so a row that
# pressed it would measure the wrong pane on any build. These rows open the git panel, step to the one changed file's
# row and press Ctrl+Enter (MainActivity.kt:2035), and every row counts the pane's own title in its dump.
#
# THE VERDICT IS THE INDEX, BYTE FOR BYTE. `git cat-file -p :path` is compared with cmp against the exact file the row
# expects, because "something was staged" is satisfied by staging the wrong lines. Each row also asserts the two
# statuses together: the file must read as staged AND unstaged, which is the fact that separates a partial stage from a
# whole-file stage.
#
# THE RED EACH ROW NAMES.
#   R11A-PART-STAGE red when Enter stages the block: the index would hold all three added lines, not the one marked.
#   R11A-PART-MODE  red when the entry's mode is not carried: a staged blob with the wrong mode is a file git reports as
#                   modified when not one byte changed.
#   R11A-PART-NEW   red when a path git has never seen cannot be staged line by line: the index would have no entry.
#   R11A-PART-CTL   the control: with NOTHING marked, Enter must still stage the whole block. An implementation that
#                   makes Enter "stage the marked lines" and so stages nothing passes every row above and fails here.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP; MANUAL carries 'NO-SIGNAL:' at the front of its evidence, INVALID means the dump
# was never certified, and either makes the run exit 2 rather than green. Exit 1 is a product red only.

ROWS="R11A-PART-START R11A-PART-STAGE R11A-PART-MODE R11A-PART-NEW R11A-PART-CTL"
PROBE_ROWS="ENV-KVM ENV-ADB ENV-SSHD"   # this script needs the runner's sshd, so it invokes three probes
ALL_ROWS="$PROBE_ROWS $ROWS"

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-r11a-partial-out}; PKG=app.keyport.ide
REPO=/home/qa/r11a-part

. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"       # _anr_tap_text, which tapt() taps through
. "$(dirname "$0")/lib/screen.inc.sh"    # screen/texts/status/tapt/cnt - the three lib/ready.inc.sh
                                         # names as its caller's contract, in one place rather than two copies
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"      # resn: the one shared NO-SIGNAL emitter, not a local copy
. "$(dirname "$0")/lib/sshkey.inc.sh"    # the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"     # ensure_panel/ensure_hidden: the terminal panel is a toggle, so read it
. "$(dirname "$0")/lib/env_precondition.inc.sh"
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> ALLOW -> the file in the app sidebar
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

# THE LEDGER CANNOT BE EMPTY, WHATEVER WAY THIS SCRIPT ENDS. Run 50773545175's partial job (156682114947) produced no
# row at all - not a FAIL, not a NO-SIGNAL, nothing - and the sweep that writes "declared, never written" sat at the end
# of the body, so any early exit (env_precondition, a key() with no map entry, a helper that exits) skipped it. A job
# that reports nothing looks like a job that passed, which is worse than a red. The sweep and the summary are an EXIT
# trap now, so every path out writes the rows it owes and names the status it ended with.
finish() {
  local rc=$? rc_final=$?
  trap - EXIT
  kill "${LCPID:-}" 2>/dev/null || true
  [ -n "${OUT:-}" ] || exit "$rc"
  MISSING=0
  for r in $ALL_ROWS; do
    grep -q "| $r |" "$OUT/results.md" || { echo "| $r | declared, never written | SKIP | the run ended before this row (script exit rc=$rc); see the rows above it |" >> "$OUT/results.md"; MISSING=$((MISSING+1)); declare -F row_window_close >/dev/null && row_window_close; }
  done
  written=$(grep -cE '^\| [^|]+ \| [^|]* \| (PASS|FAIL|MANUAL|SKIP) \|' "$OUT/results.md" || true)
  { echo; echo "Declared rows: $(echo $ALL_ROWS | wc -w) ($(echo $ROWS | wc -w) feature, $(echo $PROBE_ROWS | wc -w) harness); written: $written; skipped: $MISSING; invalid: $(grep -c '| INVALID |' "$OUT/results.md" || true); script exit rc=$rc"; } >> "$OUT/results.md"
  if grep -q '| INVALID |' "$OUT/results.md"; then
    { echo; echo "INVALID rows - the screen was never obtained, so these rows measured nothing (not a product failure):"
      grep '| INVALID |' "$OUT/results.md" | sed -E 's/^\| ([^ ]+) \|.*\| INVALID \| (.*) \|$/  \1 - \2/'; } >> "$OUT/results.md"
  fi
  cat "$OUT/results.md"
  local DUMPLOG=${DUMP_STATS:-$OUT/dump-stats.txt} LAUNDER=0
  if [ -s "$DUMPLOG" ]; then
    for r in $(grep 'outcome=FAIL' "$DUMPLOG" 2>/dev/null | sed 's/^row=\([^ ]*\).*/\1/' | sort -u); do
      if grep -qE "^\| $r \| .* \| (PASS|FAIL) \|" "$OUT/results.md"; then
        LAUNDER=$((LAUNDER+1))
        sed -i -E "s/^\| $r \| (.*) \| (PASS|FAIL) \| (.*) \|$/| $r | \1 | INVALID | a verdict was computed from a dump the helper could not certify; see dump-stats.txt |/" "$OUT/results.md"
      fi
    done
  fi
  if [ "$LAUNDER" -gt 0 ]; then
    { echo; echo "INVALID RUN: $LAUNDER row(s) carried a verdict computed from a dump the helper could not certify; they are rewritten INVALID above. $(dump_stats)"; } | tee -a "$OUT/results.md"
    exit 2
  fi
  BAD=$(grep -c '| FAIL |' "$OUT/results.md" || true)
  EMPTY=$(grep -cE '\| SKIP \||\| MANUAL \| NO-SIGNAL:|\| INVALID \|' "$OUT/results.md" || true)
  echo "rows that must not have failed: $BAD; rows that measured nothing: $EMPTY; script exit rc=$rc"
  [ "$BAD" = 0 ] || rc_final=1
  [ "$EMPTY" = 0 ] || rc_final=2
  [ "$rc" = 0 ] || [ "$rc_final" != 0 ] || rc_final=$rc
  exit "$rc_final"
}
trap finish 0   # 0 is EXIT: the ledger is written on every path out, and the word EXIT in command position read as a row id to matrix_counts
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
env_precondition kvm adb sshd || { kill $LCPID 2>/dev/null; exit 2; }

CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
kc()    { adb shell input keycombination "$@"; sleep 1; }
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; kc $CTRL "$k"; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; kc $CTRL $SHIFT "$k"; }
centry(){ local k; k=$(keycode_checked enter) || exit 2; kc $CTRL "$k"; }
alt()   { local k; k=$(keycode_checked "$1") || exit 2; kc $ALT "$k"; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; sleep 1; }
alive() { adb shell pidof $PKG >/dev/null; }
palcmd(){ cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { local i; for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }

# THIS SCRIPT'S OWN DUMP READER, DEFINED HERE AND NOT BORROWED. r11a_hunk_rows.sh, r11a_newfile_rows.sh and
# diff_frames.sh each define `has`, which is why it read as available; a script that does not define it gets
# "has: command not found" inside wait_panel_row's predicate, and that exit is not 0, so the predicate can never pass:
# the wait burns its whole 20s and the row then reads a screen with no pane on it. Sourcing another row script to get
# the one line would drag in its rows and its fixture, so the line is here, the same one its sibling defines.
has() { grep -q "$1" "$OUT/$2.xml"; }
rowdump() { # id dumpname what
  local id=$1 name=$2 what=$3 t
  dump_row "$id"
  if t=$(screen "$name"); then printf '%s\n' "$t"; return 0; fi
  resx "$id" "$what" "$name" "$(dump_reason)"
  return 1; }
resx() { # id what dumpname reason -> the screen was never obtained
  local r=INVALID
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | INVALID: the dump $3 could not be certified - $4 |" >> "$OUT/results.md"; echo "$1 $r $3 $4"; row_window_close; }

# SERVER-SIDE READERS. Counts are `grep -o ... | wc -l` on the matched text, never `grep -c` on a stream that is one line.
srv() { sudo -u qa git -C "$REPO" "$@" 2>/dev/null; }
exists() { sudo -u qa test -f "$REPO/$1" && echo 1 || echo 0; }
mode_of() { srv ls-files -s -- "$1" | tr -d '\r' | cut -c1-6; }
status_of() { srv status --porcelain -- "$1" | tr -d '\r' | sed -n '1p'; }
index_is() { # path, expect-file-name: the index blob compared BYTE FOR BYTE against a file this row wrote
  srv cat-file -p ":$1" > "$OUT/actual-$1" 2>/dev/null
  cmp -s "$OUT/expect-$2" "$OUT/actual-$1" && echo 1 || echo 0
}
expect() { local f=$1; shift; printf '%s\n' "$@" > "$OUT/expect-$f"; }
mkfile() { local f=$1; shift; printf '%s\n' "$@" | sudo -u qa tee "$REPO/$f" >/dev/null; }
rmfile() { sudo -u qa rm -f "$REPO/$1"; }
clean_repo() { srv reset -q --hard HEAD; sudo -u qa git -C "$REPO" clean -qfd; }

# THE FIXTURE. A fresh repo with one committed file; each row builds the file it needs and cleans the repo first, so a
# leftover index from an earlier row cannot satisfy it.
sudo -u qa bash -c "rm -rf $REPO && mkdir -p $REPO && cd $REPO && git init -q . && git config user.email qa@example.com && git config user.name qa && printf 'base\n' > base.txt && git add base.txt && git commit -qm init" || true
# THE FIXTURE IS A SERVER ROW, AND IT IS WRITTEN LIKE ONE, for the reason r11a_newfile_rows.sh's copy of this row states:
# res() gates on pidof and this row runs before the app is installed, and its cell named a file inside the server repo,
# which the writer refuses as evidence. res_srv writes it, and the readings go to fixture.txt in the artifact.
FIX=$(srv ls-files | grep -o 'base.txt' | wc -l)
CACHED=$(srv diff --cached --name-only | wc -l)
printf 'repo %s: base.txt tracked -> %s; paths in the index -> %s\n' "$REPO" "$FIX" "$CACHED" > "$OUT/fixture.txt"
res_srv FIXTURE "the fixture is a fresh repo with one committed file and a clean index" \
  $([ "$FIX" = 1 ] && [ "$CACHED" = 0 ] && echo 1 || echo 0) \
  "repo $REPO: the one tracked file -> $FIX; paths in the index -> $CACHED (fixture.txt)"

# THE APK IS INSTALLED HERE BECAUSE NOTHING ELSE DOES IT. qa-multi.yml runs each job as
# `bash tools/qa/<script> apk/app-debug.apk`, so the install is the script's own step: r11a_hunk_rows.sh has done it since it
# was written and these two never did. On run 50753154332 the emulator therefore had no app, am start failed silently inside
# fresh(), and the cold start spent 90s over 25 dumps reporting "the app never reached the editor" - the fixture's absence,
# written in the language of a product failure, on both jobs while the hunk job in the same dispatch ran fine.
adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }

# Landscape, the same phone the screenshot tests use, no soft keyboard over the frames.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2

# The app's key, authorized on the throwaway sshd, and the shell the remote git commands ride on.
# ---- THE COLD START PROVES IT RAN, BEFORE ANY ROW READS A SCREEN. fresh() calls texts() and tapt() on its own paths
# ---- (dismiss_welcome, the ANR retry) and its col() reads status(); a driver missing any of them gets "command not
# ---- found" and carries on. So the three are required to exist, then exercised here: texts and status on the boot
# ---- dump, dismiss_welcome through the lib's own path, and tapt on a node that is on screen.
FRESHRC=0; fresh clear || FRESHRC=1
MISSING_FN=""
for fn in texts tapt status txt ctrl; do declare -F "$fn" >/dev/null || MISSING_FN="$MISSING_FN $fn"; done
dismiss_welcome boot || true
texts boot >/dev/null 2>&1; ST=$(status boot)
BOOTTAP=0; tapt boottap 'Ln [0-9]+, Col' >/dev/null 2>&1 || BOOTTAP=1
ST2=$(status boottap)
res R11A-PART-START "the cold start reached the editor, and the helpers its paths call all ran" \
  $([ "$FRESHRC" = 0 ] && [ -z "$MISSING_FN" ] && [ -n "$ST" ] && [ "$BOOTTAP" = 0 ] && echo 1 || echo 0) \
  "fresh clear rc=$FRESHRC (iterations $FRESH_ITERATIONS, ${FRESH_SECONDS}s); helpers undefined:[$MISSING_FN] (empty is what this row needs); status on the boot dump: '$ST'; tapt found and tapped a node=$([ "$BOOTTAP" = 0 ] && echo yes || echo no), status after the tap: '$ST2'; boot.xml boottap.xml"

sshkey_authorize; PUB="$SSHKEY_PUB"   # the app is already up from the cold start above; one clear is enough
res R11A-PART-KEY "the app generated an ssh key for the test server" $([ -n "$PUB" ] && echo 1 || echo 0) "pub key present: $([ -n "$PUB" ] && echo yes || echo no)"
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
SSHOK=0; logwait_new "KeyPort : ssh: shell open" 30 || SSHOK=1
res R11A-PART-SSH "ssh to the test server opens a shell (prerequisite: every git command here runs over it)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no)"
line exit; sleep 2
palcmd "Terminal: Close Terminal"; sleep 2

# Open a file from the server through the app's own browser, so the remote working folder is the fixture repo.
CDONE=0
# The panel route: open the git panel, step past "Refresh" and "Commit staged..." onto the one change, Ctrl+Enter.
# THE PANEL'S OWN ROW BEFORE THE CHORD, for the reason lib/panel.inc.sh states at wait_panel_row: the first open of a
# run composes "Refresh" and nothing else until its status read returns, and a chord sent then invokes a null action, so
# the pane never opens and every row downstream of it reads a screen it never had. The predicate is this script's own:
# a file row is on screen when its hint line is.
pane_row_ready() { has 'Enter stages the file' "$1" || has 'Enter unstages the file' "$1"; }
# THE ROW IS FOUND BY THE LABEL THE APP NAMES, NOT BY TWO j PRESSES. "key j; key j" assumed the list was
# [Refresh, Commit staged..., file...]; on this build it is not, and the chord then went to whatever row the presses
# landed on, so the pane never opened and the row red the product for a key that never reached a pane (run 50792902840:
# R11A-NEW-REOPEN, R11A-NEW-DISCARD and R11A-PART-MODE all read "staging pane x0"). panel_goto lives in
# lib/panel.inc.sh with the other panel readers, and the file's own name is what it looks for.
panel_pane() { # name : open the git panel and put the selection on the row for that file
  palcmd "View: Git Panel"; sleep 1
  wait_panel_row pp-row pane_row_ready || return 1
  panel_goto "$1" || return 1
  centry; sleep 4; }

# ---- R11A-PART-STAGE: three added lines in one block, mark the middle one, Enter stages only it.
clean_repo
mkfile notes.txt "one" "two" "three"
sudo -u qa bash -c "cd $REPO && git add notes.txt && git commit -qm notes && printf 'one\ntwo\nthree\nfour\nfive\nsix\n' > notes.txt" || true
openfile notes.txt
PANE=0; panel_pane notes.txt && PANE=1
if [ "$PANE" = 1 ] && P=$(rowdump R11A-PART-STAGE st-pane "the hunk pane for the three added lines"); then
  TITLE=$(cnt "$P" 'stage a hunk')
  key n; sleep 1; key j; sleep 1; key m; sleep 1; key enter; sleep 5; key esc; sleep 2
  expect notes "one" "two" "three" "five"
  IDX=$(index_is notes.txt notes); ST=$(status_of notes.txt)
  res R11A-PART-STAGE "Enter stages the marked line and leaves the rest of the block unstaged" \
    $([ "$IDX" = 1 ] && [ "$ST" = "MM notes.txt" ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
    "the index blob equals the expected four lines byte for byte=$IDX (a whole-block stage would hold six lines); git status reads '$ST' (both sides is the fact a whole-file stage cannot produce); staging pane x$TITLE; st-pane.xml"
else
  [ "$PANE" = 0 ] && resn R11A-PART-STAGE "the hunk pane for the three added lines" 0 "not reached: the panel route did not reach the file's row, so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi

# ---- R11A-PART-MODE: an executable file whose third line changed, both changed rows marked, and the mode must survive.
clean_repo
sudo -u qa bash -c "printf '#!/bin/sh\necho one\necho two\n' > $REPO/run.sh && chmod 755 $REPO/run.sh && cd $REPO && git add run.sh && git commit -qm run && printf '#!/bin/sh\necho one\necho TWO\n' > run.sh && chmod 755 run.sh" || true
openfile run.sh
PANE=0; panel_pane run.sh && PANE=1
if [ "$PANE" = 1 ] && P=$(rowdump R11A-PART-MODE md-pane "the hunk pane for the changed line in an executable file"); then
  TITLE=$(cnt "$P" 'stage a hunk')
  key n; sleep 1; key m; sleep 1; key m; sleep 1; key enter; sleep 5; key esc; sleep 2
  expect run "#!/bin/sh" "echo one" "echo TWO"
  IDX=$(index_is run.sh run); MODE=$(mode_of run.sh); ST=$(status_of run.sh)
  # EVERY TERM IS NAMED WITH ITS OWN VERDICT. The cell used to read "the index blob equals the expected three lines=0;
  # the index entry's mode is 100755 (must be 100755: 100644 is the red...)", which reports the mode matching its
  # expectation in the same breath as the red - run 50760920912 was read as a mode failure by two readers who could not
  # tell which term had failed. The mode is a term like the others and now says so.
  res R11A-PART-MODE "a staged line keeps the file's mode: the entry is still 100755" \
    $([ "$IDX" = 1 ] && [ "$MODE" = 100755 ] && [ "$ST" = "M  run.sh" ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
    "term by term: index blob is the expected three lines: $([ "$IDX" = 1 ] && echo yes || echo NO); index entry mode is 100755: $([ "$MODE" = 100755 ] && echo yes || echo "NO (read $MODE)"); git status reads 'M  run.sh' (staged only): $([ "$ST" = "M  run.sh" ] && echo yes || echo "NO (read '$ST')"); staging pane on screen: $([ "$TITLE" -ge 1 ] && echo yes || echo NO); md-pane.xml"
else
  [ "$PANE" = 0 ] && resn R11A-PART-MODE "the hunk pane for the changed line in an executable file" 0 "not reached: the panel route did not reach the file's row, so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi

# ---- R11A-PART-NEW: a path git has never seen, one of its three lines marked, and the index must hold that line alone.
clean_repo
mkfile fresh.txt "alpha" "beta" "gamma"
openfile fresh.txt
PANE=0; panel_pane fresh.txt && PANE=1
if [ "$PANE" = 1 ] && P=$(rowdump R11A-PART-NEW nw-pane "the hunk pane for the untracked file"); then
  TITLE=$(cnt "$P" 'stage a hunk')
  key n; sleep 1; key j; sleep 1; key m; sleep 1; key enter; sleep 5; key esc; sleep 2
  expect fresh "beta"
  IDX=$(index_is fresh.txt fresh); ST=$(status_of fresh.txt)
  res R11A-PART-NEW "a path git has never seen stages the marked line alone" \
    $([ "$IDX" = 1 ] && [ "$ST" = "AM fresh.txt" ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
    "the index blob equals 'beta' byte for byte=$IDX (no entry at all is the red); git status reads '$ST'; staging pane x$TITLE; nw-pane.xml"
else
  [ "$PANE" = 0 ] && resn R11A-PART-NEW "the hunk pane for the untracked file" 0 "not reached: the panel route did not reach the file's row, so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi

# ---- R11A-PART-CTL: the control. Nothing marked, Enter stages the whole block - so an implementation that made Enter
# ---- mean "stage the marked lines" and therefore staged nothing cannot pass every row above and this one too.
clean_repo
mkfile whole.txt "w1" "w2" "w3"
sudo -u qa bash -c "cd $REPO && git add whole.txt && git commit -qm whole && printf 'w1\nw2\nw3\nw4\nw5\n' > whole.txt" || true
openfile whole.txt
PANE=0; panel_pane whole.txt && PANE=1
if [ "$PANE" = 1 ] && P=$(rowdump R11A-PART-CTL ct-pane "the hunk pane for the unmarked block"); then
  TITLE=$(cnt "$P" 'stage a hunk')
  key n; sleep 1; key enter; sleep 5; key esc; sleep 2
  expect whole "w1" "w2" "w3" "w4" "w5"
  IDX=$(index_is whole.txt whole); ST=$(status_of whole.txt)
  res R11A-PART-CTL "with nothing marked, Enter still stages the whole block" \
    $([ "$IDX" = 1 ] && [ "$ST" = "M  whole.txt" ] && [ "$TITLE" -ge 1 ] && echo 1 || echo 0) \
    "the index blob equals all five lines=$IDX; git status reads '$ST' (staged only: nothing left in the working tree); staging pane x$TITLE; ct-pane.xml"
else
  [ "$PANE" = 0 ] && resn R11A-PART-CTL "the hunk pane for the unmarked block" 0 "not reached: the panel route did not reach the file's row, so no chord was sent and nothing was staged: $PANEL_GOTO_WHY"
fi


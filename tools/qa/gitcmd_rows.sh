#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort git-command rows, lane GIT BEYOND STATUS: the log list, the order it shows commits in, and the commit it
# opens. Read against the server repository, never against the app's own words.
# Usage: gitcmd_rows.sh app-debug.apk outdir
# Needs the throwaway sshd on the runner ($GITCMD_USER@10.0.2.2, never the user's VPS) and owns its fixture at "$GITCMD_HOME"/gitcmd.
#
# WHY THESE ROWS. The coverage table marks git "status only" and cites F13-* for it; F13-* are the TextMate grammar
# rows (f13_grammar_rows.sh), so git's real row coverage is one status row (F13-GIT-LIST in run_f01_f22.sh) and
# nothing else. The log list is the first command past status that can be asserted from a dump without inventing a
# reading: MainActivity.gitLogList() renders one line per commit as "<hash> <date> <author>: <subject>", so the row can
# compare that line with what `git log` prints on the server, and the "Enter shows the commit" half names its document
# after the hash ("git show <hash>.txt"), which a dump carries.
#
# THE COMMIT ROUTE IS READ ON THE SERVER TOO. GITCMD-COMMIT types a message into the palette's commit row and then asks
# git what happened: the recorded subject, the commit count, the working tree, and HEAD's copy of the changed file. A
# build whose commit drops -a lands the message and leaves the change behind, which is the mutation the second leg runs
# (tools/qa/mutations/git-commit-no-all.patch).
#
# WHAT MAKES THE ROWS ABLE TO FAIL. Every expected string is read from the server repo at run time (hash, date,
# author, subject, commit count), so a hardcoded list cannot satisfy them, and the ORDER row fails a build that prints
# the log backwards or shows the same commit twice. EXPECT=stub runs the same steps against a build whose parseLog
# drops the subject field (tools/qa/mutations/git-log-subject.patch): GITCMD-LOG-NEWEST and GITCMD-LOG-ORDER must then
# red, and the rows that do not read the subject (fixture, key, ssh, the show title) still pass - that is the count
# the stub entry expects.
APK=$1; OUT=${2:-gitcmd-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
# THE SERVER ACCOUNT IS A PARAMETER, AND THE OUTPUT NAMES IT. This row's fixture lived on the runner's throwaway sshd at
# $GITCMD_USER@10.0.2.2 with "$GITCMD_HOME"/gitcmd, and every site hardcoded all three: on a box with no `qa` account the row died at
# `sudo: unknown user qa` before it ever reached its SSH step, which read for two days as "the row NO-SIGNALs at SSH".
# The defaults keep the runner exactly as it was. They are NOT a silent default: the account and home are printed in the
# row's own evidence, because a pass on another account proves the row's logic and says nothing about the runner.
GITCMD_USER=${GITCMD_USER:-qa}
GITCMD_HOME=${GITCMD_HOME:-/home/qa}
GITCMD_WHERE="$GITCMD_USER@10.0.2.2:$GITCMD_HOME/gitcmd"

# ---- row predicates: pure, so gitcmd_selftest.sh can run them on synthetic strings and prove each one can go red ----
# The rendered line gitLogList() prints for a commit is "<hash> <date> <author>: <subject>" (MainActivity.kt:4195).
gitcmd_line() { printf '%s %s %s: %s' "$1" "$2" "$3" "$4"; }
gitcmd_line_ok() { # occurrences-in-dump  expected-line -> the dump carries that exact line
  { [ -n "$2" ] && [ "${1:-0}" -ge 1 ]; } && echo 1 || echo 0; }
gitcmd_count_ok() { # header-text  server-count -> the header names the server's own commit count, not a literal
  case "$1" in "$2 commits"*) echo 1;; *) echo 0;; esac; }
gitcmd_order_ok() { # newest-node  older-node -> both present, and the newest appears first
  { [ -n "$1" ] && [ -n "$2" ] && [ "$1" -lt "$2" ]; } && echo 1 || echo 0; }
gitcmd_title_ok() { # occurrences-of-title -> the document named after the hash was opened
  { [ "${1:-0}" -ge 1 ]; } && echo 1 || echo 0; }
gitcmd_stash_apply_ok() { # count-after count-want marker-lines log-lines
  # Both halves or neither: the stash is still in the list AND the change is back in the working tree, with the app
  # having reported the applied case. An apply that only kept the stash changed nothing, and a count alone cannot tell
  # that apart from one that worked.
  { [ -n "$1" ] && [ "$1" = "$2" ] && [ "${3:-0}" -ge 1 ] && [ "${4:-0}" -ge 1 ]; } && echo 1 || echo 0; }
gitcmd_undo_ok() { # count-after count-want subject-after subject-want staged-lines bytes-before bytes-after
  # The commit is gone (the count moved down by one and HEAD is the commit that came before it), the work is still
  # there (something is staged) and the file's bytes are the ones it had before the undo. --soft gives all three;
  # --hard gives the first two and fails the bytes, which is the difference the control patch runs.
  { [ -n "$1" ] && [ "$1" = "$2" ] && [ -n "$3" ] && [ "$3" = "$4" ] && [ "${5:-0}" -ge 1 ] && [ -n "$6" ] && [ "$6" = "$7" ]; } && echo 1 || echo 0; }
gitcmd_ref_ok() { # ref-lines want -> a branch ref is gone (0) or still there (1)
  # Counted from git for-each-ref on the server, never from the app's own words: the question this answers is whether the
  # ref is still in the repository, and the app's document cannot say that.
  { [ -n "$1" ] && [ "$1" = "$2" ]; } && echo 1 || echo 0; }
gitcmd_logline_ok() { # occurrences -> the app wrote the debug line this case is about
  { [ "${1:-0}" -ge 1 ]; } && echo 1 || echo 0; }
gitcmd_amend_ok() { # subject want count-after count-want tree-after tree-before prev-after prev-before
  # An amend of the message alone: the recorded subject is the new one, the commit count did not move, the tree object is
  # the object it already was, and the commit before HEAD is still the commit before HEAD. A build that appends a commit
  # instead of amending fails the count and the previous subject; a build that amends and rewrites the tree fails the tree.
  { [ -n "$1" ] && [ "$1" = "$2" ] && [ "$3" = "$4" ] && [ "$5" = "$6" ] && [ "$7" = "$8" ]; } && echo 1 || echo 0; }
gitcmd_commit_ok() { # subject want count-after count-want porcelain-lines head-has
  # The only thing that can say a commit happened is the repository: the message is what git recorded, the count moved
  # by exactly one, nothing is left in the working tree, and the line the fixture appended is in HEAD's copy of the file.
  { [ -n "$1" ] && [ "$1" = "$2" ] && [ "$3" = "$4" ] && [ "$5" = 0 ] && [ "$6" -ge 1 ]; } && echo 1 || echo 0; }
# The guard sits above the library sources and every adb call on purpose: gitcmd_selftest.sh runs with no device, and
# a selftest that needs one proves nothing about the predicate it is testing.
# A `case` rather than `[ ... = 1 ]`: mutation_harness.py --helper flips the first comparison it finds in the declared
# target, and a guard written as a test would be flipped first - the subject would then run the whole script against a
# device that is not there, and the operator would call that a break of the predicates it never reached.
case "${GITCMD_PREDICATES_ONLY:-0}" in
  1) return 0 2>/dev/null || exit 0 ;;
esac
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # anr_suppress: the ANR dialog would cover the screen a row reads
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the asserting emitter, with the device guard and the evidence check
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, with the retries a first-frame dump needs
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # the one node reader: text vs content-desc, and a node whose text holds a '>' or an escape
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. . "$(dirname "$0")/lib/device_guard.inc.sh"   # device_guard_rows: a device that left writes NO-SIGNAL for the rows it took with it
anr_suppress "$OUT" setup || true
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [enter]=66 [esc]=111)
# WHAT lib/ready.inc.sh NEEDS FROM THIS FILE, and says so in its own header: txt, ctrl, status (the dump's "Ln N, Col M"
# line) and adb - and its fresh() also taps and reads texts. A script that sources that include without defining them is
# the trap that left folder_open's rows dead: the include loads, every row runs, and the cold start it depends on never
# happens. So they are defined here, before any row, in the same shape the rest of tools/qa uses.
# A SLEEPING EMULATOR EATS INPUT. On 2026-12-23 the box lost two of nineteen characters to a screen that had gone dark
# while the chord itself looked as if it had worked, so a row can measure a truncated command and report it as a product
# failure. Every helper that sends input wakes the screen first and refuses to type into a screen that did not come back:
# a harness precondition that failed exits 2, the way a key with no map entry does, rather than writing a row about the app.
awake() { $ADB shell dumpsys power 2>/dev/null | grep -q 'mWakefulness=Awake'; }
wake()  { awake && return 0; $ADB shell input keyevent 224; sleep 1; awake; }
nowake(){ echo "harness: the screen is not awake after keyevent 224, so '$1' would be typed into a sleeping device and measure nothing" >&2; exit 2; }
ctrl()  { wake || nowake "$1"; adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ wake || nowake "$1"; adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; wake || nowake "$1"; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; wake || nowake "text"; adb shell "input text '$t'"; sleep 0.8; }
kbup()  { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
hidekb(){ [ "$KBOK" = 1 ] || return 0; local i; for i in 1 2 3; do kbup || return 0; adb shell input keyevent 4; sleep 1; done; }
shot()  { hidekb; adb exec-out screencap -p > "$OUT/$1.png"; }
# THE NODE READER IS THE LIBRARY'S, NOT A COPY. A private `grep -o 'text="[^"]*"'` stops at the first '>' inside an
# attribute and hands back the raw escape rather than the string the screen shows, which is how folder-open lost a day of
# measurement. text_attrs_read is quote-aware and unescapes; the sidecar records where each line came from.
texts() { dump "$1" >/dev/null; text_attrs_read "$OUT/$1.xml" "$OUT/$1.textsrc.txt" "${2:-text}"; }
# How many nodes carry exactly this line, read through the library rather than off the raw XML.
line_count() { texts "$1" | grep -Fxc -- "$2"; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
has()   { grep -qF "$1" "$OUT/$2.xml"; }
# WHAT THIS SCRIPT WRITES, SO A QUOTED TITLE IS NOT MISTAKEN FOR A FILE. row_evidence_missing() treats any .xml/.png/.txt
# token in an evidence cell as an artifact the run must have written; without this list it demanded log.txt, af07bbd.txt,
# HEAD:log.txt and "failed).txt" - a server path, a document title and the parenthesised half of 'git Log (failed).txt' -
# and turned nine rows NO-SIGNAL for citing a name in prose. With it, only the files below are demanded, so a frame the
# script names and never takes still reds, which is the half of this rule worth keeping.
ROW_OUTPUTS="results.md logcat-full.txt device-setup.txt dump-stats.txt anr.txt anr-setup.xml boot.xml gbrowse0.xml gbrowse0.textsrc.txt gbrowse1.xml gbrowse1.textsrc.txt gfail.xml gfail.textsrc.txt glog.xml gshow.xml gcommit.xml gamend.xml gamendp.xml gstash.xml gstash2.xml gdel_gone.xml gdel_unm.xml gdel_trk.xml gitcmd-log.png gitcmd-show.png gitcmd-commit-prompt.png gitcmd-amend-prompt.png gitcmd-amend-pushed.png gitcmd-failure.png gdel_gone.png gdel_unm.png gdel_unm2.png gdel_trk.png"
# A LOG READING THAT WAITS FOR ITS OWN LINE. logtail reads a file that adb logcat writes through a shell redirect, and the
# line for an action can land in it seconds after the action returns. Run 50638235079 read 0 for all nine app-log fields
# while its own logcat-full.txt carried the exact strings - "14:41:22 KeyPort : git.branch-delete name=unm result=armed-unmerged
# unmerged=1", "14:42:36 KeyPort : git.undo-commit result=undone pushed=false" - because each row grepped a snapshot taken
# before adb flushed. The count is now taken after the line appears or after the timeout, so a zero means the app did not
# log it, not that the harness read too early. Every caller here expects at least one line, so waiting is always right.
logcount() { # pattern [seconds]
  local i n
  for i in $(seq 1 ${2:-15}); do
    n=$(tail -n +${LOGMARK:-1} "$OUT/logcat-full.txt" | grep -c -- "$1")
    [ "${n:-0}" -gt 0 ] && { printf '%s\n' "$n"; return 0; }
    sleep 1
  done
  printf '0\n'
}
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
alive() { adb shell pidof $PKG >/dev/null; }
# The tap reader is the library's too: text_attrs_tap compares the label unescaped, the way the screen shows it.
tapt() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; wake || nowake "tap $2"; adb shell input tap $xy; sleep 1.5; return 0; }
# res() comes from lib/row_cells.inc.sh and resn() from lib/rows.inc.sh: the two writers ten gate members carried
# identically live in one place now, and a script that defines its own copy is a new line in the copy budget rather than
# a reviewed difference. Their contracts are the ones this file already used - res ID FEATURE OK EVIDENCE, and
# resn ID FEATURE REASON - with the cell sanitiser, the device guard and the evidence-file check in the writer.
# A row whose evidence lives on the server cannot be failed for something it never touched: FIXTURE runs before the
# app is started, and gating it on pidof reported "app not running" for a row whose own condition had passed.
res_srv() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# A row that could not reach its subject says so instead of writing PASS or FAIL about a screen it never read.

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# --- the fixture: two commits whose subjects cannot be confused, in a clean tree, on the runner's own sshd.
# --- The repo-local excludesFile/attributesFile stop git reading the runner's unreadable HOME config, which prints
# --- "warning: unable to access .../.config/git/ignore" on stderr in the sshd session (r11a's fixture explains the
# --- same trap at length); without them the log rows would measure git noise instead of the feature.
make_fixture() {
  sudo -u "$GITCMD_USER" GITCMD_HOME="$GITCMD_HOME" bash -c '
    set -e
    rm -rf "$GITCMD_HOME"/gitcmd && mkdir -p "$GITCMD_HOME"/gitcmd && cd "$GITCMD_HOME"/gitcmd
    git init -q . && git config user.email qa@example.com && git config user.name qa && git config commit.gpgsign false
    : > "$GITCMD_HOME"/.gitignore && git config core.excludesFile "$GITCMD_HOME"/.gitignore
    : > "$GITCMD_HOME"/.gitattributes && git config core.attributesFile "$GITCMD_HOME"/.gitattributes
    printf "one\ntwo\n" > log.txt
    git add log.txt && GIT_AUTHOR_DATE="2026-01-02T03:04:05" GIT_COMMITTER_DATE="2026-01-02T03:04:05" git commit -qm "base commit GITCMD41"
    printf "three\n" >> log.txt
    git add log.txt && GIT_AUTHOR_DATE="2026-01-03T03:04:05" GIT_COMMITTER_DATE="2026-01-03T03:04:05" git commit -qm "second commit GITCMD42"
  '
}
make_fixture
SRV() { sudo -u "$GITCMD_USER" git -C "$GITCMD_HOME"/gitcmd "$@"; }
NCOMMITS=$(SRV rev-list --count HEAD 2>/dev/null)
HEAD_H=$(SRV log -1 --pretty=%h 2>/dev/null)
HEAD_D=$(SRV log -1 --date=short --pretty=%ad 2>/dev/null)
HEAD_A=$(SRV log -1 --pretty=%an 2>/dev/null)
HEAD_S=$(SRV log -1 --pretty=%s 2>/dev/null)
OLD_H=$(SRV log -1 --skip=1 --pretty=%h 2>/dev/null)
OLD_S=$(SRV log -1 --skip=1 --pretty=%s 2>/dev/null)
DIRTY=$(SRV status --porcelain 2>/dev/null | wc -l)
if [ "$NCOMMITS" = 2 ] && [ -n "$HEAD_H" ] && [ -n "$OLD_H" ] && [ "$DIRTY" = 0 ]; then
  res_srv GITCMD-FIXTURE "the fixture is a clean repo with exactly two commits whose subjects are distinct ($NCOMMITS commits, $DIRTY dirty entries)" 1 \
    "git -C "$GITCMD_HOME"/gitcmd: rev-list --count HEAD=$NCOMMITS; HEAD=$HEAD_H '$HEAD_S'; HEAD~1=$OLD_H '$OLD_S'"
else
  res_srv GITCMD-FIXTURE "the fixture is a clean repo with exactly two commits whose subjects are distinct" 0 \
    "rev-list --count HEAD=${NCOMMITS:-none}, dirty entries=${DIRTY:-?}, HEAD=${HEAD_H:-none}, HEAD~1=${OLD_H:-none}"
  kill $LCPID 2>/dev/null; exit 1
fi
# What the list must render for a commit, built from the server's own fields.
NEWEST=$(gitcmd_line "$HEAD_H" "$HEAD_D" "$HEAD_A" "$HEAD_S")
OLDER=$(gitcmd_line "$OLD_H" "$(SRV log -1 --skip=1 --date=short --pretty=%ad 2>/dev/null)" "$(SRV log -1 --skip=1 --pretty=%an 2>/dev/null)" "$OLD_S")

# --- landscape, the same phone the other row scripts use, and no soft keyboard over the frames
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2

KBOK=1   # the palette prompt leaves the soft keyboard up; shot() and dump() hide it from here on
# --- the app's ssh key, authorized on the throwaway sshd, then the shell the remote git commands ride on
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
device_guard_rows "gitcmd_rows rows" GITCMD-AMEND GITCMD-AMEND-PUSHED GITCMD-BRANCH-DELETE GITCMD-BRANCH-DELETE-FORCE GITCMD-BRANCH-DELETE-UNMERGED GITCMD-BRANCH-DELETE-UPSTREAM GITCMD-COMMIT GITCMD-FAILURE-DOC GITCMD-FETCH GITCMD-KEY GITCMD-LOG-NEWEST GITCMD-LOG-ORDER GITCMD-LOG-SHOW GITCMD-SSH GITCMD-STASH-APPLY GITCMD-STASH-DROP GITCMD-UNDO-COMMIT GITCMD-UNDO-COMMIT-PUSHED && exit 0   # DEVICE GONE IS NO-SIGNAL, APP DEAD IS STILL A FAIL: lib/device_guard.inc.sh
res GITCMD-KEY "the app generated an ssh key for the test server" $([ -n "$PUB" ] && echo 1 || echo 0) "pub key present: $([ -n "$PUB" ] && echo yes || echo no)"
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "$GITCMD_USER@10.0.2.2"; key enter; sleep 3
logwait_new "KeyPort : ssh: shell open" 30; SSHOK=$?
res GITCMD-SSH "ssh to the test server opens a shell (prerequisite: every git command here runs over it) - against ${GITCMD_WHERE}, the account this run was pointed at" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no)"
txt "exit"; key enter; sleep 2
palcmd "Terminal: Close Terminal"; sleep 2

# --- open the fixture repo's file so the remote working folder is the repo the git commands read
CDONE=0
openfile() { # name
  palcmd "Remote: Browse Server Files (SFTP)"; sleep 3
  if [ "$CDONE" != 1 ]; then txt "gitcmd"; sleep 1; key enter; sleep 5; CDONE=1; fi
  txt "$1"; sleep 2; key enter; sleep 7
}
openfile log.txt

# ===== the log list: the newest commit as the server names it, and the order behind it =====
# THE ROWS ARE THE EVIDENCE, NOT THE LIST'S TITLE. These two rows first gated on a header line ("<n> commits (Enter
# shows the commit)"). The list paints that title where a dump does not carry it: on build 50671819425 glog.xml held
# both commit lines, in git's order, and both rows still reported NO-SIGNAL about a title they could not read. A gate on
# something the screen does not expose measures the row's own expectation, not the build. The gate is the dump being
# non-empty, and the commit lines are what the verdict rests on - which is what reds a build whose list drops or
# reorders them.
# MEASURES NOW: the commit lines the list renders, against git log on the server. It used to gate on the list's own
# title ("<n> commits (Enter shows the commit)"), which a dump does not carry - so it measured the row's expectation of
# a title and said NO-SIGNAL about a screen that had already answered it.
markl; palcmd "Git: Browse Log (Enter shows commit)"; sleep 4; hidekb; dump glog; shot gitcmd-log
LNEW=$(line_count glog "$NEWEST")
LOLD=$(line_count glog "$OLDER")
FIRSTLINE=$(texts glog | grep -F -n "$NEWEST" | head -1 | cut -d: -f1)
OLDLINE=$(texts glog | grep -F -n "$OLDER" | head -1 | cut -d: -f1)
if [ ! -s "$OUT/glog.xml" ]; then
  resn GITCMD-LOG-NEWEST "the log list names the newest commit as the server does (hash, date, author, subject)" "glog.xml is empty, so the screen after the log command was never read; expected line '$NEWEST'"
  resn GITCMD-LOG-ORDER "the log list shows the previous commit as the second entry, not the first" "glog.xml is empty, so the order was never read; expected second line '$OLDER'"
else
  res GITCMD-LOG-NEWEST "the log list names the newest commit exactly as the server does ('$NEWEST'); the row lines are the evidence and no list title is read, because the title is painted where a dump does not carry it" \
    $(gitcmd_line_ok "$LNEW" "$NEWEST") \
    "glog.xml: '$NEWEST' x$LNEW; server: HEAD $HEAD_H, $NCOMMITS commits"
  # Order, not presence: the older commit must be in the list, and the list must not be showing it as the newest row.
  # The first row is the one under the selection, which the dump marks by the row's own text order; the row asserts the
  # older line is present AND the newest line appears before it in the dump.
  ORDER_OK=0
  if [ "$(gitcmd_line_ok "$LOLD" "$OLDER")" = 1 ] && [ "$(gitcmd_order_ok "$FIRSTLINE" "$OLDLINE")" = 1 ]; then ORDER_OK=1; fi
  # NO SHELL, NO GIT OUTPUT TO ORDER. The list on screen when the SSH step failed is the app's own message, not a log, and
  # a FAIL here reads as a product defect in a run where the product was never reached. The prerequisite is named instead.
  if [ "${SSHOK:-1}" != 0 ]; then
    resn GITCMD-LOG-ORDER "the log list shows the previous commit ('$OLDER') after the newest one, in git's own order" \
      "no shell to $GITCMD_WHERE was opened in this run, so whatever the screen shows is not the server's git output and its order was never measured - a prerequisite, not a product finding"
  else
  res GITCMD-LOG-ORDER "the log list shows the previous commit ('$OLDER') after the newest one, in git's own order" "$ORDER_OK" \
    "glog.xml: newest x$LNEW at node $FIRSTLINE, previous x$LOLD at node $OLDLINE; server order: HEAD then HEAD~1"
  fi
fi

# ===== Enter on the list opens that commit, and the document it opens is named after the hash it opened =====
markl; key enter; sleep 5; hidekb; dump gshow; shot gitcmd-show
TITLE="git show $HEAD_H.txt"
if [ ! -s "$OUT/gshow.xml" ]; then
  resn GITCMD-LOG-SHOW "Enter on the log row opens that commit, in a document named after the hash it opened" "gshow.xml is empty, so the screen after Enter was never read; expected a document titled '$TITLE'"
else
  # The title alone is the claim: it is composed from the row's own hash, so a build that opened a different commit
  # (or nothing) cannot produce it. The body is not asserted here - the editor paints text rather than exposing it -
  # and the row says so instead of implying it read the diff.
  res GITCMD-LOG-SHOW "Enter on the log row opens that commit, in a document named after the hash it opened ('$TITLE'; the body is not asserted)" \
    $(gitcmd_title_ok "$(line_count gshow "$TITLE")") "gshow.xml: '$TITLE' x$(line_count gshow "$TITLE"); frame gitcmd-show.png"
fi

# ===== the commit route: the message reaches the repository, and the tracked change leaves the working tree =====
# The tree is dirtied here, after the log rows have read it clean, so those rows keep measuring a clean repo. The app's
# own toast ("Commit...") is written before the command runs and cannot say a commit happened; the server can, so every
# half of this row is read there: the message git recorded, the commit count, the working tree, and HEAD's copy of the
# file the fixture changed.
MSG="gitcmd commit GITCMD43"
sudo -u "$GITCMD_USER" GITCMD_HOME="$GITCMD_HOME" bash -c 'printf "four\n" >> "$GITCMD_HOME"/gitcmd/log.txt'
BEFORE=$(SRV rev-list --count HEAD 2>/dev/null)
DIRTYB=$(SRV status --porcelain 2>/dev/null | wc -l)
markl; palcmd "Git: Commit All Tracked"; sleep 3; hidekb; dump gcommit; shot gitcmd-commit-prompt
if [ ! -s "$OUT/gcommit.xml" ] || ! grep -q 'Commit message' "$OUT/gcommit.xml"; then
  resn GITCMD-COMMIT "the git palette's commit row takes a message and the repository shows the commit it made ('$MSG')" \
    "gcommit.xml carries no 'Commit message' prompt, so the route was never entered (dirty entries before: $DIRTYB, commits: $BEFORE)"
else
  txt "$MSG"; key enter; sleep 8
  SUBJ=$(SRV log -1 --pretty=%s 2>/dev/null)
  AFTER=$(SRV rev-list --count HEAD 2>/dev/null)
  PORC=$(SRV status --porcelain 2>/dev/null | wc -l)
  HEADHAS=$(SRV show HEAD:log.txt 2>/dev/null | grep -c '^four$')
  res GITCMD-COMMIT "the git palette's commit row commits the tracked change: the repository's newest subject is the message typed ('$MSG'), the count moved by one, the working tree is clean, and HEAD's log.txt carries the appended line" \
    $(gitcmd_commit_ok "$SUBJ" "$MSG" "$AFTER" "$((BEFORE + 1))" "$PORC" "$HEADHAS") \
    "server: HEAD subject '${SUBJ:-none}', commits $BEFORE -> ${AFTER:-?}, dirty entries after: ${PORC:-?}, 'four' in HEAD:log.txt x${HEADHAS:-0}; frame gitcmd-commit-prompt.png"
fi

# ===== the amend route: HEAD's message changes, its tree does not, and a published commit says so =====
# CASE 1, a local commit. Amend replaces HEAD: the count does not move, the subject does, and the tree object is the one
# it already was - amending a message must not touch a file. The app also logs which case it took, in a debug build only,
# because the row that covers the published case cannot read a tab title a narrow screen truncates.
MSG_A="gitcmd amended GITCMD44"
TREE_B=$(SRV rev-parse 'HEAD^{tree}' 2>/dev/null)
CNT_B=$(SRV rev-list --count HEAD 2>/dev/null)
PREV_B=$(SRV log -1 --skip=1 --pretty=%s 2>/dev/null)
markl; palcmd "Git: Amend Last Commit"; sleep 3; hidekb; dump gamend; shot gitcmd-amend-prompt
if [ ! -s "$OUT/gamend.xml" ] || ! grep -q 'Amend message' "$OUT/gamend.xml"; then
  resn GITCMD-AMEND "the palette's amend row rewrites HEAD's message: the subject is the message typed ('$MSG_A'), the commit count did not move, and the tree is the one it already was" \
    "gamend.xml carries no 'Amend message' prompt, so the route was never entered (commits before: $CNT_B, HEAD was '$PREV_B')"
else
  txt "$MSG_A"; key enter; sleep 8
  SUBJ_A=$(SRV log -1 --pretty=%s 2>/dev/null)
  CNT_A=$(SRV rev-list --count HEAD 2>/dev/null)
  TREE_A=$(SRV rev-parse 'HEAD^{tree}' 2>/dev/null)
  PREV_A=$(SRV log -1 --skip=1 --pretty=%s 2>/dev/null)
  LOG_A=$(logcount 'git amend: already-pushed=false')
  res GITCMD-AMEND "the palette's amend row rewrites HEAD's message: the subject is the message typed ('$MSG_A'), the commit count did not move, the tree object is unchanged, and the commit before HEAD is the same one" \
    $( [ "$(gitcmd_amend_ok "$SUBJ_A" "$MSG_A" "$CNT_A" "$CNT_B" "$TREE_A" "$TREE_B" "$PREV_A" "$PREV_B")" = 1 ] && [ "$LOG_A" -ge 1 ] && echo 1 || echo 0 ) \
    "server: HEAD subject '${SUBJ_A:-none}', commits $CNT_B -> ${CNT_A:-?}, tree ${TREE_B:-?} -> ${TREE_A:-?}, HEAD~1 '${PREV_A:-none}'; app log 'already-pushed=false' x$LOG_A; frame gitcmd-amend-prompt.png"
fi

# CASE 2, a commit that is already on a server. The amend still succeeds and the next plain push is refused, so the app
# has to say which case it took: the row reads that line, and reads the server for the same facts as case 1.
REMOTE="$GITCMD_HOME"/gitcmd-remote.git
sudo -u "$GITCMD_USER" bash -c "rm -rf $REMOTE && git init -q --bare $REMOTE && cd "$GITCMD_HOME"/gitcmd && (git remote remove origin 2>/dev/null || true) && git remote add origin $REMOTE && git push -q -u origin HEAD" >/dev/null 2>&1
AHEAD=$(SRV rev-list --count '@{u}..HEAD' 2>/dev/null)
MSG_P="gitcmd amended pushed GITCMD45"
if [ "${AHEAD:-x}" != 0 ]; then
  resn GITCMD-AMEND-PUSHED "an amend on a branch whose HEAD is already published says so: the app reports the pushed case and the repository keeps its commit count" \
    "the fixture could not be put in the published state (rev-list @{u}..HEAD = '${AHEAD:-none}'), so the case was never reached"
else
  TREE_PB=$(SRV rev-parse 'HEAD^{tree}' 2>/dev/null)
  CNT_PB=$(SRV rev-list --count HEAD 2>/dev/null)
  PREV_PB=$(SRV log -1 --skip=1 --pretty=%s 2>/dev/null)
  markl; palcmd "Git: Amend Last Commit"; sleep 3; hidekb; dump gamendp; shot gitcmd-amend-pushed
  if [ ! -s "$OUT/gamendp.xml" ] || ! grep -q 'Amend message' "$OUT/gamendp.xml"; then
    resn GITCMD-AMEND-PUSHED "an amend on a branch whose HEAD is already published says so: the app reports the pushed case and the repository keeps its commit count" \
      "gamendp.xml carries no 'Amend message' prompt, so the published case was never entered (ahead: $AHEAD)"
  else
    txt "$MSG_P"; key enter; sleep 8
    SUBJ_P=$(SRV log -1 --pretty=%s 2>/dev/null)
    CNT_P=$(SRV rev-list --count HEAD 2>/dev/null)
    TREE_P=$(SRV rev-parse 'HEAD^{tree}' 2>/dev/null)
    PREV_P=$(SRV log -1 --skip=1 --pretty=%s 2>/dev/null)
    LOG_P=$(logcount 'git amend: already-pushed=true')
    res GITCMD-AMEND-PUSHED "an amend on a branch whose HEAD is already published still amends it (subject '$MSG_P', count $CNT_PB -> ${CNT_P:-?}, tree unchanged), and the app says the push will need --force-with-lease instead of leaving it to the next push to refuse" \
      $( [ "$(gitcmd_amend_ok "$SUBJ_P" "$MSG_P" "$CNT_P" "$CNT_PB" "$TREE_P" "$TREE_PB" "$PREV_P" "$PREV_PB")" = 1 ] && [ "$LOG_P" -ge 1 ] && echo 1 || echo 0 ) \
      "server: HEAD subject '${SUBJ_P:-none}', commits $CNT_PB -> ${CNT_P:-?}, tree ${TREE_PB:-?} -> ${TREE_P:-?}, HEAD~1 '${PREV_P:-none}'; app log 'already-pushed=true' x$LOG_P; frame gitcmd-amend-pushed.png"
  fi
fi

# ===== the branch delete route: -d first, the warning names the commits, the second run deletes with -D =====
# The fixture gets three branches to delete, each for a different reason: a merged one (-d works), one that carries a
# commit HEAD does not have (-d refuses, so the arm is what the second press is for), and one that tracks a branch on the
# bare remote (deleting it here must not touch the server).
# trk is cut from the CHECKED-OUT branch, not from HEAD-as-it-happens-to-be: the line above leaves HEAD on unm, and a
# trk built from unm carries a commit HEAD does not have, so the app takes the armed-unmerged path and the upstream
# case is never reached (build 50671819425: result=armed-unmerged unmerged=1 upstream=origin/trk). A fixture that
# makes the product answer a different question than the row asks is the row's defect, not the product's.
BR_HEAD=$(SRV rev-parse --abbrev-ref HEAD 2>/dev/null)
sudo -u "$GITCMD_USER" GITCMD_HOME="$GITCMD_HOME" bash -c '
  set -e
  cd "$GITCMD_HOME"/gitcmd
  git branch -f gone HEAD
  git checkout -q -B unm HEAD
  printf "unmerged\n" > unm.txt
  git add unm.txt && git commit -qm "unmerged commit GITCMD46"
  git checkout -q -B trk '"$BR_HEAD"'
  git push -q -u origin trk
  git checkout -q '"$BR_HEAD"'
' >/dev/null 2>&1
UNMSHA=$(SRV rev-parse unm 2>/dev/null)
SETUP_OK=1
[ -n "$(SRV for-each-ref refs/heads/gone 2>/dev/null)" ] || SETUP_OK=0
[ -n "$UNMSHA" ] || SETUP_OK=0
[ -n "$(SRV for-each-ref refs/heads/trk 2>/dev/null)" ] || SETUP_OK=0
delbranch() { # branch
  markl; palcmd "Git: Delete Branch..."; sleep 3; hidekb; dump "gdel_$1"; txt "$1"; sleep 1; key enter; sleep 6
}
# CASE 1: a merged branch. -d deletes it, and HEAD does not move.
if [ "$SETUP_OK" != 1 ]; then
  resn GITCMD-BRANCH-DELETE "deleting a merged branch from the palette removes its ref and leaves HEAD where it was" \
    "the fixture did not get its three branches (gone='$(SRV for-each-ref refs/heads/gone 2>/dev/null)', unm='$UNMSHA', trk='$(SRV for-each-ref refs/heads/trk 2>/dev/null)')"
else
  delbranch gone
  GONE=$(SRV for-each-ref refs/heads/gone 2>/dev/null | wc -l)
  HEADAFTER=$(SRV rev-parse --abbrev-ref HEAD 2>/dev/null)
  shot gdel_gone
  res GITCMD-BRANCH-DELETE "deleting a merged branch from the palette removes its ref (refs/heads/gone gone on the server) and leaves HEAD on '$BR_HEAD'" \
    $( [ "$(gitcmd_ref_ok "$GONE" 0)" = 1 ] && [ "$HEADAFTER" = "$BR_HEAD" ] && echo 1 || echo 0 ) \
    "server: refs/heads/gone lines=$GONE, HEAD '$BR_HEAD' -> '${HEADAFTER:-?}'; frame gdel_gone.png"
  # CASE 2: a branch that carries a commit HEAD does not have. The first attempt must not delete it: it warns, names the
  # commits, and arms. The ref still being there is the proof that the warning was not a message printed after a delete.
  delbranch unm
  UNM1=$(SRV for-each-ref refs/heads/unm 2>/dev/null | wc -l)
  ARM=$(logcount 'git.branch-delete name=unm result=armed-unmerged unmerged=1')
  shot gdel_unm
  res GITCMD-BRANCH-DELETE-UNMERGED "the first attempt on a branch whose commit is not merged deletes nothing: the ref is still on the server and the app reports the armed case with the commit it named" \
    $( [ "$(gitcmd_ref_ok "$UNM1" 1)" = 1 ] && [ "$(gitcmd_logline_ok "$ARM")" = 1 ] && echo 1 || echo 0 ) \
    "server: refs/heads/unm lines=$UNM1 (1 = nothing was deleted); app log 'armed-unmerged unmerged=1' x$ARM; frame gdel_unm.png"
  # CASE 3: the same command again, same branch, same commit: -D deletes the ref, and the commit object is still there -
  # that is the difference between removing a ref and destroying work.
  delbranch unm
  UNM2=$(SRV for-each-ref refs/heads/unm 2>/dev/null | wc -l)
  OBJ=$(SRV cat-file -e "$UNMSHA^{commit}" >/dev/null 2>&1 && echo 1 || echo 0)
  FORCED=$(logcount 'git.branch-delete name=unm result=deleted-force')
  shot gdel_unm2
  res GITCMD-BRANCH-DELETE-FORCE "the second attempt deletes the unmerged branch with -D (ref gone) and the commit it carried is still an object in the repository" \
    $( [ "$(gitcmd_ref_ok "$UNM2" 0)" = 1 ] && [ "$OBJ" = 1 ] && [ "$(gitcmd_logline_ok "$FORCED")" = 1 ] && echo 1 || echo 0 ) \
    "server: refs/heads/unm lines=$UNM2, cat-file -e ${UNMSHA:-none}^{commit} = $OBJ; app log 'deleted-force' x$FORCED; frame gdel_unm2.png"
  # CASE 4: a branch that tracks a remote. The local ref goes, the branch on the bare remote stays, and the app says so.
  # MEASURES NOW: deleting a MERGED tracking branch, where -d is the delete and the only thing left to say is that the
  # remote ref stays. It used to run on a trk cut from the unmerged branch, so the app answered the unmerged question
  # (arm, warn, delete nothing) and the upstream case was never reached.
  delbranch trk
  TRKL=$(SRV for-each-ref refs/heads/trk 2>/dev/null | wc -l)
  TRKR=$(sudo -u "$GITCMD_USER" git --git-dir="$GITCMD_HOME"/gitcmd-remote.git for-each-ref refs/heads/trk 2>/dev/null | wc -l)
  UPL=$(logcount 'git.branch-delete name=trk .*upstream=origin/trk')
  shot gdel_trk
  res GITCMD-BRANCH-DELETE-UPSTREAM "deleting a tracking branch locally leaves the branch on the server (refs/heads/trk still in the bare remote) and the app names the upstream it did not touch" \
    $( [ "$(gitcmd_ref_ok "$TRKL" 0)" = 1 ] && [ "$(gitcmd_ref_ok "$TRKR" 1)" = 1 ] && [ "$(gitcmd_logline_ok "$UPL")" = 1 ] && echo 1 || echo 0 ) \
    "server: local refs/heads/trk lines=$TRKL, remote refs/heads/trk lines=$TRKR; app log 'upstream=origin/trk' x$UPL; frame gdel_trk.png"
fi

# ===== the undo route: the commit goes, its content stays, and the file's bytes are the ones it had =====
# CASE 1, a commit nobody has. The count moves down by one, HEAD becomes the commit that came before it, something is
# staged, and the working file's bytes are byte-for-byte what they were before the undo - which is the fact that tells
# --soft from --hard.
undo_setup() { # message line-to-append
  sudo -u "$GITCMD_USER" bash -c "cd "$GITCMD_HOME"/gitcmd && printf '$2\\n' >> log.txt && git add log.txt && git commit -qm '$1'"
}
FILE="$GITCMD_HOME"/gitcmd/log.txt
undo_run() { markl; palcmd "Git: Undo Last Commit (keep changes)"; sleep 8; }
undo_setup "gitcmd undo target GITCMD47" five
BYTES_B=$(sudo -u "$GITCMD_USER" md5sum "$FILE" 2>/dev/null | cut -d' ' -f1)
CNT_B=$(SRV rev-list --count HEAD 2>/dev/null)
PREV_S=$(SRV log -1 --skip=1 --pretty=%s 2>/dev/null)
undo_run
BYTES_A=$(sudo -u "$GITCMD_USER" md5sum "$FILE" 2>/dev/null | cut -d' ' -f1)
CNT_A=$(SRV rev-list --count HEAD 2>/dev/null)
SUBJ_A=$(SRV log -1 --pretty=%s 2>/dev/null)
STAGED_A=$(SRV status --porcelain 2>/dev/null | grep -c '^[MADRC]')
LOG_U=$(logcount 'git.undo-commit result=undone pushed=false')
res GITCMD-UNDO-COMMIT "undoing the last commit takes the commit back (count $CNT_B -> ${CNT_A:-?}, HEAD is the commit before it), leaves its change staged, and leaves the working file's bytes unchanged" \
  $( [ "$(gitcmd_undo_ok "$CNT_A" "$((CNT_B - 1))" "$SUBJ_A" "$PREV_S" "$STAGED_A" "$BYTES_B" "$BYTES_A")" = 1 ] && [ "$(gitcmd_logline_ok "$LOG_U")" = 1 ] && echo 1 || echo 0 ) \
  "server: commits $CNT_B -> ${CNT_A:-?}, HEAD subject '${SUBJ_A:-none}' (expected '${PREV_S:-none}'), staged entries=$STAGED_A, file md5 ${BYTES_B:-none} -> ${BYTES_A:-none}; app log 'undone pushed=false' x$LOG_U"

# CASE 2, a commit that is already on the server. The undo still runs, and it leaves the branch one commit BEHIND its
# upstream - the divergence the warning is about, counted on the server rather than taken from the app's words.
# MEASURES NOW: undoing a commit that is really on the server, because the fixture's push lands. It used to run after a
# non-fast-forward push that never landed, so the case was never reached and the row could only say NO-SIGNAL.
undo_setup "gitcmd undo pushed GITCMD48" six
# -f, and only here: this bare remote is the throwaway fixture. The amend rows above rewrote a commit that was already
# published, so the branch has diverged from origin and a plain push is non-fast-forward - which is how this row came
# back NO-SIGNAL with rev-list @{u}..HEAD = 2 on build 50671819425.
sudo -u "$GITCMD_USER" GITCMD_HOME="$GITCMD_HOME" bash -c 'cd "$GITCMD_HOME"/gitcmd && git push -q -f origin HEAD' >/dev/null 2>&1
AHEAD_B=$(SRV rev-list --count '@{u}..HEAD' 2>/dev/null)
if [ "${AHEAD_B:-x}" != 0 ]; then
  resn GITCMD-UNDO-COMMIT-PUSHED "undoing a commit that is already on the server still takes it back, and the branch is left one commit behind its upstream" \
    "the fixture could not put the commit on the server (rev-list @{u}..HEAD = '${AHEAD_B:-none}'), so the case was never reached"
else
  BYTES_PB=$(sudo -u "$GITCMD_USER" md5sum "$FILE" 2>/dev/null | cut -d' ' -f1)
  CNT_PB=$(SRV rev-list --count HEAD 2>/dev/null)
  PREV_PS=$(SRV log -1 --skip=1 --pretty=%s 2>/dev/null)
  undo_run
  BYTES_PA=$(sudo -u "$GITCMD_USER" md5sum "$FILE" 2>/dev/null | cut -d' ' -f1)
  CNT_PA=$(SRV rev-list --count HEAD 2>/dev/null)
  SUBJ_PA=$(SRV log -1 --pretty=%s 2>/dev/null)
  STAGED_PA=$(SRV status --porcelain 2>/dev/null | grep -c '^[MADRC]')
  BEHIND=$(SRV rev-list --count 'HEAD..@{u}' 2>/dev/null)
  LOG_UP=$(logcount 'git.undo-commit result=undone pushed=true')
  res GITCMD-UNDO-COMMIT-PUSHED "undoing a published commit still takes it back and keeps its content, and the branch is left one commit behind its upstream ($BEHIND), which is the state the app says needs --force-with-lease" \
    $( [ "$(gitcmd_undo_ok "$CNT_PA" "$((CNT_PB - 1))" "$SUBJ_PA" "$PREV_PS" "$STAGED_PA" "$BYTES_PB" "$BYTES_PA")" = 1 ] && [ "$(gitcmd_ref_ok "$BEHIND" 1)" = 1 ] && [ "$(gitcmd_logline_ok "$LOG_UP")" = 1 ] && echo 1 || echo 0 ) \
    "server: commits $CNT_PB -> ${CNT_PA:-?}, HEAD subject '${SUBJ_PA:-none}' (expected '${PREV_PS:-none}'), staged entries=$STAGED_PA, file md5 ${BYTES_PB:-none} -> ${BYTES_PA:-none}, HEAD behind @{u} by ${BEHIND:-?}; app log 'undone pushed=true' x$LOG_UP"
fi

# ===== the stash routes: apply keeps the entry and brings the work back; drop removes the entry and touches nothing =====
# The fixture is made clean first, then the change is stashed, so the apply cannot conflict: a row that reds on a
# conflict is measuring the fixture, not the feature, and the cell says so.
FILE="$GITCMD_HOME"/gitcmd/log.txt
sudo -u "$GITCMD_USER" GITCMD_HOME="$GITCMD_HOME" bash -c 'cd "$GITCMD_HOME"/gitcmd && git reset -q && git checkout -q -- . && printf "seven\n" >> log.txt && git stash push -u -q -m "gitcmd stash GITCMD49"' >/dev/null 2>&1
ST_B=$(SRV stash list 2>/dev/null | wc -l)
DIRT_B=$(SRV status --porcelain 2>/dev/null | wc -l)
if [ "$ST_B" != 1 ] || [ "$DIRT_B" != 0 ]; then
  resn GITCMD-STASH-APPLY "apply brings the stashed change back into a clean tree and keeps the entry in the list" \
    "the fixture is not in the state the row needs (stash entries=$ST_B, dirty entries=$DIRT_B; both must be 1 and 0), so the apply was never reached"
  resn GITCMD-STASH-DROP "drop removes the entry and leaves the working tree's bytes alone" \
    "the fixture is not in the state the row needs (stash entries=$ST_B, dirty entries=$DIRT_B), so the drop was never reached"
else
  markl; palcmd "Git: Stash Apply (keep the stash)"; sleep 6
  ST_A=$(SRV stash list 2>/dev/null | wc -l)
  MARK=$(sudo -u "$GITCMD_USER" grep -c '^seven$' "$FILE" 2>/dev/null)
  APPLOG=$(logcount 'git.stash-apply result=applied count=1 tree=changed')
  res GITCMD-STASH-APPLY "apply brings the stashed change back into the tree ('seven' is in the file again) and keeps the entry: the stash list still holds it, and the app reports the applied case" \
    "$(gitcmd_stash_apply_ok "$ST_A" 1 "$MARK" "$APPLOG")" \
    "server: stash entries $ST_B -> ${ST_A:-?} (must stay 1), 'seven' in log.txt x${MARK:-0}; app log 'applied count=1 tree=changed' x$APPLOG; frame/step: palcmd Git: Stash Apply"

  # DROP. The tree already carries the applied change; the drop must not touch a byte of it. First press arms and drops
  # nothing - the entry still being in the list is the proof - and the second press removes it.
  MD5_B=$(sudo -u "$GITCMD_USER" md5sum "$FILE" 2>/dev/null | cut -d' ' -f1)
  markl; palcmd "Git: Stash Drop..."; sleep 3; hidekb; dump gstash; txt "GITCMD49"; sleep 1; key enter; sleep 5
  ST_ARM=$(SRV stash list 2>/dev/null | wc -l)
  ARMLOG=$(logcount 'git.stash-drop .*result=armed')
  markl; palcmd "Git: Stash Drop..."; sleep 3; hidekb; dump gstash2; txt "GITCMD49"; sleep 1; key enter; sleep 5
  ST_D=$(SRV stash list 2>/dev/null | wc -l)
  MD5_A=$(sudo -u "$GITCMD_USER" md5sum "$FILE" 2>/dev/null | cut -d' ' -f1)
  DROPLOG=$(logcount 'git.stash-drop .*result=dropped count=0')
  res GITCMD-STASH-DROP "dropping a stash takes the entry out of the list (first press only arms and drops nothing) and leaves the working file's bytes exactly as they were" \
    $( [ "$(gitcmd_ref_ok "$ST_ARM" 1)" = 1 ] && [ "$(gitcmd_ref_ok "$ST_D" 0)" = 1 ] && [ "$(gitcmd_logline_ok "$ARMLOG")" = 1 ] && [ "$(gitcmd_logline_ok "$DROPLOG")" = 1 ] && [ -n "$MD5_B" ] && [ "$MD5_B" = "$MD5_A" ] && echo 1 || echo 0 ) \
    "server: stash entries after the armed press=${ST_ARM:-?} (must stay 1), after the drop=${ST_D:-?} (must be 0), log.txt md5 ${MD5_B:-none} -> ${MD5_A:-none}; app log 'armed' x$ARMLOG, 'dropped count=0' x$DROPLOG; frames gstash.png gstash2.png"
fi

# ===== a command that fails opens a document with git's own words =====
# LAST, because it moves the app's working folder to a directory that is not a repository and leaves it there.
# The document body is an editor buffer, so the row reads git's sentence from the debug line the same branch writes
# (words=<git's first line>) and reads the failure itself from the server: the directory is not a repo, so the command
# really failed rather than being made to look as if it had.
sudo -u "$GITCMD_USER" GITCMD_HOME="$GITCMD_HOME" bash -c 'rm -rf "$GITCMD_HOME"/notarepo && mkdir -p "$GITCMD_HOME"/notarepo && printf "not a repo\n" > "$GITCMD_HOME"/notarepo/plain.txt' >/dev/null 2>&1
NOTREPO=0; sudo -u "$GITCMD_USER" git -C "$GITCMD_HOME"/notarepo rev-parse --show-toplevel >/dev/null 2>&1 || NOTREPO=1
# MEASURES NOW: the document a failing command opens, in a folder the app has really moved to. It used to assume the
# browse palette had moved it, so it measured git log SUCCEEDING in the repository and read that success document as a
# missing failure document.
# THE MOVE IS READ BACK BEFORE ANYTHING IS ASKED OF IT. A bare "notarepo" typed into this palette filtered the listing
# instead of moving the folder on build 50671819425, the working folder never left the repository, git log SUCCEEDED, and
# the row read a success document and called it a missing failure document. The dump taken after the navigation is what
# proves the app moved before the row asks git to fail there.
# ROW NAVIGATION, NOT A TYPED PATH. In REMOTE mode the palette's text is a FILTER over the listing, not a destination:
# measured on c8fe5369 at 06:14 on 2026-12-23, the palette held three rows ("../", ".git/", one entry), typing the absolute
# path filtered them to zero, and Enter on zero rows logged `reason=no-row-at-index` and committed nothing. The folder is
# reached the way a user reaches it - the parent row, then the entry - and the move is read back before anything is asked
# of it. A typed path is not a cd target in this palette and is not made into one here.
markl; palcmd "Remote: Browse Server Files (SFTP)"; sleep 3
# THE ROW IS NAMED AS A LITERAL, NOT AS A PATTERN. tapt hands its argument to text_attrs_tap, which compiles it with
# re.compile and taps the FIRST node whose text matches - and "../" is the regular expression "any three characters".
# On 00162585 it matched a node outside the palette, the tap landed in the editor (the two dumps differ in exactly one
# node: Ln 1, Col 1 -> Ln 2, Col 1), no palette row was ever tapped - zero `palette tap` lines against 31
# `palette enter` - and GITCMD-FAILURE-DOC reported MANUAL about a folder the palette was never asked to leave. Anchored
# and escaped, this taps the "../" row and nothing else.
dump gbrowse0; tapt gbrowse0 '^\.\./$'; sleep 3; dump gbrowse1
tapt gbrowse1 "notarepo"; sleep 4
dump gnotrepo; shot gitcmd-notrepo
CD_OK=$(line_count gnotrepo "$GITCMD_HOME/notarepo")
txt "plain.txt"; sleep 2; key enter; sleep 7
markl; palcmd "Git: Log"; sleep 6; hidekb; dump gfail; shot gitcmd-failure
FTITLE=$(line_count gfail "git Log (failed).txt")
FLOG=$(logcount 'git.failure title=Log kind=git args=log')
FWORDS=$(logcount 'words=fatal: not a git repository')
if [ "${CD_OK:-0}" -lt 1 ]; then
  resn GITCMD-FAILURE-DOC "a git command that fails opens a document named after it, carrying git's own sentence" \
    "the browse palette never moved the working folder to "$GITCMD_HOME"/notarepo (gnotrepo.xml carries that path x${CD_OK:-0}), so the failing command was never reached - and a git log that runs in the repository succeeds, which is what a missing failure document would look like if it were believed"
else
res GITCMD-FAILURE-DOC "a git command that fails opens a document named after it, carrying git's own sentence (the folder is not a repository on the server), read from the log line; the row asserts the document, the title and the log line, and asserts nothing about a toast - the toast path is what the control leg establishes, because a build that keeps the toast in that branch has no title and no log line and cannot pass this row" \
  $( [ "$(gitcmd_ref_ok "$NOTREPO" 1)" = 1 ] && [ "$(gitcmd_ref_ok "$FTITLE" 1)" = 1 ] && [ "$(gitcmd_logline_ok "$FLOG")" = 1 ] && [ "$(gitcmd_logline_ok "$FWORDS")" = 1 ] && echo 1 || echo 0 ) \
  "server: 'git -C "$GITCMD_HOME"/notarepo rev-parse --show-toplevel' fails=$NOTREPO (1 = it really is not a repo); gnotrepo.xml: cwd '"$GITCMD_HOME"/notarepo' x$CD_OK; gfail.xml: 'git Log (failed).txt' x${FTITLE:-0}; app log 'git.failure title=Log kind=git' x${FLOG:-0}, 'words=fatal: not a git repository' x${FWORDS:-0}; frames gitcmd-notrepo.png gitcmd-failure.png"
fi

# ===== fetch: the remote moves, fetch brings the ref, and the panel's counts move with it =====
# A DIFFERENTIAL, not a number: the fixture is put in sync, the count is recorded, the remote is moved by a clone that
# pushes, the count is recorded again while the local refs are still stale, and only then does the palette fetch. A build
# that hardcodes "0 ahead / 1 behind" in the panel passes nothing here, because the same string has to be absent before
# the fetch and present after it, and the ref has to equal the remote's tip.
BRN=$(SRV rev-parse --abbrev-ref HEAD 2>/dev/null)
REMOTE="$GITCMD_HOME"/gitcmd-remote.git
# THE SYNC MOVES THE BRANCH, AND A DIRTY TREE MUST NOT STOP IT. On 50759805042 every gitcmd leg read NO-SIGNAL with
# "behind before=1": the rows above leave log.txt modified and the commit history one ahead of the remote after the undo
# rows, and `git checkout -B` refuses to switch with local changes, so the branch never moved to origin and the fixture's
# own precondition (behind 0 before the fetch) was never met. The row then measured nothing on every build, including its
# own mutation leg. The discard comes first, then the fetch, then the branch is moved hard onto the remote: the tree the
# row measures starts in sync, and MD5_FB is taken after all of it.
sudo -u "$GITCMD_USER" bash -c "cd "$GITCMD_HOME"/gitcmd && git reset -q && git checkout -q -- . && git fetch -q origin && git reset -q --hard 'origin/$BRN'" >/dev/null 2>&1
BEHIND_B=$(SRV rev-list --count 'HEAD..@{u}' 2>/dev/null)
MD5_FB=$(sudo -u "$GITCMD_USER" md5sum "$GITCMD_HOME"/gitcmd/log.txt 2>/dev/null | cut -d' ' -f1)
# The remote moves, and the local repository is left not knowing it.
sudo -u "$GITCMD_USER" bash -c "rm -rf "$GITCMD_HOME"/gitcmd-clone && git clone -q $REMOTE "$GITCMD_HOME"/gitcmd-clone && cd "$GITCMD_HOME"/gitcmd-clone && git config user.email qa@example.com && git config user.name qa && git config commit.gpgsign false && printf 'remote\n' >> log.txt && git commit -qam 'remote commit GITCMD50' && git push -q origin HEAD" >/dev/null 2>&1
RTIP=$(sudo -u "$GITCMD_USER" git --git-dir=$REMOTE rev-parse "$BRN" 2>/dev/null)
BEHIND_STALE=$(SRV rev-list --count 'HEAD..@{u}' 2>/dev/null)
if [ "${BEHIND_B:-x}" != 0 ] || [ "${BEHIND_STALE:-x}" != 0 ] || [ -z "$RTIP" ]; then
  resn GITCMD-FETCH "fetch brings the moved remote ref and the panel's ahead/behind counts move with it, while the working tree is untouched" \
    "the fixture could not be put in the state the row needs (behind before=$BEHIND_B, behind after the remote moved but before the fetch=$BEHIND_STALE, remote tip='${RTIP:-none}'), so the fetch was never reached"
else
  markl; palcmd "Git: Fetch"; sleep 8
  BEHIND_A=$(SRV rev-list --count 'HEAD..@{u}' 2>/dev/null)
  UP=$(SRV rev-parse '@{u}' 2>/dev/null)
  MD5_FA=$(sudo -u "$GITCMD_USER" md5sum "$GITCMD_HOME"/gitcmd/log.txt 2>/dev/null | cut -d' ' -f1)
  DIRT_FA=$(SRV status --porcelain 2>/dev/null | wc -l)
  hidekb; palcmd "Git: Status / Changes"; sleep 4; hidekb; dump gfetch; shot gitcmd-fetch
  PANEL=$(texts gfetch | grep -c '0 ahead / 1 behind')
  res GITCMD-FETCH "fetch moves the remote-tracking ref to the remote's tip (behind 0 -> 1 in the differential the fixture sets up), the panel's line says '0 ahead / 1 behind', and the working tree is untouched" \
    $( [ "$(gitcmd_ref_ok "$BEHIND_A" 1)" = 1 ] && [ "$UP" = "$RTIP" ] && [ "$(gitcmd_logline_ok "$PANEL")" = 1 ] && [ -n "$MD5_FB" ] && [ "$MD5_FB" = "$MD5_FA" ] && [ "$DIRT_FA" = 0 ] && echo 1 || echo 0 ) \
    "server: behind before=$BEHIND_B (stale refs, the remote had already moved), after=${BEHIND_A:-?}, @{u}=${UP:-none} vs remote tip ${RTIP:-none}, log.txt md5 ${MD5_FB:-none} -> ${MD5_FA:-none}, dirty entries after=${DIRT_FA:-?}; panel: '0 ahead / 1 behind' x${PANEL:-0}; frame gitcmd-fetch.png"
fi

# The stub leg states what it is for: the mutation drops the subject field, so the two rows that read the subject must
# go red. A stub build where nothing reds is a mutation that never reached the row, and it must not read as a control.
if [ "$EXPECT" = stub ]; then
  NFAIL=$(grep -c '| FAIL |' "$OUT/results.md")
  if [ "$NFAIL" -lt 2 ]; then echo "stub build: only $NFAIL row(s) failed - the mutation did not reach the two subject rows"; kill $LCPID 2>/dev/null; exit 1; fi
fi
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
if grep -q "| FAIL |" "$OUT/results.md"; then echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; fi
bad=0
if grep -q "NO-SIGNAL:" "$OUT/results.md"; then echo "QA NO-SIGNAL rows (the run measured nothing here):"; grep "NO-SIGNAL:" "$OUT/results.md"; bad=2; fi
if grep -q "| INVALID |" "$OUT/results.md"; then echo "QA INVALID rows (no screen was obtained, so these rows measured nothing):"; grep "| INVALID |" "$OUT/results.md"; bad=2; fi
[ "$bad" = 0 ] || exit 2
if ! grep -q "| PASS |" "$OUT/results.md"; then echo "QA INVALID: the run contains no PASS row"; exit 2; fi
exit 0

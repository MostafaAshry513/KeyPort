#!/usr/bin/env bash
# KeyPort R11a rows: stage ONE hunk of a two-hunk file from the git panel and from the git palette, on the emulator.
# Usage: r11a_hunk_rows.sh app-debug.apk outdir
# Needs the throwaway sshd on the runner (qa@10.0.2.2, never the user's VPS) and owns its fixture at /home/qa/r11a.
#
# EXPECT=fix (default): the rows assert the route works - the hunk under the view is in the commit and the other
# hunk is still in the working tree.
# EXPECT=stub: the SAME steps against the control build, whose stageHunks stages the whole file. The rows must go
# red there, so the control rows PASS only when the route failed. That is the control that makes these rows mean
# something: a row that cannot fail on whole-file staging is a green that cannot go red.
#
# The assertions read the server repo (git show HEAD:two.txt, git diff --cached and the file on disk), never the
# pane's footer text: a footer saying "staged" is not evidence that anything was staged.
#
# EXPECT=nohunkmap: the SAME steps against a build whose hunk map is stubbed back to "the first hunk"
# (tools/qa/mutations/hunk-index-first.patch). Rows that read the SECOND block must go RED there; the first-block
# rows still pass, because for a view on the first block the stub's answer is right by accident. That is the fact
# the control rows record: the first-block rows are evidence for the route, not for the map, and the second-block
# rows are the ones that can go red on a missing map. Dispatch it with tools/qa/r11a_hunk_map_control_rows.sh.
#
# WHICH ROWS ARE MAP EVIDENCE. R11A-PANEL-SECOND and R11A-PALETTE read the second block and go red on both stubs
# (whole-file staging and the first-hunk map). R11A-PANEL reads the first block and goes red only on whole-file
# staging. The verdicts themselves are h_stage_ok / h_commit_ok below, and tools/qa/r11a_hunk_selftest.sh runs them
# on four evidence sets without an emulator.
#
# RECORD, and it invalidates rows that were already quoted as evidence: run 47631277682 (886b018) dispatched the
# feature job and the control job together, and qa-multi.yml takes ONE build_run_id, so the control job downloaded the
# FEATURE apk - both jobs report app-debug.apk 44,007,987 bytes, the same file. Every R11A-CTL-* row in that run was
# therefore attesting "the feature is red" against the feature build, which is a red that satisfies a control for the
# wrong reason. Those CTL rows are not evidence. The control half needs its own dispatch, against the stub build's own
# run id. What the run did establish: PANEL-ENTRY green on a warning-free fixture with a real "  M  two.txt",
# PALETTE-ROUTE green with the full pane in pane2.xml, and the pane header going 2 added/2 removed -> 1 added/1 removed
# after Enter, i.e. the palette route staging one hunk on the feature build.

# ---- row predicates: each row's verdict, pure, so tools/qa/r11a_hunk_selftest.sh can run every one of them on
# ---- evidence from a fix build, a map-stub build, a whole-file-stub build and a degenerate run, with no emulator.
h_stage_ok() { # count-of-the-wanted-line-in-the-index  count-of-the-other-line
  { [ "$1" -ge 1 ] && [ "$2" -eq 0 ]; } && echo 1 || echo 0; }
h_commit_ok() { # commit-has-the-wanted-line  commit-has-the-other  working-tree-still-has-the-other
  { [ "$1" -ge 1 ] && [ "$2" -eq 0 ] && [ "$3" -ge 1 ]; } && echo 1 || echo 0; }
h_ctl_ok() { # the feature row's verdict -> the control row's verdict
  # A control row is the NEGATION of the row it guards: it passes only where that row went red on this build. Written
  # as a predicate because the coupling is the thing that can rot: a control row that passes on a build where its
  # feature row passed is a green that cannot go red, and the self-test pins that relation without a device.
  { [ "$1" = 0 ]; } && echo 1 || echo 0; }

# The verdict of a whole control run: 0 when the control rows held and the route reached the feature, non-zero
# otherwise. A function, not an inline case, so tools/qa/r11a_hunk_selftest.sh can feed it results files it builds
# itself: the accounting that decides a control run is green is the one thing here that no device run can test.
r11a_bad() { # results.md  expect
  local f=$1 exp=$2 bad route
  case "$exp" in
    stub|nohunkmap)
      # A control run is green only when its control rows held: every R11A-CTL row passed, i.e. the feature rows it
      # names came back RED on this build.
      bad=$(grep -cE '\| R11A-CTL-[A-Z-]+ \|.*\| FAIL \|' "$f" || true)
      # And the route must reach the feature on THIS build too. "Red" is also what a row that never opened the pane
      # produces, so a control row must never be satisfied by a broken route: every row up to and including the pane
      # check has to PASS here, and only the staging outcome may differ between the builds.
      route=$(grep -cE '\| (FIXTURE|FIXTURE2|FIXTURE3|FIXTURE1B|KEY|SSH|PANEL-ENTRY|PANEL-ROUTE|PANEL-ROUTE-SECOND|PALETTE-ENTRY|PALETTE-ROUTE|PANEL-COMMIT-ROW|PANEL-COMMIT-ROW-SECOND|PALETTE-COMMIT-ROW|DISCARD-ROUTE) \|.*\| FAIL \|' "$f" || true)
      echo "route rows that must have passed on this control build: $route"
      echo $((bad + route))
      ;;
    *)
      grep -c '| FAIL |' "$f" || true
      ;;
  esac
}

# The self-test sources this file for the predicates alone. Everything below this line starts an emulator run.
if [ "${R11A_PREDICATES_ONLY:-0}" = 1 ]; then return 0 2>/dev/null || exit 0; fi

APK=$1; OUT=${2:-r11a-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [enter]=66 [esc]=111 [up]=19 [down]=20 [left]=21 [right]=22)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
# Ctrl+Enter is the second action of a git panel or git palette row: it opens the file's hunks.
centry(){ adb shell input keycombination $CTRL 66; sleep 1; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; sleep 1; }
KBOK=0
kbup()  { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
hidekb(){ [ "$KBOK" = 1 ] || return 0; local i; for i in 1 2 3; do kbup || return 0; adb shell input keyevent 4; sleep 1; done; }
shot()  { hidekb; adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { hidekb; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
has()   { grep -q "$1" "$OUT/$2.xml"; }
# A row that can go red on the parser bug this run exists to expose: the list must show a porcelain entry
# ("  M  two.txt" in the panel, " M two.txt" in the palette), not the text of git's own stderr. When git's warning
# lines are folded into the stream the app parses, the entry's status code becomes "wa" and its path becomes the rest
# of the warning, so the row is neither - and "two.txt appears somewhere in the dump" is then true for a dump that
# shows nothing but git's noise.
entry_ok() { # dumpname
  has 'warning:' "$1" && return 1
  has 'unable to access' "$1" && return 1
  grep -qE 'text="[ +]*M +two\.txt"' "$OUT/$1.xml"
}
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){
  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
# A row whose evidence lives on the server cannot be failed for something it never touched: FIXTURE runs before the
# app is even started, and gating it on pidof reported "app not running" for a row whose own condition had passed.
res_srv() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
tap_text() {
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; dump boot; has 'Ln [0-9]*, Col' boot && break; has "isn't responding" boot && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# --- the fixture: one file, two changes far enough apart to be two hunks (line 3 and line 25 of a 30-line file).
# --- The script owns it so it can run from any QA workflow, and rebuilds it between the two routes.
make_fixture() {
  sudo -u qa bash -c '
    set -e
    rm -rf /home/qa/r11a && mkdir -p /home/qa/r11a && cd /home/qa/r11a
    git init -q . && git config user.email qa@example.com && git config user.name qa && git config commit.gpgsign false
    # The app runs git inside the sshd session, where HOME is the runner own unreadable /home/runner, so git prints
    # "warning: unable to access .../.config/git/ignore" on stderr before the status it was asked for. A repo-local
    # excludesFile stops git reading the default one, so this fixture is warning-free: the rows then measure the
    # feature rather than git noise, and the parser bug they exist to catch has its own row (PANEL-ENTRY) instead of
    # being the reason every other row fails.
    : > /home/qa/.gitignore && git config core.excludesFile /home/qa/.gitignore
    # The same trap one door over: git add and git apply also read the default attributes file and print the same
    # "warning: unable to access .../.config/git/attributes" on stderr. Run 47631277682 showed it in the pane footer
    # where the outcome of the stage belongs. The fixture silences it so the rows measure the feature; the app defect
    # it exposed - the footer renders git stderr, so a warning replaces "staged" - is not fixed by this.
    : > /home/qa/.gitattributes && git config core.attributesFile /home/qa/.gitattributes
    seq 1 30 | sed "s/.*/line &/" > two.txt
    git add two.txt && git commit -qm base
    sed -i "3s/.*/line 3 FIRST/" two.txt
    sed -i "25s/.*/line 25 SECOND/" two.txt
  '
}
make_fixture
HUNKS=$(sudo -u qa git -C /home/qa/r11a diff --no-color -U0 -- two.txt | grep -c '^@@ ')
if [ "$HUNKS" = 2 ]; then
  res_srv FIXTURE "the fixture holds exactly two unstaged hunks in one file (line 3 and line 25)" 1 "git diff -U0 shows $HUNKS hunks"
else
  res_srv FIXTURE "the fixture holds exactly two unstaged hunks in one file (line 3 and line 25)" 0 "git diff -U0 shows $HUNKS hunks, expected 2"
  kill $LCPID 2>/dev/null; exit 1
fi
commit_has() { sudo -u qa git -C /home/qa/r11a show HEAD:two.txt 2>/dev/null | grep -c -- "$1"; }
work_has()   { sudo -u qa cat /home/qa/r11a/two.txt 2>/dev/null | grep -c -- "$1"; }
commits()    { sudo -u qa git -C /home/qa/r11a rev-list --count HEAD 2>/dev/null; }
# What the index holds right now. Without this the rows cannot tell "the hunk was staged and the commit never ran"
# from "nothing happened at all", because both leave HEAD and the working tree identical - which is how run
# 47631277682 read: the palette route HAD staged a hunk (its own pane header said 1 added, 1 removed) and the row
# still reported only "commits 1".
cached_has() { sudo -u qa git -C /home/qa/r11a diff --cached --no-color 2>/dev/null | grep -c -- "$1"; }

# Landscape, the same phone the screenshot tests use, and no soft keyboard over the frames.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2

# --- the app's ssh key, authorized on the throwaway sshd, then the shell the remote git commands ride on
fresh clear; palcmd "Terminal: Show SSH Public Key"; sleep 6
PUB=""; for i in $(seq 1 40); do PUB=$(adb shell run-as $PKG cat shared_prefs/keyport_ssh.xml 2>/dev/null | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//'); [ -n "$PUB" ] && break; sleep 2; done
res KEY "the app generated an ssh key for the test server" $([ -n "$PUB" ] && echo 1 || echo 0) "pub key present: $([ -n "$PUB" ] && echo yes || echo no)"
KBOK=1
echo "$PUB" | sudo -u qa tee /home/qa/.ssh/authorized_keys >/dev/null; sudo chmod 600 /home/qa/.ssh/authorized_keys; sudo chown qa:qa /home/qa/.ssh/authorized_keys
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
SSHOK=0; logwait_new "KeyPort : ssh: shell open" 30 || SSHOK=1
res SSH "ssh to the test server opens a shell (prerequisite: every git command here runs over it)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no)"
line exit; sleep 2
palcmd "Terminal: Close Terminal"; sleep 2
tapt foc '^Welcome$' || adb shell input tap 400 500; sleep 2

# --- open the fixture repo's file so the remote working folder is the repo the git panel reads
CDONE=0
openfile() { # name
  palcmd "Remote: Browse Server Files (SFTP)"; sleep 3
  if [ "$CDONE" != 1 ]; then txt "r11a"; sleep 1; key enter; sleep 5; CDONE=1; fi
  txt "$1"; sleep 2; key enter; sleep 7
}
openfile two.txt

# ===== route 1: the git panel, Ctrl+Enter on the changed file, Enter stages the hunk under the view =====
panel_git() { palcmd "View: Git Panel"; sleep 3; }
panel_git
dump pan0; shot r11a-panel
res PANEL-ENTRY "the git panel's row is a real unstaged porcelain entry for two.txt, not the text of git's stderr" $(entry_ok pan0 && echo 1 || echo 0) "frame r11a-panel.png; row offers to stage it: $(has 'Enter stages the file' pan0 && echo yes || echo no); git stderr in the dump: $(has 'unable to access' pan0 && echo yes || echo no)"
# Refresh (row 0) then Commit staged... (row 1) then the change (row 2): two steps down from the top.
# A frame after EACH step, because "the chord did nothing" and "the panel lost the selection on the way there" are
# different defects and the row cannot tell them apart from the end state alone.
key j; sleep 1; dump panj1; shot r11a-panel-j1
key j; sleep 1; dump panj2; shot r11a-panel-j2
centry
sleep 4; dump pane1; shot r11a-pane-panel
res PANEL-ROUTE "Ctrl+Enter on the panel row opens the diff route for that file with hunk staging armed" $(has 'stage a hunk' pane1 && echo 1 || echo 0) "frame r11a-pane-panel.png; pane title in dump: $(has 'stage a hunk' pane1 && echo yes || echo no)"
key n; sleep 1; shot r11a-block1     # the view lands on the first change block
key enter; sleep 5; shot r11a-staged1
# The stage itself, read off the index before any commit exists to confuse it with.
S1_FIRST=$(cached_has "line 3 FIRST"); S1_SECOND=$(cached_has "line 25 SECOND")
res PANEL-STAGE "Enter on the block under the view stages that hunk into the index (read before any commit)" \
  $(h_stage_ok "$S1_FIRST" "$S1_SECOND") \
  "git diff --cached has 'line 3 FIRST' x$S1_FIRST, 'line 25 SECOND' x$S1_SECOND"
key esc; sleep 2; dump afteresc1; shot r11a-after-esc1
# Commit what the index holds, from the panel's own row: Esc closed the pane and left focus in the panel with the
# selection still on the changed file's row, so k moves up to "Commit staged..." and Enter opens the message prompt.
# The palette route would work too - the global chord table (MainActivity.kt:1932) runs before the panel branch
# (:1992), so Ctrl+Shift+P is not swallowed by a focused panel. What IS swallowed while the panel or the tree has
# focus, and silently, is the chords gated on `focus == Focus.EDITOR`: the Alt block at :1971 (Alt+D diff view,
# Alt+G grep, Alt+Z wrap) and Ctrl+D/L, Ctrl+/, Ctrl+Enter, Ctrl+K, Ctrl+[/]. They do nothing at all, because :1996
# returns true for anything unhandled in those two focuses, so "not available here" looks the same as "broken".
# Esc's focus destination is NOT assumed here. In run 47631277682 this route wrote "k" and a newline into two.txt
# instead of committing, so the panel is re-opened the same way the palette route does it and the commit prompt has to
# be on screen BEFORE anything is typed. Typing into the wrong focus corrupts the fixture and hides the real result.
panel_git; key j; sleep 1; dump commitrow1; shot r11a-commitrow1
PROMPT1=$(has 'Commit message' commitrow1 && echo 1 || echo 0)
res PANEL-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt (the focus really is in the panel)" \
  "$PROMPT1" "frame r11a-commitrow1.png; commit prompt in dump: $(has 'Commit message' commitrow1 && echo yes || echo no)"
[ "$PROMPT1" = 1 ] && { txt "r11a panel hunk"; key enter; sleep 6; }
shot r11a-committed1
C1_FIRST=$(commit_has "line 3 FIRST"); C1_SECOND=$(commit_has "line 25 SECOND"); W1_SECOND=$(work_has "line 25 SECOND")
FIX1=$(h_commit_ok "$C1_FIRST" "$C1_SECOND" "$W1_SECOND")
E1="HEAD:two.txt has 'line 3 FIRST' x$C1_FIRST, 'line 25 SECOND' x$C1_SECOND; the file on disk still has 'line 25 SECOND' x$W1_SECOND; commits $(commits)"
res R11A-PANEL "panel route: the commit takes only the hunk under the view and the other hunk stays in the working tree" $FIX1 "$E1"
if [ "$EXPECT" = stub ]; then
  res R11A-CTL-PANEL "control: on the stub build the panel row must be RED (whole-file staging takes both hunks)" $(h_ctl_ok "$FIX1") "the row above must read FAIL here; $E1"
fi
if [ "$EXPECT" = nohunkmap ]; then
  # The honest half of this route: with the map stubbed to "the first hunk", the block under the view IS hunk 0, so
  # this row passes. That is why it is not evidence for the map, and the control asserts the pass rather than
  # pretending the row can go red here. If it goes red, the route broke, not the map.
  res R11A-CTL-PANEL-FIRSTBYLUCK "control: on the map-stub build the FIRST-block row still passes, so it is route evidence and not map evidence" $([ "$FIX1" = 1 ] && echo 1 || echo 0) "the row above must read PASS here; $E1"
fi

# ===== route 1b: the panel again, with the view on the SECOND block =====
# Route 1 stages the FIRST block, which a stub map gets right by accident: it answers hunk 0 and the reader's block
# is hunk 0. So route 1 cannot go red on the bug R11a removed, and a row that cannot fail on the stubbed build is
# not a row. This route puts the view on the second block, where the stub answers 0 and stages a block the reader is
# not looking at - which is the defect the map exists to prevent.
make_fixture
HUNKS1B=$(sudo -u qa git -C /home/qa/r11a diff --no-color -U0 -- two.txt | grep -c '^@@ ')
res_srv FIXTURE1B "the fixture is rebuilt for the panel's second-block route (two hunks again)" $([ "$HUNKS1B" = 2 ] && echo 1 || echo 0) "git diff -U0 shows $HUNKS1B hunks"
panel_git; key j; key j
centry
sleep 4; dump pane1b; shot r11a-pane-panel-second
res PANEL-ROUTE-SECOND "Ctrl+Enter on the panel row opens the diff route with hunk staging armed (second-block route)" $(has 'stage a hunk' pane1b && echo 1 || echo 0) "frame r11a-pane-panel-second.png; pane title in dump: $(has 'stage a hunk' pane1b && echo yes || echo no)"
key n; sleep 1; key n; sleep 1; shot r11a-block1b   # the view lands on the SECOND change block
key enter; sleep 5; shot r11a-staged1b
S1B_FIRST=$(cached_has "line 3 FIRST"); S1B_SECOND=$(cached_has "line 25 SECOND")
res PANEL-STAGE-SECOND "Enter on the SECOND block from the panel stages that hunk alone into the index (read before any commit)" \
  $(h_stage_ok "$S1B_SECOND" "$S1B_FIRST") \
  "git diff --cached has 'line 25 SECOND' x$S1B_SECOND, 'line 3 FIRST' x$S1B_FIRST"
key esc; sleep 2
panel_git; key j; sleep 1; dump commitrow1b; shot r11a-commitrow1b
PROMPT1B=$(has 'Commit message' commitrow1b && echo 1 || echo 0)
res PANEL-COMMIT-ROW-SECOND "the panel's Commit staged... row opens the commit prompt after the second-block route" \
  "$PROMPT1B" "frame r11a-commitrow1b.png; commit prompt in dump: $(has 'Commit message' commitrow1b && echo yes || echo no)"
[ "$PROMPT1B" = 1 ] && { txt "r11a panel second hunk"; key enter; sleep 6; }
shot r11a-committed1b
C1B_FIRST=$(commit_has "line 3 FIRST"); C1B_SECOND=$(commit_has "line 25 SECOND"); W1B_FIRST=$(work_has "line 3 FIRST")
FIX1B=$(h_commit_ok "$C1B_SECOND" "$C1B_FIRST" "$W1B_FIRST")
E1B="HEAD:two.txt has 'line 25 SECOND' x$C1B_SECOND, 'line 3 FIRST' x$C1B_FIRST; the file on disk still has 'line 3 FIRST' x$W1B_FIRST; commits $(commits)"
res R11A-PANEL-SECOND "panel route, second block: the commit takes only the block under the view and the first block stays in the working tree" $FIX1B "$E1B"
if [ "$EXPECT" = stub ] || [ "$EXPECT" = nohunkmap ]; then
  res R11A-CTL-PANEL-SECOND "control: on a build without the map the panel second-block row must be RED" $(h_ctl_ok "$FIX1B") "the row above must read FAIL here; $E1B"
fi

# ===== route 3: discard one change from the pane, and leave the other one in the file =====
# D arms the block under the view and a second D discards it, so a stray key cannot destroy work. The row reads the
# file on the server, not the footer: a footer saying "discarded" is not evidence that only one change went.
make_fixture
HUNKS3=$(sudo -u qa git -C /home/qa/r11a diff --no-color -U0 -- two.txt | grep -c '^@@ ')
res_srv FIXTURE3 "the fixture is rebuilt for the discard route (two hunks again)" $([ "$HUNKS3" = 2 ] && echo 1 || echo 0) "git diff -U0 shows $HUNKS3 hunks"
panel_git; key j; key j
centry
sleep 4; dump pane3; shot r11a-pane-discard
res DISCARD-ROUTE "Ctrl+Enter on the panel row opens the pane that offers the discard key" $(has 'D discards it' pane3 && echo 1 || echo 0) "frame r11a-pane-discard.png; hint in dump: $(has 'D discards it' pane3 && echo yes || echo no)"
key n; sleep 1
key d; sleep 1; shot r11a-discard-armed
key d; sleep 5; shot r11a-discarded
D3_FIRST=$(work_has "line 3 FIRST"); D3_SECOND=$(work_has "line 25 SECOND")
res R11A-DISCARD "discard route: D twice throws away the block under the view and leaves the other change in the file" \
  $([ "$D3_FIRST" -eq 0 ] && [ "$D3_SECOND" -ge 1 ] && echo 1 || echo 0) \
  "the file on disk has 'line 3 FIRST' x$D3_FIRST, 'line 25 SECOND' x$D3_SECOND; commits $(commits)"
key esc; sleep 1

# ===== route 2: the git palette, same chord, and the SECOND block, so the anchor has to follow the view =====
make_fixture
HUNKS2=$(sudo -u qa git -C /home/qa/r11a diff --no-color -U0 -- two.txt | grep -c '^@@ ')
res_srv FIXTURE2 "the fixture is rebuilt for the palette route (two hunks again)" $([ "$HUNKS2" = 2 ] && echo 1 || echo 0) "git diff -U0 shows $HUNKS2 hunks"
cshift g; sleep 4; dump pal0; shot r11a-palette
res PALETTE-ENTRY "the git palette's row is a real unstaged porcelain entry for two.txt, not the text of git's stderr" $(entry_ok pal0 && echo 1 || echo 0) "frame r11a-palette.png; git stderr in the dump: $(has 'unable to access' pal0 && echo yes || echo no)"
centry
sleep 4; dump pane2; shot r11a-pane-palette
res PALETTE-ROUTE "Ctrl+Enter on the palette row opens the diff route for that file with hunk staging armed" $(has 'stage a hunk' pane2 && echo 1 || echo 0) "frame r11a-pane-palette.png; pane title in dump: $(has 'stage a hunk' pane2 && echo yes || echo no)"
key n; sleep 1; key n; sleep 1; shot r11a-block2   # the view lands on the SECOND change block
key enter; sleep 5; shot r11a-staged2
S2_FIRST=$(cached_has "line 3 FIRST"); S2_SECOND=$(cached_has "line 25 SECOND")
res PALETTE-STAGE "Enter on the SECOND block stages the second hunk alone into the index (read before any commit)" \
  $(h_stage_ok "$S2_SECOND" "$S2_FIRST") \
  "git diff --cached has 'line 25 SECOND' x$S2_SECOND, 'line 3 FIRST' x$S2_FIRST"
key esc; sleep 2; dump afteresc2; shot r11a-after-esc2
# Ctrl+Enter left focus in the editor, so the panel opens from the palette; row 1 is "Commit staged...".
panel_git; key j; sleep 1; dump commitrow2; shot r11a-commitrow2
PROMPT2=$(has 'Commit message' commitrow2 && echo 1 || echo 0)
res PALETTE-COMMIT-ROW "the panel's Commit staged... row opens the commit prompt after the palette route" \
  "$PROMPT2" "frame r11a-commitrow2.png; commit prompt in dump: $(has 'Commit message' commitrow2 && echo yes || echo no)"
[ "$PROMPT2" = 1 ] && { txt "r11a palette hunk"; key enter; sleep 6; }
shot r11a-committed2
C2_FIRST=$(commit_has "line 3 FIRST"); C2_SECOND=$(commit_has "line 25 SECOND"); W2_FIRST=$(work_has "line 3 FIRST")
FIX2=$(h_commit_ok "$C2_SECOND" "$C2_FIRST" "$W2_FIRST")
E2="HEAD:two.txt has 'line 25 SECOND' x$C2_SECOND, 'line 3 FIRST' x$C2_FIRST; the file on disk still has 'line 3 FIRST' x$W2_FIRST"
res R11A-PALETTE "palette route: the block under the view is the one staged, and it is the second block, not the first" $FIX2 "$E2"
if [ "$EXPECT" = stub ]; then
  res R11A-CTL-PALETTE "control: on the stub build the palette row must be RED (the second block cannot be staged alone)" $(h_ctl_ok "$FIX2") "the row above must read FAIL here; $E2"
fi
if [ "$EXPECT" = nohunkmap ]; then
  res R11A-CTL-PALETTE "control: on the map-stub build the palette row must be RED (line 25 answers hunk 0)" $(h_ctl_ok "$FIX2") "the row above must read FAIL here; $E2"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
BAD=$(r11a_bad "$OUT/results.md" "$EXPECT")

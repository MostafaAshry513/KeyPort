#!/usr/bin/env bash
# KeyPort R11a new-file rows: a file that is in neither the index nor HEAD can be staged from its diff pane.
# Usage: r11a_newfile_rows.sh app-debug.apk outdir
# Needs the throwaway sshd on the runner (qa@10.0.2.2, never the user's VPS) and owns its fixture at /home/qa/r11a-new.
#
# WHY THESE ROWS EXIST. `git diff -U0 -- path` answers with nothing for an untracked file, so the diff pane's block list
# is empty, the anchor lookup returns null, and Enter and D both answer "no unstaged hunk at line N". The one file whose
# whole content is new was the one file that could not be staged a block at a time; the only route left was Stage All,
# which stages everything in the tree. The pane now runs `git add -N` on the press, and undoes it if the press fails.
#
# THE RED EACH ROW NAMES.
#   R11A-NEW-STAGE   red without the intent-to-add step: the index stays empty and the file is not staged.
#   R11A-NEW-REOPEN  red if `-N` left state behind: the pane opens on the file again and the remaining block stages
#                    normally, which a half-added index would refuse.
#   R11A-NEW-DISCARD red if a single D removes the file: the first press must only arm, and the footer must name the
#                    file it would delete.
#   R11A-NEW-CTL     the control: the same Enter on a committed file with no changes must still say "no unstaged hunk"
#                    and leave the index untouched, so no row here can pass on "Enter stages whatever is under the view".
#
# Every verdict is read from the SERVER repo (git diff --cached --name-only, the file on disk), never from the pane's
# footer: a footer that says "staged" is not evidence that anything was staged.
#
# VERDICTS. PASS, FAIL, MANUAL, SKIP; MANUAL carries 'NO-SIGNAL:' at the front of its evidence, INVALID means the dump
# was never certified, and either makes the run exit 2 rather than green. Exit 1 is a product red only.

ROWS="R11A-NEW-STAGE R11A-NEW-REOPEN R11A-NEW-DISCARD R11A-NEW-CTL"
PROBE_ROWS="ENV-KVM ENV-ADB ENV-SSHD"   # this script needs the runner's sshd, so it invokes three probes
ALL_ROWS="$PROBE_ROWS $ROWS"

APK=$1; OUT=${2:-r11a-newfile-out}; PKG=app.keyport.ide
REPO=/home/qa/r11a-new

. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"      # resn: the one shared NO-SIGNAL emitter, not a local copy
. "$(dirname "$0")/lib/sshkey.inc.sh"    # the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"     # ensure_panel/ensure_hidden: the terminal panel is a toggle, so read it
. "$(dirname "$0")/lib/env_precondition.inc.sh"
anr_suppress "$OUT" setup || true
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
env_precondition kvm adb sshd || { kill $LCPID 2>/dev/null; exit 2; }

CTRL=113; SHIFT=59; ALT=57
declare -A K=([d]=32 [j]=38 [n]=42 [p]=44 [enter]=66 [esc]=111)
kc()    { adb shell input keycombination "$@"; sleep 1; }
ctrl()  { kc $CTRL ${K[$1]}; }
cshift(){ kc $CTRL $SHIFT ${K[$1]}; }
alt()   { kc $ALT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; sleep 1; }
alive() { adb shell pidof $PKG >/dev/null; }
palcmd(){ cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 2; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { local i; for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }

screen() { dump_to "$1" || return 1; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//'; }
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

# SERVER-SIDE READERS. Counts are `grep -o ... | wc -l` on the matched text, never `grep -c` on a stream that is one
# line: a count that cannot tell 0 from 1 makes every row that uses it unable to fail.
srv() { sudo -u qa git -C "$REPO" "$@" 2>/dev/null; }
cached_names() { srv diff --cached --name-only | tr -d '\r' | grep -o '^[^[:space:]]\+' | sort -u; }
cached_has() { srv diff --cached --name-only | grep -o -- "$1" | wc -l; }
exists() { sudo -u qa test -f "$REPO/$1" && echo 1 || echo 0; }
work_has() { sudo -u qa cat "$REPO/$1" 2>/dev/null | grep -o -- "$2" | wc -l; }

# THE FIXTURE. One committed clean file (the control), one new file to stage, one new file to discard. A fresh repo so a
# leftover index from an earlier run cannot satisfy a row.
sudo -u qa bash -c "rm -rf $REPO && mkdir -p $REPO && cd $REPO && git init -q . && git config user.email qa@example.com && git config user.name qa && printf 'clean one\nclean two\n' > clean.txt && git add clean.txt && git commit -qm init && printf 'new one\nnew two\nnew three\n' > newfile.txt && printf 'doomed one\ndoomed two\n' > doomed.txt" || true
FIX=$(exists newfile.txt)$(exists doomed.txt)$(srv ls-files | grep -o 'clean.txt' | wc -l)
res FIXTURE "the fixture is a repo with a committed file, a new file and a second new file" \
  $([ "$FIX" = 111 ] && echo 1 || echo 0) \
  "newfile.txt on disk=$(exists newfile.txt), doomed.txt on disk=$(exists doomed.txt), clean.txt tracked=$(srv ls-files | grep -o 'clean.txt' | wc -l)"

# Landscape, the same phone the screenshot tests use, no soft keyboard over the frames.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2

# The app's key, authorized on the throwaway sshd, and the shell the remote git commands ride on.
fresh clear; sshkey_authorize; PUB="$SSHKEY_PUB"
res R11A-NEW-KEY "the app generated an ssh key for the test server" $([ -n "$PUB" ] && echo 1 || echo 0) "pub key present: $([ -n "$PUB" ] && echo yes || echo no)"
markl; palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
SSHOK=0; logwait_new "KeyPort : ssh: shell open" 30 || SSHOK=1
res R11A-NEW-SSH "ssh to the test server opens a shell (prerequisite: every git command here runs over it)" $([ "$SSHOK" = 0 ] && echo 1 || echo 0) "shell open in logcat: $([ "$SSHOK" = 0 ] && echo yes || echo no)"
line exit; sleep 2
palcmd "Terminal: Close Terminal"; sleep 2

# Open a file from the server through the app's own browser, so the remote working folder is the fixture repo.
CDONE=0
openfile() { # name
  palcmd "Remote: Browse Server Files (SFTP)"; sleep 3
  if [ "$CDONE" != 1 ]; then txt "r11a-new"; sleep 1; key enter; sleep 5; CDONE=1; fi
  txt "$1"; sleep 2; key enter; sleep 7
}

# ---- R11A-NEW-STAGE: open the new file, open its diff pane, Enter on the block, and the INDEX must hold the file.
openfile newfile.txt
if S=$(rowdump R11A-NEW-STAGE opened "the new file opened in the editor"); then
  palcmd "Git: Diff View (working tree vs HEAD)"; sleep 4
  if P=$(rowdump R11A-NEW-STAGE pane "the diff pane for the new file"); then
    key n; sleep 1
    key enter; sleep 5
    key esc; sleep 2
    N=$(cached_has newfile.txt)
    res R11A-NEW-STAGE "Enter on a new file's block stages it into the index" \
      $([ "$N" -ge 1 ] && echo 1 || echo 0) \
      "git diff --cached --name-only lists newfile.txt x$N (0 is the red this row removes: without the intent-to-add step the block list is empty and the press answers 'no unstaged hunk'); pane dump carried the hunk route: $(printf '%s\n' "$P" | grep -c 'stage a hunk' || true); opened.xml pane.xml"
  fi
fi

# ---- R11A-NEW-REOPEN: the pane opens on the same file again and the remaining work still stages, which a half-added
# ---- index would refuse. The file must also still be on disk with its own bytes.
openfile newfile.txt
if P=$(rowdump R11A-NEW-REOPEN reopen "the diff pane for the new file, opened again"); then
  key n; sleep 1
  key enter; sleep 5
  key esc; sleep 2
  N=$(cached_has newfile.txt); W=$(work_has newfile.txt 'new three')
  res R11A-NEW-REOPEN "the pane opens again on the new file and the file is intact" \
    $([ "$N" -ge 1 ] && [ "$W" -ge 1 ] && echo 1 || echo 0) \
      "after the second pane and Enter: git diff --cached still lists newfile.txt x$N; the file on disk still has 'new three' x$W; a half-added index would refuse the second stage or lose the file; reopen.xml"
fi

# ---- R11A-NEW-DISCARD: a discard on a new file DELETES it, so one press must only arm and must name the file. The
# ---- second press removes it, and the file is then gone from the server.
openfile doomed.txt
if P=$(rowdump R11A-NEW-DISCARD opened "the second new file in the editor"); then
  palcmd "Git: Diff View (working tree vs HEAD)"; sleep 4
  if Q=$(rowdump R11A-NEW-DISCARD pane "the diff pane for the file to discard"); then
    key n; sleep 1
    key d; sleep 2
    if A=$(rowdump R11A-NEW-DISCARD armed "the pane after one D"); then
      STILL=$(exists doomed.txt); NAMED=$(printf '%s\n' "$A" | grep -o 'DELETES' | wc -l)
      key d; sleep 5
      key esc; sleep 2
      GONE=$([ "$(exists doomed.txt)" = 0 ] && echo 1 || echo 0)
      res R11A-NEW-DISCARD "one D arms a delete that names the file, the second deletes it" \
        $([ "$STILL" = 1 ] && [ "$NAMED" -ge 1 ] && [ "$GONE" = 1 ] && echo 1 || echo 0) \
        "after one D the file is still on the server=$STILL and the footer named it x$NAMED; after the second D it is gone=$GONE; armed.xml"
    fi
  fi
fi

# ---- R11A-NEW-CTL: the control. The same Enter on a committed file with no changes must still answer "no unstaged
# ---- hunk" and must not put anything in the index - so no row here can pass on "Enter stages whatever is under the view".
openfile clean.txt
if P=$(rowdump R11A-NEW-CTL opened "the committed file with no changes"); then
  palcmd "Git: Diff View (working tree vs HEAD)"; sleep 4
  if Q=$(rowdump R11A-NEW-CTL pane "the diff pane for the unchanged file"); then
    key n; sleep 1
    key enter; sleep 4
    NOHUNK=$(printf '%s\n' "$Q" | grep -o 'no unstaged hunk' | wc -l)
    key esc; sleep 2
    N=$(cached_has clean.txt)
    res R11A-NEW-CTL "Enter on an unchanged file still says no unstaged hunk and stages nothing" \
      $([ "$NOHUNK" -ge 1 ] && [ "$N" -eq 0 ] && echo 1 || echo 0) \
      "the pane said 'no unstaged hunk' x$NOHUNK; git diff --cached lists clean.txt x$N (must be 0); a command that staged whatever was under the view would fail here; pane.xml"
  fi
fi

kill $LCPID 2>/dev/null

MISSING=0
for r in $ALL_ROWS; do
  grep -q "| $r |" "$OUT/results.md" || { echo "| $r | declared, never written | SKIP | the run ended before this row; see the rows above it |" >> "$OUT/results.md"; MISSING=$((MISSING+1)); row_window_close; }
done
written=$(grep -cE '^\| [^|]+ \| [^|]* \| (PASS|FAIL|MANUAL|SKIP) \|' "$OUT/results.md" || true)
{ echo; echo "Declared rows: $(echo $ALL_ROWS | wc -w) ($(echo $ROWS | wc -w) feature, $(echo $PROBE_ROWS | wc -w) harness); written: $written; skipped: $MISSING; invalid: $(grep -c '| INVALID |' "$OUT/results.md" || true)"; } >> "$OUT/results.md"
if grep -q '| INVALID |' "$OUT/results.md"; then
  { echo; echo "INVALID rows - the screen was never obtained, so these rows measured nothing (not a product failure):"
    grep '| INVALID |' "$OUT/results.md" | sed -E 's/^\| ([^ ]+) \|.*\| INVALID \| (.*) \|$/  \1 - \2/'; } >> "$OUT/results.md"
fi
cat "$OUT/results.md"

DUMPLOG=${DUMP_STATS:-$OUT/dump-stats.txt}
LAUNDER=0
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
echo "rows that must not have failed: $BAD; rows that measured nothing: $EMPTY"
[ "$BAD" = 0 ] || exit 1
[ "$EMPTY" = 0 ] || exit 2

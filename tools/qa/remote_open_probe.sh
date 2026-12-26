#!/usr/bin/env bash
# REMOTE OPEN PROBE: does the SFTP premise ENC-REMOTE stands on exist at all?
#
# WHY THIS EXISTS. ENC-REMOTE was written against a setup no run has ever demonstrated: that the runner's sshd answers the emulator
# at 10.0.2.2, that the app's remote quick open lists a file seeded on the runner, and that the app can open it. Run 49099944682's
# attempt never got there (it stopped at the cap), and a row whose setup has never run is a row that cannot be read. This probe proves
# the setup in three steps and stops. It cannot prove the premise that matters most - that a save goes back through the same URI -
# only the round trip can; the probe exists so the round trip, when it is written, is not unread for a setup reason nobody tested.
#
# THE REMOTE OPEN IS Alt+P, NOT Ctrl+P. MainActivity.kt:377 is Cmd("Remote: Quick Open File", "Alt+P") { openPalette(PalMode.RFILES) },
# and :2103/:2127 are the Alt branches that open RFILES. Ctrl+P opens PalMode.FILES, which lists LOCAL files, so a remote name typed
# into it lands nowhere. This probe uses Alt+P and nothing else for the remote side.
#
# A PROBE HAS NO VERDICTS. Each step is PASS when its witness holds and NO-SIGNAL when it does not, with the reason: a probe that
# reds a run for a missing premise is the defect it exists to prevent.
#
# Usage: remote_open_probe.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-remote-probe-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
. "$HERE/lib/provenance.inc.sh"
for _fn in dump row_flatten res stamp_provenance; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so a lib was not sourced" >&2; exit 3; }
done
stamp_provenance
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

CTRL=113; ALT=57; ENTER=66
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$HERE/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; escape) set -- 111 ;; back) set -- 4 ;; esac; adb shell input keyevent "$1"; }
alt() { adb shell input keycombination $ALT "$1"; }
# `ctrl` WAS CALLED AND NEVER DEFINED. REMOTE-LIST sent `ctrl p` to leave the terminal for the editor (MainActivity.kt:4521), the
# shell printed "command not found", the block carried on, and the dump showed the terminal because nothing had been pressed - which
# the row then reported as "the chord went to the terminal", a cause it had never established. Run 49114321897's REMOTE-LIST and
# REMOTE-OPEN are NO-SIGNAL for this reason, not for the app's.
# THE CHORD'S FINAL KEY IS A NAME, NOT A CODE. This file used to pass its argument straight to keycombination, so
# `ctrl p` sent Ctrl+P and `ctrl p` pressed NOTHING - the same helper speaking two contracts, one of them silent, which
# is what lib/screen.inc.sh's ctrl speaks instead: a name, resolved through the one map in lib/keycodes.inc.sh. The 40
# call sites in the thirteen files that did this were converted with a table showing each old code and its new name
# resolving to the same number. A name this map cannot resolve is a refusal that says so, never a no-op.
ctrl() {
  local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$k"
}
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
mark_log() { wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' '; }
grep_since() { tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 -E "$2" | tr -d '\r'; }

ROWS=(REMOTE-SSH REMOTE-LIST REMOTE-OPEN)
declare -A FEAT=(
 ['REMOTE-SSH']='the runner answers the emulator: the app opens a shell to qa@10.0.2.2 and its terminal reports the shell open - the premise every SFTP row stands on'
 ['REMOTE-LIST']='the file seeded on the runner is visible to the app own remote quick open (Alt+P, the RFILES palette)'
 ['REMOTE-OPEN']='the remote file opens in the editor and shows the tag this run seeded on the runner'
)
caption_selftest() {
  local r k bad=0
  for r in "${ROWS[@]}"; do [ -n "${FEAT[$r]:-}" ] || { printf 'FATAL: row %s has no caption of its own\n' "$r" >&2; bad=1; }; done
  for k in "${!FEAT[@]}"; do case " ${ROWS[*]} " in *" $k "*) ;; *) printf 'FATAL: caption %s belongs to no row\n' "$k" >&2; bad=1 ;; esac; done
  [ "$bad" = 0 ] || exit 3
}
caption_audit() {
  local r bad=0; : > "$OUT/caption-audit.txt"
  for r in "${ROWS[@]}"; do
    grep -F -- "| $r | ${FEAT[$r]} |" "$OUT/results.md" >/dev/null 2>&1 || { printf 'caption audit: row %s was not emitted with its own caption\n' "$r" >> "$OUT/caption-audit.txt"; bad=1; }
  done
  [ "$bad" = 0 ] && printf 'caption audit: every row was emitted with its own sentence\n' >> "$OUT/caption-audit.txt"
  return 0
}
caption_selftest
# THE SET A CELL MAY STAND ON. Without this the probe kept the old token rule, and run 49109478633's REMOTE-LIST redded on the remote
# path its own evidence names - the fact the row reports, not an output this run failed to write.
ROW_OUTPUTS="results.md paths.txt stop.txt keyport_ssh.xml remote-pal.xml remote-pal-typed.xml remote-open.xml"
STAGE=0
PROBE_WHY=""
probe() { local name=$1 i=0
  PROBE_WHY=""
  while [ "$i" -lt 3 ]; do i=$((i+1)); if _fresh_dump "$name"; then return 0; fi; PROBE_WHY="${_FRESH_DUMP_WHY:-no reason recorded}"; sleep 1; done
  return 1; }
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
control_tap() { local name=$1 label=$2 xy
  probe "$name" || return 2
  xy=$(python3 - "$OUT/$name.xml" "$label" <<'PYC'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = (re.search(' text="([^"]*)"', n) or [None, ''])[1]
    d = (re.search('content-desc="([^"]*)"', n) or [None, ''])[1]
    if sys.argv[2] not in (t, d):
        continue
    b = (re.search('bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n) or None)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    print('%d %d' % ((x1 + x2) // 2, (y1 + y2) // 2)); raise SystemExit(0)
raise SystemExit(1)
PYC
)
  [ -n "$xy" ] || return 1
  adb shell input tap $xy; sleep 1.5; return 0
}
skipaf() { probe af 2>/dev/null || return 0; xml_has af 'Allow all files access' || return 0
  if control_tap afn 'NOT NOW'; then sleep 2; else adb shell input keyevent 4; sleep 2; fi
  probe af2 2>/dev/null || return 0
  xml_has af2 'Allow all files access' && { SKIPAF_WHY="the all-files dialog is still up after NOT NOW and Back"; return 1; }
  return 0; }
buffer_has() { # dump name, string
  python3 - "$OUT/$1.xml" "$2" <<'PYB'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer('<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    for attr in (' text="', 'content-desc="'):
        i = n.find(attr)
        if i < 0:
            continue
        j = n.find('"', i + len(attr))
        if j > i and sys.argv[2] in n[i + len(attr):j]:
            raise SystemExit(0)
raise SystemExit(1)
PYB
}
# WHAT THE TERMINAL IS SHOWING, for the timeout case: the terminal pane publishes its visible region in content-desc (TerminalPane),
# so a connect that never opens a shell can say whether it waited on a host-key question, a password, or nothing at all.
terminal_text() { # dump name : the longest content-desc on the screen
  python3 - "$OUT/$1.xml" <<'PYT'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"\x27]|\"[^\"]*\"|\x27[^\x27]*\x27)*>"
best = ''
for m in re.finditer(NODE, x):
    d = re.search('content-desc="([^"]*)"', m.group(0))
    if not d:
        continue
    v = html.unescape(d.group(1))
    # AN EXCLUSION TEST, NOT AN INCLUSION ONE. An inclusion test ('shell', '$', '#') excludes exactly the states this reader exists to
    # diagnose: a stalled connect shows "The authenticity of host ... can't be established ... (yes/no)?", "qa@10.0.2.2's password:"
    # or "Permission denied (publickey,password)", and none of those carries any of those characters. So the two known non-terminal
    # long descriptions on these screens are excluded by name - a tab's "Close tab ..." label and the status line, which carries
    # " Ln " and "Col " - and the longest of what remains is the pane.
    if v.startswith('Close tab '):
        continue
    if (' Ln ' in v) and ('Col ' in v):
        continue
    if v == 'Code editor':
        continue
    if len(v) > len(best):
        best = v
print(best[:400] if best else '(no terminal text on this screen)')
PYT
}
# A PROBE ROW: PASS when the witness holds, NO-SIGNAL with the reason when it does not. Never FAIL.
prow() { # id, ok(1/0), evidence
  if [ "$2" = 1 ]; then res "$1" "${FEAT[$1]}" 1 "$3"; else resn "$1" "${FEAT[$1]}" "$3"; fi
}
resn() { local r=MANUAL
  if adb get-state >/dev/null 2>&1; then alive || r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this resn is a local
  # copy and never called it; the row keeps its reason and gains the names it could not stand on, so the cell says
  # which file and why the verdict changed.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }

run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; exit_trap_add 'kill "$LOGPID" 2>/dev/null || true; caption_audit'   # appended: a plain trap here would take the exit chain out of the path
  anr_suppress "$OUT" setup || true
  local TAG; TAG=$(date -u +%H%M%S)
  local RF=/home/qa/crlf-$TAG.txt
  { printf 'tag=%s\nremote=%s\n' "$TAG" "$RF"; } > "$OUT/paths.txt"

  # ---- REMOTE-SSH: is there a server at the other end at all? --------------------------------------------
  STAGE=0
  if [ ! -d /home/qa ]; then
    frame "stopped-pre"
    for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the runner has no /home/qa, so the SFTP fixture this probe needs is not set up in this workflow"; done
    return 1
  fi
  printf '\xef\xbb\xbfalpha-%s\r\nbeta\r\ngamma\r\n' "$TAG" > "$OUT/remote-crlf.txt"
  sudo cp "$OUT/remote-crlf.txt" "$RF" 2>/dev/null && sudo chown qa:qa "$RF" 2>/dev/null || {
    frame "stopped-pre"
    for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the tagged fixture $RF could not be seeded on the runner (sudo cp failed)"; done
    return 1
  }
  local RSHA; RSHA=$(sudo sha256sum "$RF" 2>/dev/null | awk '{print $1}')
  { printf 'remote_sha=%s\n' "${RSHA:-unreadable}"; } >> "$OUT/paths.txt"
  fresh clear || { frame "stopped-pre"; for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: ${FRESH_FAILED:-cold start did not report a reason}"; done; return 1; }
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4
  skipaf || true
  # THE APP'S OWN PUBLIC KEY, FROM ITS OWN STORAGE. Run 49107999817's terminal showed the connect reaching the runner, the host key
  # pinned and then "Failed: Auth fail for methods 'publickey,password'" - the app's key was not in the runner's authorized_keys. It
  # does not have to be scraped off the screen: SshVault stores the public key as the plaintext pref "pub" in keyport_ssh.xml
  # (SshVault.kt:15,:32), and the build is app-debug so run-as can read it. A terminal first, so the identity exists, then the pref,
  # then the append.
  adb shell input keycombination $CTRL 59 68; sleep 2      # Ctrl+Shift+` : Terminal: New Terminal
  probe term-key || true
  type_text "key"; sleep 1; key enter; sleep 3
  probe key-cmd || true
  # THE KEY IS NOT THERE THE INSTANT `key` RETURNS: SshVault.kt:34 says generation is "Slow (several seconds): call off the main
  # thread" - RSA 3072 through JSch - and run 49110700312 read the pref while the terminal still said "No key yet, generating...",
  # so pubkey_found=no meant "not yet", not "unreachable". Five reads three seconds apart, and the attempt that succeeded is
  # recorded, so an absent key is a finding and a slow one is not.
  local PUBKEY="" PK_ATT=0 PK_OK=""
  while [ "$PK_ATT" -lt 5 ]; do
    PK_ATT=$((PK_ATT+1))
    adb shell run-as $PKG cat /data/data/$PKG/shared_prefs/keyport_ssh.xml > "$OUT/keyport_ssh.xml" 2>/dev/null
    PUBKEY=$(python3 - "$OUT/keyport_ssh.xml" <<'PYK'
import sys, re, html
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    raise SystemExit(0)
m = re.search(r'<string name="pub">([^<]*)</string>', x)
print(html.unescape(m.group(1)).strip() if m else '')
PYK
)
    [ -n "$PUBKEY" ] && { PK_OK=$PK_ATT; break; }
    sleep 3
  done
  { printf 'pubkey_found=%s\npubkey_attempt=%s\npubkey_head=%s\n' "$([ -n "$PUBKEY" ] && echo yes || echo no)" "${PK_OK:-none of 5}" "$(printf '%s' "$PUBKEY" | cut -c1-60)" >> "$OUT/paths.txt"; }
  if [ -n "$PUBKEY" ]; then
    sudo mkdir -p /home/qa/.ssh 2>/dev/null
    printf '%s\n' "$PUBKEY" | sudo tee -a /home/qa/.ssh/authorized_keys >/dev/null 2>&1 \
      && sudo chown -R qa:qa /home/qa/.ssh 2>/dev/null && sudo chmod 700 /home/qa/.ssh 2>/dev/null \
      && sudo chmod 600 /home/qa/.ssh/authorized_keys 2>/dev/null \
      && echo 'pubkey appended to /home/qa/.ssh/authorized_keys' >> "$OUT/paths.txt" \
      || echo 'pubkey append FAILED' >> "$OUT/paths.txt"
  fi
  local MKS; MKS=$(mark_log)
  adb shell input keycombination $CTRL 59 44; sleep 2      # Ctrl+Shift+P: the commands palette
  type_text "Terminal: SSH connect"; sleep 1; key enter; sleep 2
  type_text "qa@10.0.2.2"; sleep 1; key enter; sleep 10
  local SSH_LINE; SSH_LINE=$(grep_since "$MKS" 'ssh: shell open')
  { printf 'ssh_line=%s\n' "$(printf '%s' "$SSH_LINE" | cut -c1-160)"; } >> "$OUT/paths.txt"
  if [ -n "$SSH_LINE" ]; then
    prow REMOTE-SSH 1 "paths.txt (the app's terminal logged 'ssh: shell open' after connecting to qa@10.0.2.2: $(printf '%s' "$SSH_LINE" | cut -c1-120))"
  else
    local ANY; ANY=$(grep_since "$MKS" 'KeyPort : ssh')
    # THE TIMEOUT SAYS WHAT IT WAS WAITING FOR. A connect to the runner's own sshd should finish in a second or two, so ten seconds of
    # "connecting" is more likely a prompt than slowness - a host-key question or a password. The terminal's visible text goes into the
    # evidence so the next reader does not have to guess.
    probe ssh-window 2>/dev/null || true
    local TERM_TXT; TERM_TXT=$(terminal_text ssh-window 2>/dev/null | tr '\n' ' ')
    { printf 'ssh_window_terminal=%s\n' "$(printf '%s' "$TERM_TXT" | cut -c1-300)"; } >> "$OUT/paths.txt"
    prow REMOTE-SSH 0 "no 'ssh: shell open' line after the connect to qa@10.0.2.2; the window holds '$(printf '%s' "$ANY" | cut -c1-120)' and the terminal was showing '$(printf '%s' "$TERM_TXT" | cut -c1-200)' (paths.txt ssh-window.xml logcat-full.txt) - a precondition of every SFTP row, not a finding about a row"
    STAGE=1; prow REMOTE-LIST 0 "not run: the shell never opened, so the remote palette has nothing to list"
    STAGE=2; prow REMOTE-OPEN 0 "not run: the shell never opened, so there is no remote file to open"
    return 1
  fi

  # ---- REMOTE-LIST: does the app's own remote quick open see the seeded file? ----------------------------
  STAGE=1
  # THE TERMINAL OWNS THE KEYBOARD, AND Alt+P IS AN EDITOR CHORD. Run 49109478633 sent Alt+P while the terminal had focus: the screen
  # stayed the terminal, the filename was typed into the shell, and the row would have passed on the echo of its own keystrokes. The
  # app's own way out is Ctrl+P, which the terminal's key handler turns into a focus move to the editor (MainActivity.kt:4521).
  ctrl p; sleep 2
  probe editor-focus || { prow REMOTE-LIST 0 "no readable hierarchy after Ctrl+P left the terminal: $PROBE_WHY"; STAGE=2; prow REMOTE-OPEN 0 "not run: the editor never took focus"; return 1; }
  alt 44; sleep 3                                          # Alt+P: Remote: Quick Open File (PalMode.RFILES)
  probe remote-pal || { prow REMOTE-LIST 0 "no readable hierarchy after Alt+P: $PROBE_WHY"; STAGE=2; prow REMOTE-OPEN 0 "not run: the remote palette did not come up"; return 1; }
  frame remote-pal
  # THE PALETTE MUST BE UP, AND THE TERMINAL MUST BE GONE: a dump that still carries the terminal pane's header is a dump where the
  # chord never left the terminal, whatever text it holds.
  if buffer_has remote-pal "Terminal 1/1"; then
    prow REMOTE-LIST 0 "Alt+P did not open the remote palette: the dump still carries the terminal pane header 'Terminal 1/1', so the chord went to the terminal (remote-pal.xml)"
    STAGE=2; prow REMOTE-OPEN 0 "not run: the remote palette never came up"
    return 1
  fi
  type_text "crlf-$TAG.txt"; sleep 2
  probe remote-pal-typed || { prow REMOTE-LIST 0 "no readable hierarchy after typing the remote name: $PROBE_WHY"; STAGE=2; prow REMOTE-OPEN 0 "not run: the remote palette could not be read after the name"; return 1; }
  if buffer_has remote-pal-typed "Terminal 1/1"; then
    prow REMOTE-LIST 0 "the dump after typing the name is the terminal again ('Terminal 1/1'), so the palette closed and the name went into the shell (remote-pal-typed.xml)"
    STAGE=2; prow REMOTE-OPEN 0 "not run: the name was typed into the terminal, not a palette"
    return 1
  elif buffer_has remote-pal-typed "crlf-$TAG.txt"; then
    prow REMOTE-LIST 1 "remote-pal-typed.xml (the remote quick open lists crlf-$TAG.txt, the file seeded at $RF)"
  else
    prow REMOTE-LIST 0 "the remote quick open does not list crlf-$TAG.txt after the name was typed (remote-pal-typed.xml) - either the palette is not listing the runner's /home/qa or the connection is not the one the shell opened"
    STAGE=2; prow REMOTE-OPEN 0 "not run: the remote file was not listed"
    return 1
  fi

  # ---- REMOTE-OPEN: does it open, and does the buffer hold the seeded tag? -------------------------------
  STAGE=2
  key enter; sleep 5
  probe remote-open || { prow REMOTE-OPEN 0 "no readable hierarchy after opening the remote file: $PROBE_WHY"; return 1; }
  local TOK=no; buffer_has remote-open "alpha-$TAG" && TOK=yes
  local TABOK=no; tab_open remote-open "crlf-$TAG.txt" && TABOK=yes
  { printf 'remote_open_tag=%s\nremote_open_tab=%s\n' "$TOK" "$TABOK"; } >> "$OUT/paths.txt"
  if [ "$TOK" = yes ] && [ "$TABOK" = yes ]; then
    prow REMOTE-OPEN 1 "remote-open.xml paths.txt (the tab names crlf-$TAG.txt and the editor shows alpha-$TAG, so the remote file opened over the shell)"
  else
    prow REMOTE-OPEN 0 "the remote open left tag=$TOK tab=$TABOK (remote-open.xml paths.txt) - the file did not come back from the runner, so the round trip has no premise yet"
  fi
  return 0
}
run_flow
# A PROBE GATES NOTHING: it prints what it saw and exits 0 unless a lib was missing. A missing premise is a NO-SIGNAL row, not a red
# build - that is the whole reason this file exists rather than a fifth row inside bigfile_rows.sh.
PASSN=$(grep -c '| PASS |' "$OUT/results.md" || true)
NOSIGNN=$(grep -c '| NO-SIGNAL: ' "$OUT/results.md" || true)
echo "probe rows: $PASSN PASS, $NOSIGNN NO-SIGNAL"
exit 0

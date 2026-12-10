#!/usr/bin/env bash
# Run with qa-split.yml, script=r12_kotlin_rows.sh, a pinned APK, on its throwaway qa sshd.
# Absent-before -> live -> absent-after. The exact same two feature assertions run in all arms.
# Expected reds stay FAIL in their raw results. This driver succeeds only if both are genuine
# feature failures, with working SSH/SFTP/fixtures, and the live arm passes. No fake LSP server.
APK=$(realpath "$1"); ROOT=$(mkdir -p "${2:-kotlin-out}" && realpath "${2:-kotlin-out}")
PKG=app.keyport.ide
adb wait-for-device; adb root; adb wait-for-device
# The source starts logcat and defines helpers, then returns before its TS/Go setup.
R12_HELPERS_ONLY=1 source "$(dirname "$0")/r12_rows.sh" "$APK" "$ROOT/setup"
trap 'flush_rows; kill "$LCPID" 2>/dev/null || true; if [ -f /home/qa/.local/bin/kotlin-language-server.disabled ]; then sudo mv /home/qa/.local/bin/kotlin-language-server.disabled /home/qa/.local/bin/kotlin-language-server; fi' EXIT
adb install -r -t "$APK" > "$ROOT/install.log" 2>&1 || exit 2
for setting in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global "$setting" 0; done
# Pinned release and checksum: fwcd/kotlin-language-server 1.3.13/server.zip.
curl -fLsS --retry 2 https://github.com/fwcd/kotlin-language-server/releases/download/1.3.13/server.zip -o "$ROOT/server.zip" || exit 2
printf '%s  %s\n' 4fe7d71d087b307c7869036171bd9d8c6a4284cd7c25b89098b0a24eb2d9b6d2 "$ROOT/server.zip" | sha256sum -c - > "$ROOT/checksum.txt" || exit 2
sudo mkdir -p /home/qa/kls /home/qa/.local/bin
sudo unzip -oq "$ROOT/server.zip" -d /home/qa/kls
sudo chown -R qa:qa /home/qa/kls /home/qa/.local
sudo -u qa tee /home/qa/.local/bin/kotlin-language-server > /dev/null <<'WRAPPER'
#!/usr/bin/env bash
printf '%s pid=%s args=%s\n' "$(date -u +%FT%TZ)" "$$" "$*" >> /home/qa/kotlin-launches.log
# --kp-probe appends its line and stops. The counter's own control runs this, so an empty log can be read as "nothing
# ran" instead of "nobody ever wrote here". Every other argument set is the app's and starts the server as before.
[ "$1" = --kp-probe ] && exit 0
exec /home/qa/kls/server/bin/kotlin-language-server 2>>/home/qa/kotlin-stderr.log
WRAPPER
sudo chmod +x /home/qa/.local/bin/kotlin-language-server
sudo -u qa touch /home/qa/kotlin-launches.log /home/qa/kotlin-stderr.log
# No build tool or dependency download needed: cross-file source lookup and an unmistakable type error.
# Extra stdlib-resolution diagnostics are recorded, not mistaken for the planted diagnostic.
sudo -u qa sh -c 'printf "rootProject.name = \"r12-kotlin\"\n" > /home/qa/settings.gradle.kts'
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$ROOT/results.md"
ALL_OK=1
# How many times the server wrapper has run: the one fact that says whether a missing definition or diagnostic had a
# server behind it at all. The app maps source.kotlin to kotlin-language-server (RemoteLsp.kt:21), so in the live arm a
# counter that does not move means the app never started the server and the rows below never reached their subject.
launches() { wc -l < /home/qa/kotlin-launches.log 2>/dev/null || echo 0; }
# resn is resm under a second name (fling_probe.sh:43): same MANUAL column, evidence prefixed NO-SIGNAL. r12_rows.sh's
# helper set stops at res/resm, so this driver carries its own copy rather than borrowing a name that is not there.
resn() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | NO-SIGNAL: $4 |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; }
# A server that ran and died writes launches and leaves its reason on stderr (no JVM, wrong class file), which looks
# exactly like a product red from the row's side. Carry the last line with the verdict so the next run says which.
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0); }
logsince() { tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -o "$1" | tail -1; }
# AN ARM THAT STOPS EARLY STILL WROTE WHAT IT MEASURED. Every row goes to "$OUT/results.md" and only the end of the arm
# copied that file into the root ledger, so the stop paths (the F12 probe, the ssh key, the editor focus) left the root
# ledger holding its header and nothing else: run 48427528884 merged as "wrote no rows" while this arm had already written
# WELCOME-TAB, BOOT, RFILE-FOCUS and R12-KT-PRE into its own file. The EXIT trap flushes, so a stop path nobody remembered
# to patch still writes its rows, and FLUSHED keeps the normal end-of-arm copy from writing the same rows twice.
flush_rows() { # append this arm's rows to the root ledger, once
  [ "${FLUSHED:-0}" = 1 ] && return 0
  [ -n "${OUT:-}" ] && [ -s "$OUT/results.md" ] || return 0
  cat "$OUT/results.md" >> "$ROOT/results.md"; FLUSHED=1
}
status_line_text() { # $1 = dump name : the app's own status-line node, whole
  grep -o 'text="[^"]*Ln [0-9][0-9]*, Col [0-9][0-9]*[^"]*"' "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's/^text="//;s/"$//'
}
status_remote() { # $1 = dump name : 1 when the status line carries the app's remote marker, 0 when it does not, empty with no status line
  # THE APP MARKS A REMOTE TAB IN ITS OWN STATUS LINE. StatusLine.text appends "remote" when doc.remote != null
  # (PureLogic.kt:149; the compact form at :133), so the marker is the app's own statement that this tab is a server file,
  # and it is not the tab's name. A leg whose tab carries no marker never had a remote language server in scope, whatever
  # the tab is called.
  local t; t=$(status_line_text "$1"); [ -z "$t" ] && return 0
  printf '%s' "$t" | grep -q 'remote' && printf 1 || printf 0
}

tab_nodes() { # $1 = dump name, $2 = file name : how many TAB STRIP nodes close that file
  # THE STRIP IS THE ONLY THING THAT SAYS "A TAB". Its close button carries contentDescription "Close tab <name>"
  # (Chrome.kt:213), while a file-tree row carries the bare name, so a dump-wide grep for the name counts tree rows as
  # tabs - run 48443877210 reported source-tabs=1 for a file the app had not opened at all.
  grep -o 'content-desc="Close tab[^"]*"' "$OUT/$1.xml" 2>/dev/null | grep -c -- "$2" || true
}
kt_probe_tab() { # $1 = file name : fills KT_TAB, KT_STAT and KT_REM from a dump of the screen as it stands
  texts kt-tab > /dev/null 2>&1
  KT_TAB=$(tab_nodes kt-tab "$1"); KT_STAT=$(status_line_text kt-tab); KT_REM=$(status_remote kt-tab)
}
kt_open_fingerprint() { # what the open attempts' own log window says, quoted, so the row infers nothing
  # THE APP WRITES NO LINE FOR A REMOTE OPEN BEING ATTEMPTED OR REFUSED. openRemote (MainActivity.kt:3168) logs nothing:
  # a refused open leaves a toast carrying "Open failed: ..." and no tab, and a picker that never offered the file leaves
  # nothing at all. So there is no openRemote line to quote, and the row must not invent one. What the log does carry once
  # a document exists is the server's own state, and it separates the two failures this row cannot otherwise tell apart:
  #   a started line            - a document did reach a language server, so the open worked somewhere;
  #   a not-started line        - a document reached the mapping and the server was the failure, with its reason quoted;
  #   no KeyPortLsp line at all - nothing ever mapped, and beside a probe naming a local uri that is the fingerprint of an
  #                               active tab that is a local file rather than a remote document.
  local w stl nstl stn nstn st nst
  w=$(tail -n +$(( ${OPENMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null)
  # The LAST of each kind, by position in the window: a server that started and then failed to restart is a different
  # reading from one that never started, and the later line is the one that describes where the open ended up.
  stl=$(printf '%s\n' "$w" | grep -n 'server: [^|]*started in [0-9]* ms' | tail -1)
  nstl=$(printf '%s\n' "$w" | grep -nE 'server: [^|]*(not started|did not start|skipped, it failed)' | tail -1)
  stn=${stl%%:*}; nstn=${nstl%%:*}
  st=$(printf '%s' "${stl#*:}" | tr -s ' ' | cut -c1-150)
  nst=$(printf '%s' "${nstl#*:}" | tr -s ' ' | cut -c1-180)
  if [ -n "$stl" ] && { [ -z "$nstl" ] || [ "${stn:-0}" -gt "${nstn:-0}" ]; }; then
    printf 'the log carries a server start in this window (%s), so a document did reach a language server' "'$st'"
  elif [ -n "$nstl" ]; then
    printf 'the log carries the server refusing to start (%s), so a document reached the language mapping and the server was the failure, not the open' "'$nst'"
  elif printf '%s' "${PROBE:-}" | grep -q 'uri=file:///keyport/local/'; then
    printf 'no KeyPortLsp line at all in this window and the probe read %s, the fingerprint of an active tab that is a local file rather than a remote document' "'$(printf '%s' "${PROBE:-}" | cut -c1-140)'"
  else
    printf 'no KeyPortLsp line at all in this window and the probe read %s; the app writes no line for an open being attempted, so this row cannot say whether the open was refused or the file was never offered' "'$(printf '%s' "${PROBE:-}" | cut -c1-140)'"
  fi
}
kt_remote_open() { # $1 = file name : one more Ctrl+Shift+R open, recording what the picker itself listed
  # The chord is gated on focus == EDITOR (MainActivity.kt:1939), and a failed open can leave the picker or the palette in
  # front of it, so focus is re-established here rather than assumed from the previous attempt.
  key esc; sleep 1; tapup; ensure_editor_focus || return 1
  KT_PICKROWS=""; KT_PICKHIT=""
  cshift r; sleep 4
  texts kt-pick > /dev/null 2>&1
  shot kt-pick     # what the picker listed, for a person to read at a glance; the dump beside it carries the rows
  KT_PICKROWS=$(grep -oE 'text="[^"]*"' "$OUT/kt-pick.xml" 2>/dev/null | wc -l | tr -d ' ')
  KT_PICKHIT=$(grep -c -- "$1" "$OUT/kt-pick.xml" 2>/dev/null || true)
  txt "$1"; sleep 1; key down; key enter; sleep 8
  kt_probe_tab "$1"
  return 0
}
stderr_tail() { sudo -u qa sh -c 'tail -n 1 /home/qa/kotlin-stderr.log 2>/dev/null' | tr '\n' ' ' | tr -s ' ' | cut -c1-140; }
# Why a live leg's rows cannot reach their subject, or nothing when they can. Two ways: the counter itself is unproven,
# so an empty log says nothing either way, or the counter is proven and did not move, so the app never started a
# server. The absent arms get no reason here: there the missing server is the subject and a red stays a red.
no_server_why() { # $1 = what the row's subject needed from the server
  if [ "$mode" = live ] && [ "${CTL:-0}" != 1 ]; then
    echo "the launch counter is unproven in this leg (probe.txt: the wrapper's own line did not appear), so an empty launches log does not say the app skipped the server"
  elif [ "$mode" = live ] && [ "$LNOW" -le "$LAUNCH0" ] && [ "${APPCHECK:-unknown}" != KP_OK ]; then
    # The counter is proved to move, so a log that did not grow is about the app. It is only NO-SIGNAL when the app's
    # own check would have refused the server (app-check from probe.txt): then the leg never offered it one.
    echo "the app's own server check would refuse to start it (probe.txt: app-check=${APPCHECK:-unknown}), so this leg never offered the app a server and $1"
  fi
}
for mode in absent-before live absent-after; do
  kill "$LCPID" 2>/dev/null || true
  OUT="$ROOT/$mode"; mkdir -p "$OUT"; FLUSHED=0
  printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
  adb shell am force-stop "$PKG"
  # Clear process-owned diagnostics, document tabs, editor state and persisted sessions on every arm.
  adb shell pm clear "$PKG" > "$OUT/pm-clear.txt"
  sudo pkill -u qa -f 'org.javacs.kt.MainKt' || true
  launcher=/home/qa/.local/bin/kotlin-language-server
  if [ "$mode" = live ]; then sudo mv "$launcher.disabled" "$launcher"; else [ ! -f "$launcher" ] || sudo mv "$launcher" "$launcher.disabled"; fi
  PRESENT=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/.local/bin"; command -v kotlin-language-server || true')
  printf '%s\n' "mode=$mode command-v=$PRESENT" > "$OUT/server-state.txt"
  sudo pgrep -u qa -af 'org.javacs.kt.MainKt' >> "$OUT/server-state.txt" || true
  if { [ "$mode" = live ] && [ -z "$PRESENT" ]; } || { [ "$mode" != live ] && [ -n "$PRESENT" ]; }; then echo 'wrong server presence state' >> "$OUT/server-state.txt"; exit 2; fi
  sudo -u qa sh -c 'printf "fun kpR12Add(a: Int, b: Int): Int = a + b\n" > /home/qa/KpR12Target.kt
printf "fun main() {\n    val broken: Int = \"kp-r12-type-error\"\n    val total = kpR12Add(1, 2)\n    println(total)\n}\n" > /home/qa/KpR12Main.kt'
  cp /home/qa/KpR12{Main,Target}.kt "$OUT/"
  # The counter's control. Run 48363730508 returned a 0-byte launches log from all three arms, and nothing in the tree
  # could say whether that meant the app never started a server or that nothing was ever written to the file, so the
  # log is not evidence until it is proved to move. This runs the wrapper by hand in the same login shell and with the
  # same PATH entry the app's own check uses (RemoteLsp.kt:34 puts $HOME/.local/bin on the PATH of its bash -lc) and
  # expects exactly one line. A counter that cannot move makes the two feature rows NO-SIGNAL, never FAIL.
  CTL=0; APPCHECK=unknown
  if [ "$mode" = live ]; then
    PBEFORE=$(launches)
    sudo -u qa bash -lc 'export PATH="$PATH:$HOME/.local/bin"; kotlin-language-server --kp-probe' > "$OUT/probe.txt" 2>&1
    PAFTER=$(launches)
    # The app refuses to start a server unless its own check prints KP_OK (MainActivity.ensureRemoteLsp ->
    # RemoteLangs.checkCommand, RemoteLsp.kt:40), and that check is a login shell with the same PATH entry this probe
    # used. Running it here is what lets a later "no launch" say whether the app had a server to start at all, instead
    # of leaving a product red and a broken fixture looking identical in the ledger.
    APPCHECK=$(sudo -u qa bash -lc 'export PATH="$PATH:$HOME/go/bin:$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/.cargo/bin:/usr/local/go/bin:/usr/local/bin"; command -v '"'"'kotlin-language-server'"'"' >/dev/null 2>&1 && echo KP_OK || echo KP_MISSING' 2>/dev/null | tail -1)
    printf 'probe launches-before=%s launches-after=%s app-check=%s\n' "$PBEFORE" "$PAFTER" "$APPCHECK" >> "$OUT/probe.txt"
    # The app was force-stopped and cleared two lines above: that is this control's own setup, not a reason to red it.
    APP_DOWN_OK=1
    if [ "$PAFTER" -eq $((PBEFORE + 1)) ]; then
      CTL=1
      res R12-KT-CTL 'the launch counter moves when the wrapper is run' 1 "wrapper --kp-probe appended exactly one line ($PBEFORE->$PAFTER) with the app stopped, and the app's own check prints $APPCHECK; see probe.txt"
    else
      res R12-KT-CTL 'the launch counter moves when the wrapper is run' 0 "wrapper --kp-probe did not append exactly one line ($PBEFORE->$PAFTER; app-check=$APPCHECK; probe.txt: $(head -c 120 "$OUT/probe.txt" | tr '\n' ' ')): the counter cannot tell an app that never launched from a log nothing writes to"
    fi
    APP_DOWN_OK=0
  fi
  LAUNCH0=$(wc -l < /home/qa/kotlin-launches.log)
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
  fresh
  # THE CHORD HAS TO BE SHOWN TO ARRIVE BEFORE ITS ARRIVAL IS JUDGED. F12 is handled in dispatchKeyEvent only while
  # focus == EDITOR (MainActivity.kt:1922-1924), and this row proved focus with a DPAD press - a different key. The app
  # logs dpad keys, so that read says keys reach the activity; it does not say F12 does. A local untitled tab answers the
  # F12 question with the same key: hasLspFor is false for it, so a delivered F12 logs op=def result=unsupported
  # (lspPython:3573) whether or not a server exists anywhere. Run 48420762950 logged no op= line at all in any arm, and
  # this press is what separates "the chord never arrived" from "the app had no document in hand".
  markl
  ctrl n; sleep 2; adb shell input tap 400 600; sleep 1; PFOC=$(dpadfocus)
  adb shell input keyevent 142; sleep 4
  PROBE=$(logsince 'op=def result=[^|]*' | cut -c1-160)
  # WHAT THE WINDOW HELD, NOT ONLY WHAT IT LACKED. The stop path used to keep none of its readings: the merged ledger
  # dropped the arm's rows (flush_rows) and the console line named the focus and nothing about the log, so "the chord
  # never arrived" and "the chord arrived and the branch stayed silent" could not be told apart from what survived. The
  # window since markl holds the dpad line (keys reach the activity), whatever the app logged for the key, and the screen
  # after it; all of it goes into the console line and into files under this arm's directory.
  PROBWIN=$(tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -c . || true)
  PROBLSP=$(tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'KeyPortLsp' || true)
  PROBETAIL=$(tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep . | tail -2 | tr '\n' '|' | cut -c1-220)
  tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" > "$OUT/f12-probe-window.txt" 2>/dev/null || true
  shot f12-probe; texts f12-probe > /dev/null
  PROBESCR=$(grep -oE 'text="[^"]*"' "$OUT/f12-probe.xml" 2>/dev/null | wc -l | tr -d ' ')
  ctrl w; sleep 1
  if [ -z "$PROBE" ]; then
    printf 'R12-KT-PRE window: focus=%s from the dpad line, %s logcat line(s) since the mark of which %s carry KeyPortLsp, last: %s; f12-probe.png carries %s text node(s); op=def line: none\n' "${PFOC:-none}" "${PROBWIN:-?}" "${PROBLSP:-?}" "${PROBETAIL:-none}" "${PROBESCR:-?}"
    resn R12-KT-PRE 'SSH and SFTP fixture open, target tab absent at start' 0 "the F12 chord never reached the app's F12 branch on a local tab (focus=${PFOC:-none} from the app's dpad-key line, no op=def line within 4 s of the key); the window since the mark held ${PROBWIN:-?} logcat line(s), ${PROBLSP:-?} of them KeyPortLsp, last '${PROBETAIL:-none}'; the screen after the key is f12-probe.png (${PROBESCR:-?} text nodes) and the window is f12-probe-window.txt, both under this arm's directory, so this arm cannot say what the feature does with a remote document and stops here"
    exit 2
  fi
  sshkey_authorize; PUB="$SSHKEY_PUB"   # key generated, authorized and read back by lib/sshkey.inc.sh
  if [ -z "$PUB" ]; then res R12-KT-PRE 'SSH key generated' 0 "${SSHKEY_WHY:-missing app key}"; exit 2; fi
  palcmd "Terminal: SSH connect"; txt 'qa@10.0.2.2'; key enter
  if ! logwait 'ssh: shell open' 40; then res R12-KT-PRE 'SSH shell open' 0 'SSH setup failed, not a negative control'; exit 2; fi
  line exit; sleep 2
  # v4: fresh() cannot help here, and v3's fresh() was the wrong fix for a structural reason. restoreSession
  # (MainActivity.kt:4493) only restores a tab saved in prefs "open", and after the SSH prereq the session held a
  # terminal and no file tab, so nothing restores, focus lands TERMINAL again and the gated chord is swallowed.
  # rfile() now bootstraps the tab with the ungated Ctrl+N, taps the editor's own bounds, proves focus from the
  # app's dpad-key line, and returns nonzero with a FAIL row instead of pressing into a leg that cannot work.
  OPENMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
  if ! rfile KpR12Main.kt; then
    res R12-KT-PRE 'SSH and SFTP fixture open, target tab absent at start' 0 "editor focus unproven before Ctrl+Shift+R (focus=${FOCUS_SEEN:-none}); source-tabs=0; the chord cannot route without focus == EDITOR"
    exit 2
  fi
  # THE OPEN IS PROVEN AND RETRIED ONCE BEFORE ANY F12 ROW READS THE DOCUMENT. Run 48443877210 pressed F12 on a tab whose
  # status line carried no remote marker and whose file was not on the server at all - the open had not happened - and the
  # leg only found out two rows later. So: read the strip and the status line straight after the open, and if the marker is
  # absent, open once more while recording what the picker itself listed. What the second attempt saw goes into the row, so
  # a leg that cannot open the remote document says so with the picker's own evidence instead of judging a local tab.
  kt_probe_tab KpR12Main.kt
  KT1="attempt 1: source tab nodes ${KT_TAB:-?}, status '${KT_STAT:-no status line}', remote marker ${KT_REM:-?}"
  if [ "${KT_REM:-0}" != 1 ]; then
    shot kt-open1-screen     # the screen the first attempt left behind, before anything else is pressed
    kt_remote_open KpR12Main.kt || true
    KT1="$KT1; attempt 2: source tab nodes ${KT_TAB:-?}, status '${KT_STAT:-no status line}', remote marker ${KT_REM:-?}, picker rows ${KT_PICKROWS:-?} with the name listed ${KT_PICKHIT:-?} time(s) (kt-pick.png kt-pick.xml), and the screen the first attempt left is kt-open1-screen.png"
  fi
  # FOCUS BEFORE THE CHORD. A chord that the focused surface swallowed is not a product red, and the dump cannot show
  # focus (editorFocus/terminalFocus are keybinding when-contexts, MainActivity.kt:494): the app logs every dpad key with
  # focus=$focus (MainActivity.kt:1812), so one dpad read answers it. That read moves the caret one line, so the caret is
  # put back on the call site before F12 fires.
  FCHORD=$(dpadfocus)
  if [ "$FCHORD" != EDITOR ]; then tapup; FCHORD=$(dpadfocus); fi
  tapup; goto 3; rights 18
  texts source-before > "$OUT/source-text.txt"
  SRC=$(tab_nodes source-before KpR12Main.kt)
  TARGET0=$(tab_nodes source-before KpR12Target.kt)
  REMOTE=$(status_remote source-before); STAT=$(status_line_text source-before)
  if [ "$REMOTE" != 1 ]; then
    # THE TAB HAS TO BE A REMOTE DOCUMENT, AND THE APP SAYS SO ITSELF. hasLspFor (MainActivity.kt) needs doc.remote != null
    # for anything but Python, so a tab the app did not open as a server file cannot reach a remote server however the
    # F12 rows are read - and the status line's own "remote" marker is the app's statement of it.
    KTFP=$(kt_open_fingerprint)
    resn R12-KT-PRE 'SSH and SFTP fixture open, target tab absent at start' 0 "the leg could not open KpR12Main.kt as a remote document: $KT1; $KTFP; the app's own status line reads '${STAT:-no status line}' and carries no remote marker, so no remote language server was ever in scope and the F12 rows below would be judging a local tab; source-tabs=$SRC target-tabs=$TARGET0; the F12 probe on a local tab logged '$PROBE'"
    exit 2
  fi
  res R12-KT-PRE 'SSH and SFTP fixture open, target tab absent at start' "$([ "$SRC" -ge 1 ] && [ "$TARGET0" = 0 ] && echo 1 || echo 0)" "$KT1; source-tabs=$SRC target-tabs=$TARGET0; status line '${STAT}' carries the remote marker ($REMOTE); the F12 probe on a local tab logged '$PROBE'; pm-clear.txt; server-state.txt"
  [ "$SRC" -ge 1 ] && [ "$TARGET0" = 0 ] || exit 2
  # Same F12 assertion as TS: another remote file must open at its exact definition line.
  adb shell input keyevent 142
  adb shell dumpsys window windows > "$OUT/definition-windows.txt"
  DEF=0; DL=''; DH=0
  for i in $(seq 1 18); do
    texts definition > /dev/null
    DH=$(grep -cE 'text="(● )?KpR12Target\.kt"' "$OUT/definition.xml" || true)
    DL=$(grep -oE 'Ln [0-9]+, Col [0-9]+' "$OUT/definition.xml" | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/')
    if [ "$DH" -ge 1 ] && [ "$DL" = 1 ]; then DEF=1; break; fi
    sleep 2
  done
  shot definition
  # THE APP'S OWN OUTCOME LINE NAMES THE CAUSE, so this row stops inferring one. lspPython logs a line per feature attempt
  # (MainActivity.lspSay:3593 -> LspOutcome.line, TAG KeyPortLsp, debug builds): result=unsupported when the document is not
  # offered a language server (lspPython:3573), result=nostart when no client could be made (3577), result=empty when the
  # server answered with no location (lspDefinition:3616), result=error on an exception (3580). An unchanged launch counter
  # alone said only that startCommand never ran, which is equally true of a refusal three functions earlier and of a chord
  # that never arrived: run 48389034961 left the fix owner guessing which of those it was, and the KP_OK gate at
  # ensureRemoteLsp:3379 toasts when explicit, so it is not the silent path it was named as.
  AOUT=$(grep -o 'op=def result=[^|]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | cut -c1-200)
  AOUTS="app: ${AOUT:-no op=def line in logcat}"
  LNOW=$(launches); WHY=$(no_server_why 'F12 had no server to ask')
  if [ -n "$WHY" ]; then
    resn R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "$WHY"
  elif [ "$DEF" = 1 ]; then
    res R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 1 "target-tabs=$DH line=$DL; launches $LAUNCH0->$LNOW; $AOUTS; definition returned"
  elif [ -z "$AOUT" ] && [ "$FCHORD" != EDITOR ]; then
    # The chord may never have reached the feature: no outcome line plus no editor focus is the row's own gap.
    resn R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "the app logged no op=def outcome and the editor did not hold focus before the chord (focus=$FCHORD), so the chord may never have reached the feature and this row cannot say what the product does with it; target-tabs=$DH line=${DL:-none}; launches $LAUNCH0->$LNOW (counter $PBEFORE->$PAFTER, app-check ${APPCHECK:-unknown})"
  elif [ -z "$AOUT" ]; then
    # Focus was proven EDITOR, so the chord reached the app and the feature answered with nothing at all: F12's handler
    # returns silently when there is no active doc or no editor (MainActivity.lspPython:3567-3568), with no log line and
    # no note. Run 48389034961's live-arm logcat holds one KeyPortLsp line, "channel=ready", and no op= line at all.
    res R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "No definition returned, and no op=def line followed the chord: a document the app does not offer a server logs result=unsupported (lspPython:3573), so an empty log means the chord did not reach the F12 branch in this state rather than the feature answering with nothing - the same key on a local tab logged '$PROBE', and the tab's own status line carries the remote marker ($REMOTE, '${STAT}'); launches $LAUNCH0->$LNOW; target-tabs=$DH line=${DL:-none}"
  else
    case "$AOUT" in
      *result=unsupported*) res R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "No definition returned: the app refused the feature for this document ($AOUT), so F12 never asked a server for a location (MainActivity.lspPython:3573); launches $LAUNCH0->$LNOW; target-tabs=$DH" ;;
      *result=nostart*)     res R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "No definition returned: the app asked for a client and got none ($AOUT; the toast names the reason, MainActivity.lspPython:3577); launches $LAUNCH0->$LNOW; target-tabs=$DH" ;;
      *result=empty*)       res R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "No definition returned: the server answered with no location ($AOUT); launches $LAUNCH0->$LNOW; target-tabs=$DH" ;;
      *result=error*)       res R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "No definition returned: the feature threw ($AOUT); launches $LAUNCH0->$LNOW; target-tabs=$DH" ;;
      *)                    resn R12-KT-DEF 'F12 opens KpR12Target.kt at line 1' 0 "the app reports '$AOUT' yet no target tab is on screen, so this row's own reading is wrong and it cannot judge the feature; target-tabs=$DH line=${DL:-none}" ;;
    esac
  fi
  # Return to source if F12 succeeded so diagnostics are tested on the broken file, not target.
  if [ "$DEF" = 1 ]; then ctrl w; sleep 2; fi
  DIAG=0
  for i in $(seq 1 15); do
    cshift m; sleep 2; texts problems > /dev/null
    if python3 "$(dirname "$0")/r12_kotlin_assert.py" diagnostic "$OUT/problems.xml"; then DIAG=1; break; fi
    key esc; sleep 2
  done
  shot problems
  # Diagnostics are pushed by the server and log nothing of their own, so this row's cause is the same leg's op=def line:
  # when the app refused the feature there, no server existed to publish a diagnostic into Problems.
  LNOW=$(launches); WHY=$(no_server_why 'Problems had no server to report from')
  if [ -n "$WHY" ]; then
    resn R12-KT-DIAG 'Kotlin line-2 type mismatch in Problems' 0 "$WHY"
  elif [ "$DIAG" = 1 ]; then
    res R12-KT-DIAG 'Kotlin line-2 type mismatch in Problems' 1 "launches $LAUNCH0->$LNOW; $AOUTS; diagnostic returned: Type mismatch at line 2"
  elif [ -z "$AOUT" ] && [ "$FCHORD" != EDITOR ]; then
    resn R12-KT-DIAG 'Kotlin line-2 type mismatch in Problems' 0 "the app logged no op=def outcome and the editor did not hold focus before the chord (focus=$FCHORD), so the feature may never have been reached and this row cannot say what Problems would hold; launches $LAUNCH0->$LNOW (counter $PBEFORE->$PAFTER, app-check ${APPCHECK:-unknown})"
  elif [ -z "$AOUT" ]; then
    res R12-KT-DIAG 'Kotlin line-2 type mismatch in Problems' 0 "No Kotlin diagnostic returned: line-2 type mismatch absent, and no op=def line followed the chord although the editor held focus - a document without a server logs result=unsupported, so an empty log means the chord did not reach the F12 branch in this state (the same key on a local tab logged '$PROBE'); the tab's status line carries the remote marker ($REMOTE); launches $LAUNCH0->$LNOW"
  else
    res R12-KT-DIAG 'Kotlin line-2 type mismatch in Problems' 0 "No Kotlin diagnostic returned: line-2 type mismatch absent, and the same leg's own line says why there was no server to publish it ($AOUT); launches $LAUNCH0->$LNOW"
  fi
  LAUNCH1=$(wc -l < /home/qa/kotlin-launches.log)
  cp /home/qa/kotlin-launches.log /home/qa/kotlin-stderr.log "$OUT/"
  printf 'launches-before=%s launches-after=%s\n' "$LAUNCH0" "$LAUNCH1" >> "$OUT/server-state.txt"
  # Preserve missing-server toast as an observation only. It is NOT either feature assertion.
  grep -iE 'not installed on the server|Language server failed to start|kotlin-language-server|No definition found' "$OUT/logcat-full.txt" > "$OUT/missing-server-observation.txt" || true
  python3 "$(dirname "$0")/r12_kotlin_assert.py" arm "$mode" "$OUT/results.md" "$LAUNCH0" "$LAUNCH1" "${APPCHECK:-unknown}" > "$OUT/control-verdict.txt" || ALL_OK=0
  kill "$LCPID" 2>/dev/null || true
  flush_rows
done
[ "$ALL_OK" = 1 ]

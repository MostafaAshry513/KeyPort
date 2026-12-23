#!/usr/bin/env bash
# sshkey.inc.sh - the one copy of "make the app's ssh key real on the test server".
#
# WHY THIS EXISTS
#   Every script with a remote row carried its own copy of the same four lines: run the palette command that makes
#   the app generate its key, read the key out of shared_prefs/keyport_ssh.xml, write it to "$GITCMD_HOME"/.ssh/authorized_keys,
#   connect. Eight of those copies wrote the file without asking whether the read came back empty, so a key that was
#   never generated wrote an EMPTY authorized_keys, the server refused the app's handshake, and the row blamed the
#   feature. Run 48359423868 is the shape of it: debug_rows.sh's DBG0 failed for a server that never had a key, the
#   terminal showed the app's own "Server rejected the key. Run 'key' and add it to authorized_keys." and the fixture
#   script "$GITCMD_HOME"/dbg.py was never reached (dbgopen.xml: the Welcome tab only, 'Ln 1, Col 1'). The same run's
#   dbg-key frame shows a local BusyBox prompt and no key at all: the palette selection never reached showSshKey().
#   One copy, one guard, one read-back, and a reason the row can print.
#
# CONTRACT
#   sshkey_pub                 prints the app's public key; empty when the app has none.
#   sshkey_authorize           0 when the key is present, written to the qa login's authorized_keys AND read back out
#                              of that file as qa; 1 otherwise. Always sets SSHKEY_PUB, SSHKEY_WHY, SSHKEY_ROUTE.
#   sshkey_sshd_authline       sets SSHKEY_AUTHLINE from the runner sshd's own log (/tmp/sshd.log: qa-multi.yml starts
#                              sshd with -E /tmp/sshd.log -o LogLevel=VERBOSE, so 'Accepted publickey for qa' is the
#                              proof the setup landed and 'Failed publickey' / 'Authentication refused' names the fault).
#
# A caller that ignores the return value still has SSHKEY_WHY to put in its row, and a row that cannot prove the key
# landed is NO-SIGNAL (resn), never a FAIL on the feature and never a PASS.
#
# REQUIRES: $OUT (an existing directory, for the sshd log copy) and $PKG. Uses ${ADB:-adb}. The terminal route below
# is the app's own instruction to the user - run 'key' - and it needs no dump: Ctrl+J focuses the terminal (F06-FOCUS
# asserts that, and run_f01_f22.sh and restore_enc_rows.sh already type 'key' this way).

# THE PANEL HELPERS ARE THIS FILE'S, AND IT CALLED THEM WITHOUT THE FILE THAT DEFINES THEM. ensure_hidden and
# ensure_panel live in lib/panel.inc.sh; this library called both at lines 66 and 74 and sourced nothing, so on a device
# the authorise step died at "ensure_hidden: command not found" and never left the panel in the state it wanted. That is
# the same missing-edge defect as row_cells calling crashed() without anr.inc.sh, in the file that authorises the key.
. "$(dirname "${BASH_SOURCE[0]}")/panel.inc.sh"   # ensure_hidden()/ensure_panel()

_SSHKEY_K_CTRL=113; _SSHKEY_K_SHIFT=59; _SSHKEY_K_P=44; _SSHKEY_K_J=38; _SSHKEY_K_GRAVE=68; _SSHKEY_K_ENTER=66

_sshkey_adb() { ${ADB:-adb} "$@"; }

_sshkey_pal() { # $1 command name: open the palette, type it, Enter
  _sshkey_adb shell input keycombination $_SSHKEY_K_CTRL $_SSHKEY_K_SHIFT $_SSHKEY_K_P; sleep 1
  local t="${1// /%s}"
  _sshkey_adb shell "input text '$t'"; sleep 1
  _sshkey_adb shell input keyevent $_SSHKEY_K_ENTER; sleep 1
}

sshkey_pub() {
  ${ADB:-adb} shell run-as ${PKG:-app.keyport.ide} cat shared_prefs/keyport_ssh.xml 2>/dev/null \
    | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//'
}

_sshkey_waitpub() { # $1 tries  $2 seconds between: prints the key and returns 0, or returns 1
  local i p
  for i in $(seq 1 "${1:-40}"); do
    p=$(sshkey_pub); [ -n "$p" ] && { printf '%s\n' "$p"; return 0; }
    sleep "${2:-2}"
  done
  return 1
}

sshkey_authorize() {
  SSHKEY_PUB=""; SSHKEY_WHY=""; SSHKEY_ROUTE=""
  # THE SERVER ACCOUNT IS THE ROW'S, NOT THIS FILE'S: the row parameterises GITCMD_USER/GITCMD_HOME and this library
  # wrote the key into /home/qa for a qa account, so on any box without that account the authorise step
  # silently did nothing while the row reported the key as present.
  GITCMD_USER=${GITCMD_USER:-qa}; GITCMD_HOME=${GITCMD_HOME:-/home/qa}
  SSHKEY_PUB=$(_sshkey_waitpub 5 1) || SSHKEY_PUB=""
  [ -n "$SSHKEY_PUB" ] && SSHKEY_ROUTE=preexisting
  if [ -z "$SSHKEY_PUB" ]; then
    # Route A, the palette command that generates the key on first use (TerminalPane.showSshKey -> showKey). The
    # Ctrl+` closes the panel it opens, which is the state every call site was written against.
    _sshkey_pal "Terminal: Show SSH Public Key"; sleep 6
    # THE PANEL STATE IS READ, NOT ASSUMED. Ctrl+` toggles the terminal (MainActivity.kt:2038-2041), and the old line pressed it
    # because "that is the state every call site was written against" - an assumption written down. The palette command may or
    # may not have opened the panel, so the state is read and the chord pressed only when it is wrong.
    ensure_hidden sshkey-panel 3 || SSHKEY_WHY="$SSHKEY_WHY; the terminal panel state could not be proven after the palette command"
    sleep 1
    SSHKEY_PUB=$(_sshkey_waitpub 40 2) || SSHKEY_PUB=""
    [ -n "$SSHKEY_PUB" ] && SSHKEY_ROUTE=palette
  fi
  if [ -z "$SSHKEY_PUB" ]; then
    # Route B: the app's own instruction when a server refuses the key - run 'key' in the terminal. This is the route
    # that survives a palette selection that never reached showSshKey, which is what the dbg-key frame shows.
    ensure_panel sshkey-term 3 || SSHKEY_WHY="$SSHKEY_WHY; the terminal panel could not be brought up for route B"
    sleep 2
    _sshkey_adb shell input text 'key'; sleep 1
    _sshkey_adb shell input keyevent $_SSHKEY_K_ENTER; sleep 8
    SSHKEY_PUB=$(_sshkey_waitpub 40 2) || SSHKEY_PUB=""
    [ -n "$SSHKEY_PUB" ] && SSHKEY_ROUTE=terminal
  fi
  if [ -z "$SSHKEY_PUB" ]; then
    SSHKEY_WHY="the app's public key never appeared in shared_prefs/keyport_ssh.xml: the palette command 'Show SSH Public Key' and the terminal 'key' command both left it empty, so the server was never given a key to accept"
    return 1
  fi
  # The write, and the proof it landed. sshd refuses a key file whose owner or modes are wrong, so set both, and read
  # the key back out of the file as qa: a write that did not land must never look like a server rejecting a good key.
  sudo -u "$GITCMD_USER" mkdir -p "$GITCMD_HOME"/.ssh && sudo chown -R "$GITCMD_USER":"$GITCMD_USER" "$GITCMD_HOME"/.ssh && sudo chmod 700 "$GITCMD_HOME"/.ssh \
    && printf '%s\n' "$SSHKEY_PUB" | sudo -u "$GITCMD_USER" tee "$GITCMD_HOME"/.ssh/authorized_keys >/dev/null \
    && sudo chmod 600 "$GITCMD_HOME"/.ssh/authorized_keys && sudo chown "$GITCMD_USER":"$GITCMD_USER" "$GITCMD_HOME"/.ssh/authorized_keys
  sudo -u "$GITCMD_USER" grep -qF "$SSHKEY_PUB" "$GITCMD_HOME"/.ssh/authorized_keys || {
    SSHKEY_WHY="the app's public key could not be written to "$GITCMD_HOME"/.ssh/authorized_keys (write or read-back failed)"
    return 1
  }
  return 0
}

sshkey_sshd_authline() {
  SSHKEY_AUTHLINE=""
  { cat /tmp/sshd.log 2>/dev/null || sudo tail -n 300 /var/log/auth.log 2>/dev/null || sudo journalctl -u ssh --no-pager -n 300 2>/dev/null; } > "$OUT/sshd-auth.txt"
  SSHKEY_AUTHLINE=$(grep -iE "publickey for qa|Connection closed by authenticating user qa|Authentication refused" "$OUT/sshd-auth.txt" | tail -1 | cut -c1-160)
}

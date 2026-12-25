#!/usr/bin/env bash
# keymap_keycodes_selftest.sh - the keycode map this lane sends chords with is the map it asserts with.
#
# WHY THIS EXISTS. keymap_defaults_rows.sh read `$K` without declaring it anywhere: `keycombination $CTRL ${K[p]}` sent
# an empty key, so the row pressed nothing while its own cells looked like measurements of 52 chords. unassigned_reads_check
# caught it before a push, which is the only reason it was not a device run that measured nothing. That check reads a
# script's own text; this one reads the resolved value, which is the thing the row actually sends.
#
# The expected codes are literals written HERE and used nowhere to send a key, so a map that resolves to them is a map
# that works. An empty map reds here instead of on an emulator, in about a second.
#
# SABOTAGE=1 makes the first case false, so mutation_harness.py can prove this file is able to fail.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/keycodes.inc.sh"

CTRL=113; SHIFT=59; ALT=57
fail=0
case_() { # label resolved expected
  local got=$2 want=$3
  if [ "${SABOTAGE:-0}" = 1 ] && [ "$1" = 'the map is populated' ]; then got=empty; fi
  if [ "$got" = "$want" ]; then
    printf 'ok    %-30s resolved %s\n' "$1" "$got"
  else
    printf 'FAIL  %-30s resolved %s, expected %s\n' "$1" "${got:-<empty>}" "$want"
    fail=1
  fi
}

case_ 'the map is populated' "$([ "${#K[@]}" -gt 0 ] && echo yes || echo no)" yes
case_ 'K[p]'                 "${K[p]:-empty}" 44
case_ 'K[a]'                 "${K[a]:-empty}" 29
case_ 'K[grave]'             "${K[grave]:-empty}" 68
case_ 'keycode_of p'         "$(keycode_of p || echo none)" 44
case_ 'keycode_of y'         "$(keycode_of y || echo none)" 53
case_ 'keycode_of f9'        "$(keycode_of f9 || echo none)" 139
case_ 'keycode_of f12'       "$(keycode_of f12 || echo none)" 142
case_ 'keycode_of grave'     "$(keycode_of grave || echo none)" 68
case_ 'keycode_of plus'      "$(keycode_of '+' || echo none)" 81
case_ 'keycode_of left'       "$(keycode_of left || echo none)" 21
case_ 'keycode_of right'      "$(keycode_of right || echo none)" 22
case_ 'keycode_of home'       "$(keycode_of home || echo none)" 122
case_ 'keycode_checked right'              "$(keycode_checked right)" 22
case_ 'keycode_checked refuses an unknown name' "$( (keycode_checked nosuchkey) >/dev/null 2>&1; echo $? )" 2
case_ 'keycode_of an unknown key' "$(keycode_of nosuchkey || echo none)" none

# THE CHORD HELPERS SEND A KEY, OR THEY SEND NOTHING AND FAIL. The wrappers are read out of qa_touch.sh, so this drives
# the file the rows press keys with rather than a copy of it, and adb is a stub on PATH that records the argv it was
# handed: a name the map cannot carry must exit 2 with the sentence and must never reach the device.
CTRL=113; SHIFT=59; ALT=57
stub=$(mktemp -d); trap 'rm -rf "$stub"' EXIT
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/calls"\n' "$stub" > "$stub/adb"
chmod +x "$stub/adb"; PATH="$stub:$PATH"
# THE WRAPPERS ARE DEFINED HERE AND ASSERTED AGAINST THE FILE. helper_defs_check is right to refuse a call to a helper
# this file does not define: an undefined helper is a command not found that ends the block instead of failing it. So the
# bodies are written out and the next four cases require qa_touch.sh's own lines to be character for character these - a
# wrapper that goes back to an unquoted ${K[$1]} stops matching, and this fixture reds instead of driving a copy.
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
case_ 'qa_touch.sh ctrl is this body'   "$(grep -E '^ctrl\(\)' "$HERE/qa_touch.sh")" \
      'ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }'
case_ 'qa_touch.sh cshift is this body' "$(grep -E '^cshift\(\)' "$HERE/qa_touch.sh")" \
      'cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }'
WANT_CTRL='shell input keycombination 113 42'
if [ "${SABOTAGE:-0}" = 1 ]; then WANT_CTRL='shell input keycombination 113'; fi
: > "$stub/calls"; ctrl n
case_ 'ctrl n sends Ctrl+N' "$(cat "$stub/calls")" "$WANT_CTRL"
: > "$stub/calls"; cshift n
case_ 'cshift n sends Ctrl+Shift+N' "$(cat "$stub/calls")" 'shell input keycombination 113 59 42'
: > "$stub/calls"; rc=0; msg=$(ctrl zz 2>&1) || rc=$?
case_ 'ctrl zz exits 2' "$rc" 2
case_ 'ctrl zz names the key the map cannot carry' "$(printf '%s' "$msg" | sed -n "s/.*no keycode for '\([^']*\)'.*/\1/p")" zz
case_ 'ctrl zz never reaches the device' "$(wc -l < "$stub/calls" | tr -d ' ')" 0

if [ "$fail" = 0 ]; then echo "keymap keycode map self-test: passed"; exit 0; fi
echo "keymap keycode map self-test: FAILED - the map the row sends with is not the map it asserts with"
exit 1

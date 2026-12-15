# vline_retry.inc.sh - ONE bounded retry for a terminal line whose echo did not match, with both attempts named.
#
# WHY. Run 49376692343's gap_rows sent "ls /sdcard/kpproj > ..." and the terminal's input line held "sl ...": a swapped
# key on the injection path, not a storage result. tv_type refuses to send on top of a buffer holding text it did not
# type - that refusal is right, a blind second send would build on a foreign state - so the row had exactly one attempt
# and went NO-SIGNAL. Discarding the partial line and typing it once more is the difference between an unmeasured row
# and a measured one, and it costs one line of typing.
#
# WHAT THIS IS NOT. Not an allowance, and not a quiet pass. A line that only arrives on the second attempt says so in
# the row's own cell, naming what was sent and what the terminal held on BOTH attempts, and the run's summary counts it
# ("N rows passed on retry"). A run with no retry count in its summary had no retries; the count is printed even when
# it is zero, so silence is never the reading. Two mismatches stay NO-SIGNAL, naming both attempts.
#
# IT CANNOT TURN A MEASUREMENT INTO A PASS. It only ever runs where nothing was measured yet: the retry happens on the
# typed line, before Enter, so the row's own measurement still runs once, on a line the terminal actually held.
#
# CONTRACT
#   vline_retry <line> [<discard-command>]
#     0  the line arrived. VR_RETRIED=0 when the first attempt delivered it, 1 when the second did.
#     1  it did not arrive. VR_NOTE names every attempt made.
#   VR_NOTE   the sentence for the evidence cell. Empty when the first attempt arrived: a clean pass says nothing.
#   VR_COUNT  attempts made, 1 or 2.
#
# THE DISCARD IS THE CALLER'S, because discarding a partial line is per-fixture (Ctrl-C in this terminal, a select-all
# in an editor). With no discard command there is no retry at all: re-typing on top of a buffer that holds foreign text
# is the defect, not the fix, so the helper refuses instead of trying.
# THE CELL'S TOKEN COMES FROM THE HELPER OR THE CELL SAYS THE HELPER BROKE. A default at the call site
# ("${VR_TOKEN:-input-mismatch}") is the cause the caller typed, not the cause the helper returned - the same defect in
# miniature as a checker that prints its own verdict. So a failure path asks for the token and, when the helper returned
# none, writes the fact: no-cause-token-returned. That word is deliberately not one of the six, and gate_entry_check
# treats it as a harness fault, which is what a helper failing its own contract is.
vr_token_for_cell() {
  if [ -n "${VR_TOKEN:-}" ]; then printf '%s' "$VR_TOKEN"
  else printf '%s' 'no-cause-token-returned: vline_retry failed without naming a cause, which is a defect in the helper'
  fi
}

vline_retry() { # $1 = the exact line, $2 = a command that discards a partial line
  local want="$1" discard="${2:-}" seen1="" why1=""
  # VR_TOKEN IS THE CAUSE TOKEN FOR THE CELL, AND IT IS SET HERE RATHER THAN TYPED AT EACH CALLER. The six causes are a
  # closed set (control_assert.NO_SIGNAL_TOKENS) and a caller that hand-writes one can write a seventh; a helper that
  # returns the token cannot. Empty on success, so a caller may prefix it unconditionally without a pass claiming a cause.
  VR_RETRIED=0; VR_COUNT=0; VR_NOTE=""; VR_TOKEN=""
  if vline "$want"; then VR_COUNT=1; return 0; fi
  VR_COUNT=1; seen1="$TV_LAST"; why1="$TV_WHY"
  # THE DISCARD TEST IS A COUNTED COMPARISON ON PURPOSE. It decides whether a retry may run at all, so it is the one line a
  # mutation has to be able to break: a fixture whose helper holds nothing invertible proves only that the fixture runs.
  local have_discard=0
  [ -n "$discard" ] && have_discard=1
  if [ "$have_discard" -eq 0 ]; then
    VR_NOTE="first attempt sent '$want' and the terminal held '$seen1' ($why1); NOT RETRIED: no discard command, and typing the line again on top of a buffer this helper did not fill is the defect a retry must not hide"
    VR_TOKEN="input-mismatch"
    return 1
  fi
  eval "$discard"
  VR_RETRIED=1
  if vline "$want"; then
    VR_COUNT=2
    VR_NOTE="passed on retry: first attempt sent '$want' and the terminal held '$seen1' ($why1); the partial line was discarded and the second attempt sent the same line, which the terminal held ('$TV_LAST')"
    return 0
  fi
  VR_COUNT=2
  VR_TOKEN="input-mismatch"
  VR_NOTE="two attempts and neither arrived: the first sent '$want' and the terminal held '$seen1' ($why1); the second sent the same line and the terminal held '$TV_LAST' ($TV_WHY)"
  return 1
}

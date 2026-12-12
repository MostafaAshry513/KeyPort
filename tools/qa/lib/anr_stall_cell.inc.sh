# The sentence an ANR-STALL leg owes its reader when it never fired.
#
# WHY THIS IS A FUNCTION AND NOT A LINE IN THE SCRIPT. The cell used to leave the reader to work out why the armed leg
# took no dump, and in run 48940896439 that silence was read as "this app never stalls" - a sentence that is false
# whenever the out-of-reach leg's own window carries a stall over the bar (that run's carried 240 frames, about
# 4008ms). The fix is one clause, printed only when the leg fired nothing, naming the precondition it missed. A clause
# inside a device script cannot be proved on the host, so it lives here where a self-test can call it both ways.
#
# USAGE: pre=$(anr_stall_pre "$WATCH_FIRES" "$ANR_TRIGGER_FRAMES" "$WATCH_SECS" "$WATCH_STALLS" "$WATCH_MAXF")
anr_stall_pre() {
  local fires=${1:-0} bar=${2:-?} secs=${3:-?} stalls=${4:-?} maxf=${5:-none}
  if [ "$fires" != 0 ]; then
    printf ''
    return 0
  fi
  printf 'the armed leg never met its precondition - no stall of this app passed %s frames in its %ss window (%s stall(s) seen, largest %s frames), so the trigger had nothing to fire on; ' \
    "$bar" "$secs" "$stalls" "$maxf"
}

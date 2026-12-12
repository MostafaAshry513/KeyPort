# type_verified.inc.sh - type text into the app, then prove it arrived before anything is measured on it.
#
# WHY THIS EXISTS
#   `adb shell input text` loses characters under load. That is measured, not suspected: in run 48763204498, a full gate with
#   thirteen emulators running at once, caret's F08-RUN put 184 of 200 characters into the buffer and two retries of the
#   missing 16 changed nothing; in run 48776342904, the same gate shape, pty's PTY0b lost the leading "e" of "echo first",
#   the shell ran "cho first", and the row reported a FAIL about the terminal. In both cases the same fixture alone on the
#   same build delivered every character (48766073459 reached 200 of 200 on the first pass).
#
#   A row that types and then measures something else cannot tell a dropped character from the app refusing input. This
#   helper makes the typing its own measured step: type, read back what arrived, and only report arrived when what arrived
#   is what was sent. The caller supplies the reader, because what "arrived" means is per fixture - a CodeEditor's text
#   attribute for the editor rows, the terminal's exposed rows for the pty rows once the app exposes them.
#
# CONTRACT
#   TV_READER   required: a shell command that prints what the fixture currently holds. Compared literally with the text
#               that was typed; a trailing newline is stripped from both sides.
#   TV_SEND     optional: the typing command, default `adb shell input text '<text>'` with the spaces escaped. A fixture
#               that types through another mechanism sets this and nothing else changes.
#   TV_MAX      optional: bounded attempts, default 3. A helper that retries without a bound is a hang with a story.
#   TV_SETTLE   optional: seconds to wait after a send before reading, default 1.
#   TV_REREAD   optional: seconds to wait before the second read of a pass, default 1.
#
#   tv_type "<text>"  returns 0 when what arrived is the text, 2 when it never did or when the fixture holds something the
#   caller did not type. It sets TV_ATTEMPT (the pass that succeeded, or TV_MAX), TV_LAST (the last reading) and TV_WHY
#   (a sentence the caller puts in its evidence cell). It never prints a verdict: the caller decides whether a 2 is
#   NO-SIGNAL about the injection - which it is, by construction - or something else.
#
#   THE RETRY RE-READS BEFORE IT RE-TYPES. A blind second send after a partial delivery doubles the buffer and turns the
#   row into a failure about a state the helper created. So each pass reads twice: if the second reading differs from the
#   first, the text is still arriving and the pass re-reads rather than sending again; only a reading that has stopped
#   moving is completed, and only with the missing suffix.

TV_MAX=${TV_MAX:-3}
TV_SETTLE=${TV_SETTLE:-1}
TV_REREAD=${TV_REREAD:-1}
TV_ATTEMPT=0
TV_LAST=""
TV_WHY=""

tv_send() { # $1 = the exact text to send
  if [ -n "${TV_SEND:-}" ]; then eval "$TV_SEND"; return $?; fi
  local t="${1// /%s}"; t="${t//\'/}"
  adb shell "input text '$t'"
}

# THE READER'S OWN VERDICT SURVIVES. This was `eval "$TV_READER" | sed ...`, a pipeline: the reader's exit status was
# dropped and its stdout became the content whatever it held. A reader that could not read the fixture at all therefore
# looked exactly like a fixture holding something, and the cell printed "the fixture holds text the caller did not type
# ('<the reader's explanation>')" - "I could not look" rendered as "I looked and it held something foreign", which is the
# collapse this whole helper exists to remove. The reader now says why on STDERR, exits 2, and sets nothing: tv_read_into
# runs it in THIS shell (not in a command substitution, where a variable it assigned would die with the subshell), keeps
# its status, and carries its sentence out in TV_READ_WHY.
tv_read_into() { # sets TV_SEEN and TV_READ_WHY; returns the reader's status
  local tf out err rc
  tf=$(mktemp "${TMPDIR:-/tmp}/tvread.XXXXXX") || return 3
  out=$(eval "${TV_READER:?tv_read: TV_READER is not set}" 2>"$tf"); rc=$?
  err=$(cat "$tf"); rm -f "$tf"
  TV_READ_WHY="$err"
  TV_SEEN=$(printf '%s' "$out" | sed -e 's/[[:space:]]*$//')
  return "$rc"
}
tv_read() { tv_read_into; local rc=$?; printf '%s' "$TV_SEEN"; return "$rc"; }

tv_type() { # $1 = the text that has to arrive
  local want="$1" seen="" again="" missing=""
  TV_ATTEMPT=0; TV_LAST=""; TV_WHY=""
  case "$want" in
    *'
'*) TV_WHY="the text to type carries a newline, which input text cannot deliver; the caller presses Enter itself"
        return 2 ;;
  esac
  while [ "$TV_ATTEMPT" -lt "$TV_MAX" ]; do
    TV_ATTEMPT=$((TV_ATTEMPT+1))
    # WHAT IS ALREADY THERE DECIDES WHAT TO SEND. An empty fixture takes the whole text, a fixture holding a prefix of it
    # takes only the missing suffix, and a fixture holding anything else is not this helper's to fix.
    tv_read_into; rrc=$?
    if [ "$rrc" != 0 ]; then
      TV_WHY="${TV_READ_WHY:-the reader could not read the fixture (exit $rrc)}"
      return 2
    fi
    seen="$TV_SEEN"
    TV_LAST="$seen"
    if [ "$seen" = "$want" ]; then return 0; fi
    case "$want" in
      "$seen"*) missing="${want#"$seen"}" ;;
      *) TV_WHY="the fixture holds text the caller did not type ('${seen:0:60}'); sending more would build on a state this helper did not create"
         return 2 ;;
    esac
    tv_send "$missing"
    sleep "$TV_SETTLE"
    tv_read_into; rrc=$?
    if [ "$rrc" != 0 ]; then TV_WHY="${TV_READ_WHY:-the reader could not read the fixture (exit $rrc)}"; return 2; fi
    seen="$TV_SEEN"; TV_LAST="$seen"
    if [ "$seen" = "$want" ]; then return 0; fi
    # STILL ARRIVING IS NOT A REASON TO SEND AGAIN. The second reading is the one that decides: if it moved, the pass
    # ends without a send and the next pass starts from what actually landed.
    sleep "$TV_REREAD"
    tv_read_into; rrc=$?
    if [ "$rrc" != 0 ]; then TV_WHY="${TV_READ_WHY:-the reader could not read the fixture (exit $rrc)}"; return 2; fi
    again="$TV_SEEN"; TV_LAST="$again"
    if [ "$again" = "$want" ]; then return 0; fi
    if [ "$again" == "$seen" ]; then continue; fi
  done
  TV_WHY="the text never arrived: ${TV_ATTEMPT} pass(es), the fixture last held '${TV_LAST:0:60}'"
  return 2
}

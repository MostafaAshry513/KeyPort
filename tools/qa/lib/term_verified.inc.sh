# term_verified.inc.sh: read the terminal input before submitting it.
# The caller supplies OUT, dump(), key(), and sources text_attrs. This file sources type_verified itself, because that is
# this file's dependency and not the caller's errand: every caller that forgot it got "tv_type: command not found" from a
# row that then judged the terminal instead of the typing, and a dependency a caller has to remember is one a caller will
# forget. type_verified.inc.sh sources nothing, so there is no cycle to worry about.

# THE TYPING IS ITS OWN MEASURED STEP. `adb shell input text` loses characters under load - measured, not suspected: run
# 48776342904 lost the leading "e" of "echo first" here, the shell ran "cho first", and PTY0b reported a FAIL about the
# terminal. lib/type_verified.inc.sh types, reads back what arrived, and only then lets the row press Enter; a delivery
# that never arrives is NO-SIGNAL about the injection, never a verdict about the shell.
# ONE MODEL OF THE PROMPT. Everything that asks a question about the input line goes through these functions, because two
# readings of the same line is how this file acquired two bugs an hour apart: a strip that needed a space after the marker,
# and an idle test whose [^[:space:]]* could not span the space inside 'generic_x86:/ $'.
# SETS ITS TWO ANSWERS IN THE CALLER'S SHELL, and that is not a style choice: written as `cls=$(pane_state ...)` both the
# class and the line are assigned inside a subshell and vanish, which is how the first version of this fix produced an
# unbound PANE_LAST and read every pane as unreadable. A helper that reports two facts sets two variables.
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/type_verified.inc.sh"   # tv_type(): type it, read back what arrived, and only then measure

pane_state() { # dump name : sets PANE_CLASS to the attribute that answered, PANE_LAST to the pane's last line
  rm -f "$OUT/$1.termattr"
  local node
  node=$(text_attrs_node "$OUT/$1.xml" app.keyport.ide.TerminalPane "$OUT/$1.termattr" 2>/dev/null)
  # EMPTY MEANS NO NODE, 'absent' MEANS A NODE THAT PUBLISHED NOTHING - two different findings that a default would merge.
  PANE_CLASS=$(cat "$OUT/$1.termattr" 2>/dev/null)
  PANE_LAST=$(printf '%s\n' "$node" | tail -n 1)
  PANE_TEXT="$node"
}
pane_unreadable_why() { # dump name : the sentence a cell prints when the pane could not be read
  # THREE STATES, NOT TWO, and the first is about the harness rather than the product. A dump that was never written, a
  # dump with no TerminalPane node in it, and a node that published nothing are three different findings: the first says
  # nothing was read at all, the second that the screen had no terminal on it, the third that the terminal drew nothing.
  # Merging the first two - which is what `absent|'')` did - let a dump command that wrote nothing produce a sentence
  # claiming what the product published.
  local cls
  if [ ! -s "$OUT/$1.xml" ]; then
    printf 'the dump %s was never written, so nothing was read - a harness failure, not a finding about the product' "$1.xml"
    return 0
  fi
  cls=$(cat "$OUT/$1.termattr" 2>/dev/null)
  case "$cls" in
    '') printf 'the dump carries no TerminalPane node, so the screen was never readable - that is a hole in the product, not a keystroke that went missing' ;;
    absent) printf 'the TerminalPane node is there and publishes neither text nor a content description, so the screen cannot be read - that is a hole in the product' ;;
    *) printf 'the pane node is there and published no text (%s), so the screen cannot be read' "$cls" ;;
  esac
}
strip_prompt() { # the pane's whole text : the logical input line after the last prompt, wrapped lines joined
  # ASSUMPTION, STATED BECAUSE IT IS A FACT ABOUT THIS TERMINAL AND NOTHING ELSE: a visual wrap inserts NO character, so
  # the wrapped lines of one input line join with no separator. It is shown by run 48969726021's PTY0b.xml, where the
  # input line "echo first > /sdcard/Download/pty0b.txt" appears as ".../pty0" followed by "b.txt" - the break falls
  # inside a filename, so a join with a space would have produced "pty0 b.txt" and the row would have refused a command
  # it had delivered perfectly. If a future terminal renders a wrap with a marker or a continuation character, this is
  # the line that must change, and the fixture's 48-column wrap is what would catch it.
  #
  # THE INPUT LINE IS NOT THE LAST LINE OF THE NODE. The terminal WRAPS at about 48 columns, and the run that proved it is
  # 48969726021: PTY0b's dump carries
  #     keyport$ echo first > /sdcard/Download/pty0
  #     b.txt
  # so the last line alone reads 'b.txt' - a fragment of the command the row itself had just typed - and tv_type refuses
  # it as foreign text. Seven of the eight converted rows failed that way, with the cell naming the tail of their own
  # command ('b.txt', 'txt'). The logical input line is everything after the LAST prompt marker, with the visual line
  # breaks joined and NO separator: a wrap inserts no character, so joining with a space would invent one.
  #
  # THE PROMPT IS STILL THE FIRST MARKER ON ITS LINE, never the last on the line: a greedy strip to the last '$' or '#'
  # mangles 'echo $HOME' into 'HOME' and "awk '$1'" into "1'", and a command that ends in '$' would read as idle. A line
  # with no prompt marker anywhere is returned as it is, so a refusal names what the pane showed.
  printf '%s' "$1" | awk '
    { line[NR] = $0 }
    END {
      start = 0
      for (i = NR; i >= 1; i--) { if (line[i] ~ /^[^$#]*[$#]/) { start = i; break } }
      if (start == 0) { printf "%s", line[NR]; exit }
      out = line[start]
      sub(/^[^$#]*[$#][[:space:]]*/, "", out)
      for (i = start + 1; i <= NR; i++) out = out line[i]
      sub(/[[:space:]]+$/, "", out)
      printf "%s", out
    }'
}
tv_term_input() { # the terminal's current input line: the pane node's last line, prompt stripped
  dump tvterm >/dev/null 2>&1
  pane_state tvterm
  case "$PANE_CLASS" in
    text|content-desc) strip_prompt "$PANE_TEXT" ;;
    # THE REASON GOES TO STDERR AND THE STATUS SAYS WHY. Printed to stdout it became the reader's CONTENT, so tv_type
    # compared a sentence against the wanted text and the cell read "the fixture holds text the caller did not type
    # ('the dump carries no TerminalPane node...')" - the collapse this patch exists to remove, one layer up.
    *) pane_unreadable_why tvterm >&2; return 2 ;;
  esac
}
# THE SHELL IS IDLE WHEN ITS INPUT LINE IS EMPTY - the same stripped line the typing reads, so the two can never disagree.
# That is the state a row waits for when the thing it just did is not a command with an echo to read: an interrupt that has
# to have landed, a full-screen program that has to have exited. This was a second regex over the same line,
# '^[^[:space:]]*\$[[:space:]]*$', and [^[:space:]]* cannot span a space, so the only prompt it accepted was a single token
# ending in '$': every real Android prompt ('generic_x86:/ $', 'root@localhost:/data/local/tmp $', 'localhost:/ $') failed
# it, and a root '#' prompt failed it too.
# THREE ANSWERS, NOT TWO: 0 the node published text and the input line is empty, 1 it published text and the line is not,
# 2 it could not be read at all. Without the third, a pane nobody could read is indistinguishable from a bare prompt, and
# PTY6 and PTY8 - the two rows that exist to prove the interrupt landed - would report a PASS on a screen with no text.
tv_term_idle() { # dump name : 0 idle, 1 busy, 2 the pane could not be read
  dump "$1" >/dev/null 2>&1
  pane_state "$1"
  case "$PANE_CLASS" in
    text|content-desc) [ -z "$(strip_prompt "$PANE_TEXT")" ] && return 0 || return 1 ;;
    *) return 2 ;;
  esac
}
idle_wait() { # dump name, seconds : 0 reached the prompt, 1 never did, 2 the pane could not be read
  # A PANE THAT CANNOT BE READ IS NOT A SHELL THAT HAS NOT RETURNED. It stops the wait at once rather than burning the ten
  # seconds, because waiting cannot make an unreadable screen readable and the row must report which of the two it hit.
  local i rc; for i in $(seq 1 "${2:-10}"); do tv_term_idle "$1"; rc=$?; [ "$rc" = 2 ] && return 2; [ "$rc" = 0 ] && return 0; sleep 1; done; return 1
}

vline() { # $1 = the exact command line. 0 when the shell's input line holds it, 1 when it never arrived (TV_WHY says what did)
  TV_READER=tv_term_input TV_MAX=3
  if tv_type "$1"; then key enter; return 0; fi
  # A MANGLED LINE IS THE HELPER'S TO REPAIR BEFORE IT IS THE ROW'S TO REPORT. Run 50454143448 delivered 'ceho first' where
  # the row sent 'echo first' - one character dropped in the transport, the same thing F08-RUN only survived on its second
  # attempt - and PTY0b read that as NO-SIGNAL, so the terminal was never measured for a fault the device invented. The line
  # is backspaced away and sent once more, and the SAME verification decides: a line that arrives mangled twice still
  # refuses, so this buys a retry and not a pass.
  case "${TV_WHY:-}" in
    *"holds text the caller did not type"*)
      # ONE ROUND TRIP, NOT ONE PER KEY: `input keyevent` takes a list, so a forty-character line is one adb call rather
      # than forty at 0.6s each. The count is the line's own length plus a margin, capped so a screen read as text cannot
      # turn this into a thousand events.
      local n=${#TV_LAST} i ks=""
      [ "$n" -gt 200 ] && n=200
      for ((i = 0; i < n + 4; i++)); do ks="$ks 67"; done
      adb shell input keyevent $ks >/dev/null 2>&1
      sleep 1
      if tv_type "$1"; then key enter; return 0; fi ;;
  esac
  return 1
}

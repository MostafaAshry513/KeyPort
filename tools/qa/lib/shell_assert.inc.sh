# shell_assert.inc.sh - prove the terminal has a REAL shell before anything is typed into it.
#
# WHY THIS REPLACES idle_wait AS THE FIRST CONDITION. idle_wait treats an EMPTY input line as idle, and the toy prompt
# "keyport$ " strips to the empty string - so a pane with no shell reads idle, the guard passes, and the row types into a
# dead pane. That is the check passing exactly in the case it exists to catch. QA demonstrated it: strip_prompt "keyport$ "
# prints empty.
#
# WHAT SEPARATES THE TWO STATES, AND THE RECORDING THAT SHOWS IT. Two dumps of gate 49382005346's own pty_rows artifact hold
# the two states side by side, and both discriminators below are read off them rather than invented:
#   t9.xml        header text "Terminal 1/1  local"        pane content-desc "keyport$"
#   pty6idle.xml  header text "Terminal 1/1  shell (ash)"  pane content-desc "KeyPort shell: BusyBox ash, tty /dev/pts/0..."
# The fixtures in tools/qa/fixtures/shell_assert/ are those two dumps trimmed to the two nodes, with the source named in the
# file header. The "local" state is therefore proven to publish itself in a dump, which the screenshots alone did not show.
#
# CONTRACT
#   shell_assert <dump-prefix> [tries]      tries defaults to 3
#     0  header and pane both say a shell is running, AND the input line reached a prompt
#     1  no shell was proven: SHELL_CAUSE says which, SHELL_HDR / SHELL_PANE hold what was read
#     2  neither node could be read at all
#   SHELL_STATE  live | local | no-prompt | unreadable
#   SHELL_CAUSE  the sentence a NO-SIGNAL cell quotes, naming the cause rather than the symptom:
#                "terminal header reads 'local', so no shell is running"
#                "the terminal pane holds only the toy prompt 'keyport$'"
#                "no shell prompt before typing (idle_wait exit N)"
#                "terminal header and pane unreadable"
#   SHELL_HDR, SHELL_PANE, SHELL_DUMP  what the verdict came from, for the evidence cell
#
# THE PROMPT IS THE SECOND CONDITION, NEVER THE FIRST. A live header proves the app started a shell; it does not prove the
# shell is ready for input, so idle_wait still runs after it - and only after it.
shell_header() { # $1 = dump name; the terminal header text, nothing when there is none
  grep -o 'text="Terminal [^"]*"' "${OUT:-.}/$1.xml" 2>/dev/null | head -1 | sed 's/^text="//;s/"$//'
}

shell_pane_desc() { # $1 = dump name; the terminal pane's contentDescription, nothing when there is none
  grep -o 'content-desc="[^"]*"' "${OUT:-.}/$1.xml" 2>/dev/null \
    | sed 's/^content-desc="//;s/"$//' \
    | grep -E '^keyport\$|^KeyPort shell:' | head -1
}

shell_assert() { # $1 = dump-prefix, $2 = tries
  local tag="${1:-shell-assert}" tries="${2:-3}" i=1 hdr="" pane="" rc=0
  SHELL_STATE="unreadable"; SHELL_CAUSE="terminal header and pane unreadable"; SHELL_HDR=""; SHELL_PANE=""; SHELL_DUMP=""
  # SABOTAGE=1 PUTS THE DEFECT BACK: the empty input line decides and neither node is read. The fixture must then go red on
  # the toy-prompt case, because a guard that cannot be broken cannot be shown to work.
  if [ "${SABOTAGE:-0}" = 1 ]; then
    idle_wait "$tag-idle" 10; rc=$?
    SHELL_DUMP="$tag-idle"
    if [ "$rc" = 0 ]; then SHELL_STATE="live"; return 0; fi
    SHELL_STATE="no-prompt"; SHELL_CAUSE="no shell prompt before typing (idle_wait exit $rc)"; return 1
  fi
  while [ "$i" -le "$tries" ]; do
    texts "$tag-$i" >/dev/null 2>&1 || true
    hdr=$(shell_header "$tag-$i"); pane=$(shell_pane_desc "$tag-$i")
    SHELL_HDR="$hdr"; SHELL_PANE="$pane"; SHELL_DUMP="$tag-$i"
    case "$hdr" in
      *'shell ('*) SHELL_STATE="live" ;;
      *'local'*)   SHELL_STATE="local"; SHELL_CAUSE="terminal header reads 'local', so no shell is running" ;;
      *)           SHELL_STATE="unreadable" ;;
    esac
    # THE PANE AGREES OR THE ANSWER IS NO. A header that says shell with a pane holding only the toy prompt is the state
    # this guard exists for, and reading one node alone would pass it.
    case "$pane" in
      'keyport$')      SHELL_STATE="local"; SHELL_CAUSE="the terminal pane holds only the toy prompt 'keyport\$'" ;;
      'KeyPort shell:'*) : ;;
      *) if [ "$SHELL_STATE" = live ]; then SHELL_STATE="unreadable"; fi ;;
    esac
    [ "$SHELL_STATE" = live ] && break
    [ "$SHELL_STATE" = local ] && break
    i=$((i+1)); [ "$i" -le "$tries" ] && sleep 1
  done
  [ "$SHELL_STATE" = live ] || { [ "$SHELL_STATE" = local ] && return 1 || return 2; }
  idle_wait "$tag-idle" 10; rc=$?
  [ "$rc" = 0 ] && return 0
  SHELL_STATE="no-prompt"; SHELL_CAUSE="no shell prompt before typing (idle_wait exit $rc)"; SHELL_DUMP="$tag-idle"
  return 1
}

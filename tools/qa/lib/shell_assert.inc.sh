# shell_assert.inc.sh - prove the terminal has a REAL shell before anything is typed into it.
#
# WHY THIS REPLACES idle_wait AS THE FIRST CONDITION. idle_wait treats an EMPTY input line as idle, and the toy prompt
# "keyport$ " strips to the empty string - so a pane with no shell reads idle, the guard passes, and the row types into a
# dead pane. That is the check passing exactly in the case it exists to catch. QA demonstrated it: strip_prompt "keyport$ "
# prints empty.
#
# THE HEADER DECIDES AND THE PANE NEVER VETOES IT. The pane's contentDescription is TerminalPane's visibleText() - the
# visible region of the buffer with trailing blanks dropped, no banner and no marker - so it cannot answer "is a shell
# running?" on its own: a toy pane that has taken commands reads "keyport$ echo hi ... Unknown command: echo ...", and a
# live shell after `clear` reads exactly "keyport$". Both readings exist, in opposite states. The header is app state, and
# it takes exactly two forms in this repo's recordings: "Terminal 1/1  local" (the toy prompt) and "Terminal 1/1  shell
# (ash)" (a live PTY). The pane text is kept in SHELL_PANE as evidence for the cell and decides nothing.
#
# CONTRACT
#   shell_assert <dump-prefix> [tries]      tries defaults to 3
#     0  the header says a shell is running AND the input line reached a prompt
#     1  no shell was proven: SHELL_CAUSE says which, SHELL_HDR / SHELL_PANE hold what was read
#     2  a node was present but published nothing that can be read
#   SHELL_STATE  live | local | absent | no-prompt | unreadable | dump-never-written
#   SHELL_TOKEN  the closed-set cause token, the thing a NO-SIGNAL allowance is granted for (spec: revised Rule B):
#                dump-never-written | no-terminal-node | no-shell-header-local | no-prompt | pane-unreadable
#                Empty on success. input-mismatch belongs to vline_retry, not to this guard.
#
# THREE STATES, NOT TWO, AND THE GUARD MUST NOT COLLAPSE THEM. A dump that was never written is a HARNESS failure and
# says nothing about the product: grepping a missing file returns the empty string, which is the same reading as a dump
# that exists and holds no terminal - so a run whose dump was never taken used to be able to satisfy the absent case and
# report "no terminal header or pane in the dump" about a file that did not exist. The existence test comes first and
# returns rc=2 with its own sentence; `absent` stays for a dump that exists and holds no terminal node.
#   SHELL_CAUSE  the sentence a NO-SIGNAL cell quotes, naming the cause rather than the symptom:
#                "no terminal header or pane in the dump"                     (the post-revoke state: no terminal at all)
#                "the terminal header reads 'local', so the toy prompt is showing"
#                "no shell prompt before typing (idle_wait exit N)"            (live, but not ready)
#                "the terminal header reads 'X', which is neither a shell nor the toy prompt"
#                "a terminal pane node published nothing and no header node was found"
#   SHELL_HDR, SHELL_PANE, SHELL_DUMP  what the verdict came from, for the evidence cell
#
# THE DEVICE FACT THE ABSENT CASE RESTS ON, so a later change re-derives it instead of inheriting it: today a killed shell
# leaves NO terminal in the dump, because the product prints nothing when there is no shell
# (todo-01M9V29X2RNK9FQ7WWQ3NKVQRP). If that fix ever retains the last shell's text, an absent header would stop meaning
# "no terminal" and this rule must be re-derived.
#
# THE FIXTURES ARE RECORDINGS. tools/qa/fixtures/shell_assert/ holds gate 49382005346's t9.xml (header "local", pane
# "keyport$"), its pty6idle.xml (header "shell (ash)", pane "KeyPort shell: BusyBox ash..."), and run 49407280567's
# tb-shell-3.xml (header "shell (ash)", pane "keyport$ cat > ..." with history). Each is trimmed to two nodes and names its
# source run and file in its own header.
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
  SHELL_STATE="unreadable"; SHELL_CAUSE="a terminal pane node published nothing and no header node was found"
  SHELL_HDR=""; SHELL_PANE=""; SHELL_DUMP=""; SHELL_TOKEN="pane-unreadable"
  # SABOTAGE=1 PUTS THE DEFECT BACK: the empty input line decides and neither node is read. The fixture must then go red on
  # the toy-prompt case, because a guard that cannot be broken cannot be shown to work.
  if [ "${SABOTAGE:-0}" = 1 ]; then
    idle_wait "$tag-idle" 10; rc=$?
    SHELL_DUMP="$tag-idle"
    if [ "$rc" = 0 ]; then SHELL_STATE="live"; SHELL_TOKEN=""; return 0; fi
    SHELL_STATE="no-prompt"; SHELL_TOKEN="no-prompt"; SHELL_CAUSE="no shell prompt before typing (idle_wait exit $rc)"; return 1
  fi
  while [ "$i" -le "$tries" ]; do
    texts "$tag-$i" >/dev/null 2>&1 || true
    # THE FILE'S EXISTENCE IS TESTED BEFORE ANYTHING IS GREPPED. Not a detail: the two greps below answer the empty
    # string for a file that is not there, so without this line "never written" and "written, no terminal" are the same
    # verdict, and the case that exists to name a missing dump is satisfied by the dump being missing.
    # SABOTAGE=dump-existence PUTS THE OLD DEFECT BACK - the greps run against a file that is not there - so the case
    # that exists to name a missing dump has to red. A check nobody can break is a check nobody has shown to work.
    if [ "${SABOTAGE:-0}" != dump-existence ] && [ ! -f "${OUT:-.}/$tag-$i.xml" ]; then
      SHELL_STATE="dump-never-written"; SHELL_TOKEN="dump-never-written"
      SHELL_CAUSE="the dump was never written, so nothing was read"
      SHELL_HDR=""; SHELL_PANE=""; SHELL_DUMP="$tag-$i"
      i=$((i+1)); [ "$i" -le "$tries" ] && sleep 1
      continue
    fi
    hdr=$(shell_header "$tag-$i"); pane=$(shell_pane_desc "$tag-$i")
    SHELL_HDR="$hdr"; SHELL_PANE="$pane"; SHELL_DUMP="$tag-$i"
    case "$hdr" in
      *'shell ('*) SHELL_STATE="live"; SHELL_TOKEN="" ;;
      *'local'*)   SHELL_STATE="local"; SHELL_TOKEN="no-shell-header-local"
                   SHELL_CAUSE="the terminal header reads 'local', so the toy prompt is showing" ;;
      '')          if [ -z "$pane" ]; then
                     SHELL_STATE="absent"; SHELL_TOKEN="no-terminal-node"
                     SHELL_CAUSE="no terminal header or pane in the dump"
                   else
                     SHELL_STATE="unreadable"; SHELL_TOKEN="pane-unreadable"
                     SHELL_CAUSE="a terminal pane node published nothing and no header node was found"
                   fi ;;
      # A HEADER THAT IS NEITHER FORM IS GUARD DRIFT, NOT A DEVICE STATE, and it deliberately carries NO token: the
      # closed set is the list of states an allowance may cover, and "the header says something this guard does not
      # know" must not be allowlistable. rc=2, and a reader has to look at it.
      *)           SHELL_STATE="unreadable"; SHELL_TOKEN=""
                   SHELL_CAUSE="the terminal header reads '$hdr', which is neither a shell nor the toy prompt" ;;
    esac
    [ "$SHELL_STATE" = live ] && break
    [ "$SHELL_STATE" = local ] && break
    i=$((i+1)); [ "$i" -le "$tries" ] && sleep 1
  done
  case "$SHELL_STATE" in
    live) : ;;
    local|absent) return 1 ;;
    *) return 2 ;;   # unreadable, or a dump that was never written: both are harness-side, both rc=2
  esac
  # THE PROMPT IS THE SECOND CONDITION: a header that says shell proves the app started one, not that it is ready for input.
  idle_wait "$tag-idle" 10; rc=$?
  [ "$rc" = 0 ] && return 0
  SHELL_STATE="no-prompt"; SHELL_TOKEN="no-prompt"
  SHELL_CAUSE="no shell prompt before typing (idle_wait exit $rc)"; SHELL_DUMP="$tag-idle"
  return 1
}

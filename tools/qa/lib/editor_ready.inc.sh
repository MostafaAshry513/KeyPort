#!/usr/bin/env bash
# editor_ready.inc.sh - what the screen actually is, and the cold start that has to end on the editor.
#
# WHY. A row that needs the editor reads NO-SIGNAL when the app has not got past its first-run state, and the sentence it
# writes points at the row: "the app never reached the editor in 91s over 24 dump(s)". That is true and it is useless. The
# dumps already say WHICH screen was up - the welcome overlay, the folder picker, the all-files banner, an ANR dialog - and
# the difference between them is the difference between "the harness never did the first-run setup" and "the app is
# broken". This file names the screen, and gives the gate one step that can fail on its own terms.
#
# IT IS A CLASSIFIER FIRST AND A WAIT SECOND. screen_state is a pure function of a dump file, so it is testable on a host
# with no device at all, and every caller - the gate step, fresh()'s failure sentence - reads the same answer.
screen_state() { # $1 = a dump file : editor | welcome | picker | banner | anr | dead | blank | unknown
  local f=${1:-}
  [ -s "$f" ] || { printf 'blank'; return 0; }
  if grep -q "isn.t responding\|has stopped" "$f"; then printf 'anr'; return 0; fi
  if grep -q "Ln [0-9]*, Col [0-9]*" "$f"; then printf 'editor'; return 0; fi
  if grep -qi "Don.t show this again\|Welcome to KeyPort\|Get started" "$f"; then printf 'welcome'; return 0; fi
  # THE BANNER BEFORE THE PICKER: "Allow all files access" is the banner's own sentence, and it used to be in the picker's
  # alternation too, so a banner read as a picker and the step would have sent a folder-grant tap at a permission dialog.
  if grep -qi "Allow all files access\|allow access to manage all files\|all-files" "$f"; then printf 'banner'; return 0; fi
  if grep -qi "Folders look empty\|Use this folder\|Open from" "$f"; then printf 'picker'; return 0; fi
  if ! grep -q 'package=' "$f"; then printf 'dead'; return 0; fi
  printf 'unknown'
}

screen_state_sentence() { # $1 = a state from screen_state : the clause a row or a gate step carries
  case ${1:-unknown} in
    editor)  printf 'the editor is up' ;;
    welcome) printf 'the welcome overlay was still up, so the first-run setup never happened on this device' ;;
    picker)  printf 'the folder picker was up, so no project was open and the editor could not draw' ;;
    banner)  printf 'the all-files banner was up, so the project folder was never granted' ;;
    anr)     printf 'an ANR dialog was up, so the app under test was not the screen being read' ;;
    dead)    printf 'the dump held no package node at all, so the app was not on screen' ;;
    blank)   printf 'the dump was empty, so nothing was read' ;;
    *)       printf 'the screen was none of the shapes this reader knows (welcome, picker, banner, ANR, editor)' ;;
  esac
}

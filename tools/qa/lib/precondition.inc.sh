#!/usr/bin/env bash
# One predicate for "this row could not see its subject".
#
# A row that cannot reach the feature measures nothing, so it must never write PASS or FAIL about it. The row scripts
# paste PRECONDITION_NOT_ESTABLISHED into the evidence cell; the emitter reads it back and writes NO-SIGNAL with the
# reason instead. The predicate lives here, once, so a new row cannot invent a second spelling of it.
PRECONDITION_NOT_ESTABLISHED="PRECONDITION NOT ESTABLISHED"
precondition_unmet() { # $1 = a row's evidence cell. Returns 0 when that cell says the precondition was not established.
  case "$1" in
    *"$PRECONDITION_NOT_ESTABLISHED"*) return 0;;
  esac
  return 1
}

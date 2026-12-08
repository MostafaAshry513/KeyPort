#!/usr/bin/env bash
# One predicate for "this row could not see its subject".
#
# A row that cannot reach the feature measures nothing, so it must never write PASS or FAIL about it. The row scripts
# paste PRECONDITION_NOT_ESTABLISHED into the evidence cell; the emitter reads it back and writes NO-SIGNAL with the
# reason instead. The predicate lives here, once, so a new row cannot invent a second spelling of it.
#
# The shape to avoid, because it shipped once: commit 3cc6ca6f documented that dismiss_welcome "returns its exit code as
# the answer, prints nothing on stdout" and then had every caller write PRE=$(dismiss_welcome ...) and test [ "$PRE" = 0 ].
# The contract and its use disagreed in the same function, so the guard was always false and seven rows redded on every
# build forever. A guard is only a guard when a run can show it passing: if the value a caller reads is not the value the
# helper produces, the row measures nothing and nothing in the ledger says so.
PRECONDITION_NOT_ESTABLISHED="PRECONDITION NOT ESTABLISHED"
precondition_unmet() { # $1 = a row's evidence cell. Returns 0 when that cell says the precondition was not established.
  case "$1" in
    *"$PRECONDITION_NOT_ESTABLISHED"*) return 0;;
  esac
  return 1
}

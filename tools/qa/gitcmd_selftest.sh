#!/usr/bin/env bash
# Self-test for the gitcmd_rows.sh row predicates. No device, no sshd, no git: it feeds the predicates the strings the
# rows would have read and requires each one to answer both ways.
#
# WHY. Every verdict in gitcmd_rows.sh is a string comparison against what the server printed, and a comparison that can
# only ever answer "yes" turns a broken list into a green row. This test fixes the "no" answers: a line that is not in
# the dump, a header that counts something other than the server's commits, a list printed backwards, a document that
# never opened. It also checks that the line format the predicate copies is still the format MainActivity renders, so a
# change there reds here rather than silently making the device row compare against a shape the app stopped printing.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
export GITCMD_PREDICATES_ONLY=1
# shellcheck disable=SC1090
. "$HERE/gitcmd_rows.sh" selftest /tmp/gitcmd-selftest-out
fails=0; n=0
ck() { n=$((n+1)); if [ "$2" = "$3" ]; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s: want %s got %s\n' "$1" "$3" "$2"; fails=$((fails+1)); fi; }

L=$(gitcmd_line ab12cd3 2026-01-03 qa "second commit GITCMD42")
# SABOTAGE=1 flips this case's expectation, so mutation_harness.py --switches can prove this file is able to fail. A
# self-test that cannot be made to fail is not testing anything, and this file is asked that question on every host run.
WANT_LINE="ab12cd3 2026-01-03 qa: second commit GITCMD42"
if [ "${SABOTAGE:-0}" = 1 ]; then WANT_LINE=__sabotaged__; fi
ck "line format is '<hash> <date> <author>: <subject>'" "$L" "$WANT_LINE"
ck "the line in the dump is a match" "$(gitcmd_line_ok 1 "$L")" 1
ck "the line missing from the dump is not a match" "$(gitcmd_line_ok 0 "$L")" 0
ck "an empty expectation never matches, however many nodes the dump has" "$(gitcmd_line_ok 3 "")" 0
ck "a header naming the server's count matches" "$(gitcmd_count_ok '2 commits (Enter shows the commit)' 2)" 1
ck "a header counting something else does not" "$(gitcmd_count_ok '2 commits' 3)" 0
ck "no header at all does not" "$(gitcmd_count_ok '' 2)" 0
ck "newest before older is the order" "$(gitcmd_order_ok 12 40)" 1
ck "older before newest is not" "$(gitcmd_order_ok 40 12)" 0
ck "a missing older row is not an order" "$(gitcmd_order_ok 12 '')" 0
ck "a missing newest row is not an order" "$(gitcmd_order_ok '' 40)" 0
ck "the document named after the hash was opened" "$(gitcmd_title_ok 1)" 1
ck "a commit that landed: message, count, clean tree, line in HEAD" "$(gitcmd_commit_ok 'gitcmd commit GITCMD43' 'gitcmd commit GITCMD43' 3 3 0 1)" 1
ck "a different subject than the one typed is not the commit" "$(gitcmd_commit_ok 'other' 'gitcmd commit GITCMD43' 3 3 0 1)" 0
ck "a count that did not move is not a commit" "$(gitcmd_commit_ok 'm' 'm' 2 3 0 1)" 0
ck "a change left in the working tree is not the commit" "$(gitcmd_commit_ok 'm' 'm' 3 3 1 1)" 0
ck "the appended line missing from HEAD is not the commit" "$(gitcmd_commit_ok 'm' 'm' 3 3 0 0)" 0
ck "an empty subject never matches" "$(gitcmd_commit_ok '' 'm' 3 3 0 1)" 0
ck "an amend of the message: subject replaced, count still, tree and previous commit the same" "$(gitcmd_amend_ok 'new' 'new' 3 3 aaa aaa old old)" 1
ck "an amend that appended a commit moved the count" "$(gitcmd_amend_ok 'new' 'new' 4 3 aaa aaa old old)" 0
ck "an amend that rewrote the tree is not a message amend" "$(gitcmd_amend_ok 'new' 'new' 3 3 bbb aaa old old)" 0
ck "an amend that changed the commit before HEAD is not a message amend" "$(gitcmd_amend_ok 'new' 'new' 3 3 aaa aaa other old)" 0
ck "an amend with the old subject still recorded is not the amend" "$(gitcmd_amend_ok 'old' 'new' 3 3 aaa aaa old old)" 0
ck "a ref that is gone" "$(gitcmd_ref_ok 0 0)" 1
ck "a ref that is still there is not gone" "$(gitcmd_ref_ok 1 0)" 0
ck "a ref counted differently from what was asked does not match" "$(gitcmd_ref_ok 2 1)" 0
ck "an unreadable ref count never matches" "$(gitcmd_ref_ok '' 0)" 0
ck "the app wrote the line this case is about" "$(gitcmd_logline_ok 1)" 1
ck "no line is not the line" "$(gitcmd_logline_ok 0)" 0
ck "an undo that kept the work: count down one, HEAD is the previous commit, something staged, same bytes" "$(gitcmd_undo_ok 2 2 prev prev 1 aaa aaa)" 1
ck "an undo that left the count alone is not the undo" "$(gitcmd_undo_ok 3 2 prev prev 1 aaa aaa)" 0
ck "an undo that landed on another commit is not the undo" "$(gitcmd_undo_ok 2 2 other prev 1 aaa aaa)" 0
ck "an undo with nothing staged lost the work" "$(gitcmd_undo_ok 2 2 prev prev 0 aaa aaa)" 0
ck "an undo that changed the file is a --hard, not this" "$(gitcmd_undo_ok 2 2 prev prev 1 aaa bbb)" 0
ck "an apply that kept the entry and brought the work back" "$(gitcmd_stash_apply_ok 1 1 1 1)" 1
ck "an apply that took the entry with it is a pop" "$(gitcmd_stash_apply_ok 0 1 1 1)" 0
ck "an apply that changed nothing brought nothing back" "$(gitcmd_stash_apply_ok 1 1 0 1)" 0
ck "an apply the app never reported the applied case for" "$(gitcmd_stash_apply_ok 1 1 1 0)" 0
ck "no such document is not an open" "$(gitcmd_title_ok 0)" 0

# The format the predicate copies must still be the one the app renders (MainActivity.gitLogList()).
# the app renders this shape in more than one list (the log list uses `c`, another uses `it`); the log one is what
# the predicate copies, so the check looks for that form among them rather than at the first match.
FMT=$(grep -o 'hash.take(8)[^"]*' "$HERE/../../app/src/main/kotlin/app/keyport/ide/MainActivity.kt")
ck "the app still renders '<hash> <date> <author>: <subject>'" "$(printf '%s' "$FMT" | grep -c 'date} ${c.author}: ${c.subject')" 1

printf '\n%d checks, %d failed\n' "$n" "$fails"
[ "$fails" = 0 ] || exit 1

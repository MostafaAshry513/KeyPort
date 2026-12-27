#!/usr/bin/env python3
"""The control-build matrix, and the rules an entry has to satisfy.

Every leg of .github/workflows/qa-control-builds.yml is one entry here: which row script runs, on which tree, with
which mutation, which guard the mutation needs, and what the leg must produce. The matrix lives in a script rather
than in the workflow so that it can be tested, because this file decides whether every other leg is right.

expect is '<kind>:<n>', and n is a REQUIRED PASS COUNT, not a FAIL count:

  green:8   eight rows must pass, so a leg where seven of them measured nothing cannot pass on the strength of the
            eighth.
  red:1     at least one row failed AND at least one still passed. That pair is what tells a mutation which reached
            its row from a mutation which broke the build.
  fixture:ID=PASS[,ID2=PASS]
            the mutation CREATES the precondition the row measures, so the row's evidence is a resonance and not a
            flip: on the clean tree the row abstains (NO-SIGNAL, the state it measures does not exist), and on the
            mutant it PASSES because the state is now there. The clean half is a separate entry for the same script
            with no patch, and it must name the same rows NO-SIGNAL - `fixture:` states the mutant half and this
            file refuses the pair when the other half is missing, when it names the row as anything but NO-SIGNAL
            (the row was already answering, so the mutation is not what made it answer), or when it does not name
            the row at all. The ids are named rather than counted for the same reason red:0 had to become named: a
            count cannot say which row resonated, and the pair cannot be checked without the id.
            WHAT THIS SHAPE DOES NOT PROVE: that the mutation is the only way to reach the state, and that the row
            abstains on the clean tree for the reason the entry believes. A row that abstains for an unrelated
            reason is caught only by its own NO-SIGNAL token, which is a different check with its own vocabulary.

The column used to be additive: an entry without a number defaulted to "green", which asserts at least one PASS row
and no FAIL row. A mutation leg carrying that default can only ever fail for the wrong reason - run 47731554163 did,
with "1 row(s) failed on a build that was expected to pass them" - and a green leg with eight rows could come back
green on the strength of one of them. Both happened on the same night, to two different owners, which is why the
default is gone: an entry with no number is now refused by name.

Usage: control_matrix.py [--only SCRIPT] [--skip-mutations] [--ref TREE] [--out GITHUB_OUTPUT] [--self-test]
"""
import argparse
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from control_assert import STATUSES, parse_rows_expect, declared_population  # noqa: E402  (same directory, run as a script)

# script, patches, guards, why_no_guard, ref, expect
# ref names the tree an entry was written for; empty means any tree that carries its files. A dispatch runs only
# the entries written for its own ref, so a main dispatch cannot be judged by a branch's files and a branch dispatch
# cannot quietly skip one of its own entries.
# A hold that is deliberate, with the reason it is deliberate and the condition that ends it.
#
# A ref whose files are ALL on this tree is a stale ref to ref_lint - the landing defect, a row that stops existing
# with nothing saying so. That rule is right for a row that arrived with its ref still set by accident. It is wrong for
# the one case where the leg's designed outcome on this tree is a guaranteed red for a row defect that is being
# replaced: skipping it is the decision, and a green dispatch that silently skipped it would be the same silence the
# rule exists to end. So the hold states itself here, ref_lint prints every entry with its reason on every run, and an
# entry here that matches no held entry is a defect - the list cannot rot into a set of excuses.
#
# Keyed by (script, patches) exactly as the entry spells them.
HOLDS = {
    # EMPTY, and this is the commit the one entry named. It held (python_lsp_rows.sh, python-lsp-off.patch) because
    # main's row() inverts under LSP_OFF and writes PY1-CTRL..PY7-CTRL PASS, so no row could go red on the mutation
    # it exists for (GATE 17: run 47741284177, nine PASS and "no row went red"). Its ENDS WHEN test was
    # `git merge-base --is-ancestor 1e4fb6b1257a31106ad9e11a175eb54fe1ea365a origin/main`, and the entry required the
    # landing commit to delete it together with the ref in ENTRIES. This is that commit: the branch it lands carries
    # the re-cut's rows, and the lsp-off leg measured 3 PASS / 9 FAIL on 6d159da4d - the mutation redding rows
    # instead of inverting them. Until this lands on main the test still exits 1, which is why the deletion travels
    # with the re-cut and not before it.
}

ENTRIES = [
    # THE QUICK-OPEN RANKING LEG. FuzzySearch decides the order of the Ctrl+P list and nothing in the suite asserted it:
    # the only fuzzy-named row types into a Python buffer and measures jedi's subsequence matching, and no script read
    # the scorer's own line, so a scorer that offered everything and sorted by length passed every row in the tree.
    # fuzzy-rank-by-length.patch is that scorer: the query neither filters nor scores and the list is ordered by length.
    # Nothing throws and the palette still opens, so the control build is the palette as it was before fuzzy matching.
    # MEANT TO RED: ACCEPT-PALETTE-RANK, whose fixture makes the two behaviours disagree - "ma" is a subsequence of
    # MainActivity.kt only, while alpha.txt is the shortest name in the folder and matches nothing, so a length sort puts
    # the decoy first and the ranking scorer puts the expected file first and offers the decoy not at all.
    # MUST STAY GREEN: ACCEPT-PY-FUZZY, which measures jedi's subsequence matching inside a Python buffer and never
    # touches this scorer. If that reds too, the mutation reached a mechanism it was not aimed at.
    ('completion_ime_rows.sh', 'tools/qa/mutations/fuzzy-rank-by-length.patch', 'FUZZY_RANK_OFF=1', '',
     '',
     'red:1'),

    # THE COMMENT TABLE LEG. The comment chord had rows and no mutation, so F13-RB-CMT could be shown to fail only
    # against old code - the same defect the signature bar had. comment-off.patch makes CommentSyntax.linePrefix answer
    # nothing, which is the state every Ruby file was in before the table learned source.ruby: nothing throws and the
    # file still opens, so the control build is a regression rather than a sabotage.
    # MEANT TO RED: F13-RB-CMT, the row that types Ctrl+/ in a .rb file and reads the prefix back out of the saved bytes,
    # with F13-RB-TOGGLE following it because it presses the same chord twice.
    # MUST STAY GREEN: F13-RUBY, which asserts the grammar resolved and never touches the comment table. If that reds
    # too the mutation reached a mechanism it was not aimed at, and the leg would stop saying anything about either row.
    ('f13_grammar_rows.sh', 'tools/qa/mutations/comment-off.patch', 'COMMENT_OFF=1', '',
     '',
     'red:1'),

    # THE JEDI PATH LEG, and the first control leg for the in-process Python completer: until this, no mutation touched
    # completer.py or PythonCompletion.kt, so the two signature rows the lane landed could be shown to fail only against
    # old code and never against a build the gate produced. The mutation is the build that SHIPPED between the root patch
    # and the real-path patch - pathForJedi back to the tab's name, the project root untouched - so the control build is a
    # regression rather than a sabotage, and the pair it must produce is the point: MEANT TO RED: ACCEPT-PY-SIG-PATH, the
    # row whose module lives beside the file in a subfolder and which only the real path can reach. MUST STAY GREEN:
    # ACCEPT-PY-SIG-ROOT, whose module is at the project root and which the root alone answers - if that one reds too, the
    # mutation reached a mechanism it was not aimed at and this leg stops saying anything about either row. The script
    # writes ACCEPT-PY-SIG-CTRL on this build to state that pair as one sentence; the two rows keep their own verdicts.
    ('completion_ime_rows.sh', 'tools/qa/mutations/jedi-path-off.patch', 'JEDI_PATH_OFF=1', '',
     '',
     'red:1'),

    # THE FOLDER-OPEN LEG. "File: Open Folder" is the app's only way to be given a project and nothing measured it:
    # the subfolder scripts reach the picker as setup and measure the switch that follows. folder-open-noop.patch makes
    # openFolder() return before the workspace exists, so the picker still opens and nothing becomes the project -
    # FO-OPEN red (no sidebar name, no tree) and FO-FILE red (no row to open). FO-OPEN-CTL keeps passing, because it
    # judges the tree reader on three literal screens; that PASS is the "at least one still passed" half of red:1, and
    # without it a leg where every row failed could not tell a mutation that reached its rows from a build that never
    # got to them.
    # THIS LEG IS THE MUTATION PROOF, NOT THE COVERAGE. It runs the script on a build that is meant to fail, so it says
    # the rows can go red and says nothing about the real build; the green producer that measures an unmutated APK is a
    # separate leg the fix owner wires, and until it exists FO-OPEN's PASS is earned only where someone runs the script
    # by hand. wf_lint counts this leg as reachability, which is why folder_open_rows.sh is not on the baseline.
    # WHY_NO_GUARD, stated rather than left blank, because the leg applies a patch and a patched leg that names neither
    # a guard nor a reason is refused before it runs. No row is inverted here: the mutation makes openFolder() return
    # before the workspace exists, which is the app's own no-op and needs no environment flag. MEANT TO RED: FO-OPEN (no
    # sidebar name, no tree) and FO-FILE (no row to open). COLLATERAL, and named so a reader does not mistake it for
    # evidence about the mutation: every F03-TREE-KB row has the project as its subject, so a build with no project has
    # no tree to show, focus, move in, expand or hide - SHOW, FOCUS and HIDE red on rows they cannot find, and MOVE,
    # ENTER and EXPAND write NO-SIGNAL naming the missing focus marker, because the mutation removed their subject and
    # not their behaviour. FO-OPEN-CTL keeps passing on the three literal screens, which is the "at least one still
    # passed" half of red:1.
    # THE FIRST RULE-KEYED LEG. logtag was the biggest lever in the matrix and the only one with no leg at all: it was a
    # patch, so it had to be re-cut three times in one night, and the re-cuts were the only thing that ever ran it. As a
    # rule it is applied by name, and this leg gives it a consumer that reads the tag as PROOF rather than as a
    # precondition: ACCEPT-ROTATE-POPUP asserts a popup-hide line with reason=layout-change after the rotation, and every
    # popup-hide line is logged under "KeyPort". Retagged, the line never appears, and the row cannot pass on absence -
    # it names the hide it did not see. A row that only read the tag as a NO-SIGNAL precondition would be turned into
    # NO-SIGNAL by the mutation, which proves nothing about whether the row can red.
    # THE FIRST UNIT-TEST LEG. Its subject is a named JUnit class rather than a row script, because that is what notices
    # this mutation: DiagnosticsDispatchTest.aRealJsonFileGetsAJsonDiagnostic asserts that a real TextMate scope still
    # reaches a checker, and the rule makes Syntax.check resolve no scope at all. unit_test_rule_leg.py runs the class on
    # the clean tree and under the rule in one run and requires PASS then FAIL, so a class that was already red cannot be
    # read as this mutation's red, and an abstention (no JVM harness, a build failure) is exit 3 rather than a pass.
    # The echo in closure_redcheck.sh named DiagnosticsCoverageTest, which is not in the tree at all; the class that
    # actually fails is the one named here.
    ('unit:app.keyport.ide.DiagnosticsDispatchTest', 'rule:diagnostics-dispatch', '',
     'no guard: the rule makes Syntax.check resolve no scope, which needs no environment flag and no build variant. MEANT '
     'TO FAIL: DiagnosticsDispatchTest.aRealJsonFileGetsAJsonDiagnostic, whose subject is Diagnostics.check over a real '
     '"source.json" scope. This leg has no rows and no PASS half - it asserts both directions itself, on the same class, '
     'in one run.', '', 'red:1'),
    ('merged_flip_rows.sh', 'rule:logtag', '',
     'no guard: the mutation retags every Log.<x>("KeyPort") call in the tree to ("KPort"), which needs no environment '
     'flag and no build variant. MEANT TO RED: ACCEPT-ROTATE-POPUP, whose evidence is a popup-hide line carrying '
     'reason=layout-change - with the tag retagged that line is never written, so the row reports the hide it did not '
     'see instead of passing on a line it could not find. COLLATERAL: any row in this script that waits for a popup-hide '
     'witness reads the same absence; the rows that judge a screenshot or a status line are unaffected. This leg proves '
     'the rule has a consumer, not that every tagged line has a reader.',
     'the rule is the mutation: a line-keyed patch for this construct had to be re-cut three times in one night, and '
     'each re-cut existed only because the code around it moved. The rule does not move.', 'red:1'),
    ('folder_open_rows.sh', 'tools/qa/mutations/folder-open-noop.patch', '',
     "no row is inverted, so no guard exists: the mutation makes openFolder() return before the workspace is built, "
     "which is the app's own no-op and needs no environment flag. MEANT TO RED: FO-OPEN and FO-FILE. COLLATERAL: every "
     "F03-TREE-KB row loses its subject with the project - SHOW, FOCUS and HIDE red, MOVE, ENTER and EXPAND write "
     "NO-SIGNAL naming the missing focus marker - so those verdicts say nothing about the mutation. FO-OPEN-CTL still "
     "passes, which is the at-least-one-still-passed half of red:1", '', 'red:1'),
    # Eleven rows on the re-cut: PY0 by res, PY1..PY7 by row(), PY2N, PY4C and PY6C, and PYCTL is LSP_OFF-only.
    # This was green:8 on main (PY0, PY1..PY7), and the commit that lands the re-cut moves it, as this comment said it
    # would. Population: the seam run on 6d159da4d measured 11 PASS, 0 FAIL, 0 NO-SIGNAL, 2 harness rows.
    ('python_lsp_rows.sh', '', '', '', '', 'green:11'),
    # THE REFUSAL PATH, AS A LEG. env-guard-broken makes the include ignore ENV_SIM, so on a healthy runner the KVM
    # check passes, no PRECONDITION row is written, and the assert refuses with "the simulation did not apply" -
    # which is the only way to show that a starved leg is refused instead of counted. Its expect says so: refused
    # with that sentence is green, and the leg reds if the gate ever stops refusing or refuses for another reason.
    # (It was precondition:ENV-KVM for one dispatch, which made it a permanent red inside a suite that has to be
    # able to signal.) What stops it going green when the patch misses the tree is mutation_provenance.py, which
    # fails the leg before the build if the broken guard is not in it.
    ('f19_pair_rows.sh', 'tools/qa/mutations/env-guard-broken.patch', 'ENV_SIM=nokvm', '', '',
     'refused:ENV-KVM:expected PRECONDITION on ENV-KVM and got PASS - the simulation did not apply'),
    # A count, not a named expectation. If this becomes rows:, the names are PY1..PY7:
    # main's inverting row() writes PY1-CTRL..PY7-CTRL and dev E's re-cut does not, so
    # the corrected spelling has to be pinned to the re-cut ref, or a name mismatch
    # will look like a row that stopped existing.
    #
    # WAS PINNED TO THE RE-CUT, and the reason was GATE 17 rather than taste: on main the row() helper inverts under
    # LSP_OFF and writes PY1-CTRL..PY7-CTRL, so every inverted row came back PASS and no row could go red on the
    # mutation it exists for. Run 47741284177 measured that: nine PASS rows and "no row went red", red on the assert
    # for a defect in main's rows, not in the product. The re-cut (eeb87ffb/1e4fb6b, the rows that stop inverting) is
    # what this branch lands, so the pin and the hold in HOLDS are deleted in this commit together, as both texts
    # required. An entry still naming a tree other than the one it is read on, with its files present, is a defect in
    # ref_lint - so leaving the ref would red main's own host job the moment this landed.
    ('python_lsp_rows.sh', 'tools/qa/mutations/python-lsp-off.patch', 'LSP_OFF=1', '',
     '', 'red:1'),
    # red:1 is a floor, not an equality: the mutation reds at least one row and the leg still measures
    # something. What a floor cannot say is which row, so each of these two states the row it is MEANT to
    # red as intent rather than as an assertion - the run reports the actual red set beside it, and a
    # difference is a finding about the mutation, not a reason to loosen the expect. On 19311eb17 the
    # shapes were already wrong in a way that matters: rename-half redded none of its own rows, and
    # format-reflow redded PY4C, which is the control for rename and has nothing to do with formatting.
    # rename-half is gone: it applied one of the three edits it assumed a rename carries, and pylsp sends one edit
    # over the whole document, so it was identity and could never red anything. rename-noop replaces it.
    ('python_lsp_rows.sh', 'tools/qa/mutations/rename-noop.patch', '',
     'the mutation makes the rename produce nothing; no row is inverted, so no guard exists. MEANT TO RED: PY4, the '
     'row that asserts the saved file holds greet x0 and welcome x3, and PY4C, the control that requires the rename '
     'to change the file and then restore it - a rename that does nothing fails both, and both are the mutation doing '
     'its job rather than collateral. PROVENANCE: this leg is reported with its mutation_provenance line quoted '
     'beside the count, because the mutation it replaced was identity - pylsp sends one whole-document edit, so '
     'take(1) kept the only edit there was - and a count without that line is how that went unnoticed for a run.',
     '', 'red:2'),
    ('python_lsp_rows.sh', 'tools/qa/mutations/format-reflow.patch', '',
     'the mutation changes what PY6C measures; no row is inverted, so no guard exists. MEANT TO RED: PY6 or '
     'PY6C, the rows that measure formatting (intent, not assertion)',
     '', 'red:1'),
    # The terminal row script, with no mutation: its green leg is the population gate. pty_rows.sh declares 16
    # PASS-capable rows through res and 5 MANUAL rows through resm (21 in all, measured on both of the 2026-12-07
    # builds, run 47862873580 and 47867067733). green:16 is the res rows; green:21 would be unsatisfiable because a
    # MANUAL row can never pass, and an unsatisfiable gate is one people learn to ignore. A row lost from the script
    # drops the PASS count below 16 and reds this leg.
    ('pty_rows.sh', '', '', '', '', 'green:16'),
    ('r05_copy_rows.sh', '', '', '', '', 'green:1'),
    ('r05_copy_rows.sh', 'tools/qa/mutations/term-copy-off.patch', 'COPY_OFF=1', '', '', 'red:1'),
    # The named form, and the reason it exists: a count cannot say what each row is supposed to do. green:3 states
    # three PASS rows and says nothing about the fourth; naming all four says what the leg means. A row named here
    # and never written is a defect, which is the other thing a count cannot notice.
    # R03-DELOPEN-SAY is named PASS from 006a918 on: it was a resm (MANUAL) until the app's post-delete sentence
    # turned out to be the editor's status line and therefore in the accessibility tree. A row that moves from MANUAL
    # to an assertion has to move here too, or this entry would keep excusing a row that now has a verdict.
    # The branch landed, so the hold is gone: the ref named kp-r03-tab-rows while the script was only there.
    # Leaving it would make control_matrix skip the leg on every main dispatch and nothing would fail.
    ('r03_tab_rows.sh', '', '', '', '',
     'rows:R03-TABRENAME=PASS,R03-EXPAND=PASS,R03-DELOPEN=PASS,R03-DELOPEN-SAY=PASS'),
    # THE NAME IS ABOUT THE TREE OPERATIONS, NOT THE PATCH. tree-noop makes rename, delete and refresh do nothing;
    # it changes three real things (two early returns and an emptied expanded set), and a patch that changed nothing
    # would be the rename-half mistake again - an identity mutation whose green reads as evidence. rename-half cost
    # us a night, so the name that reads like a no-op says what it is here.
    # red:0, AND ITS DERIVATION. The leg's table is four rows and all four are measured from 006a918 on: R03-TABRENAME,
    # R03-EXPAND, R03-DELOPEN and R03-DELOPEN-SAY, each a res. The mutation reds each of them directly - the fourth
    # follows the third, because a build that does not delete cannot say that it deleted and kept the tab - so the
    # build produces 4 FAIL and 0 PASS, and the script's own TREE_NOOP guard states the same population before the
    # assert ever sees it: reds=4 and green=0, or it exits 1 with "a row that still passes on the tree-noop build
    # cannot go red on the bug it claims to catch". red:0 is the count that says exactly that, and it is the only
    # count that does: red:3 would pass a leg where one row stayed green and the other three red, which is the shape
    # this mutation exists to make impossible.
    # THE EXPECT IS NAMED, and it had to become named. red:0 means every measured row in the results file must red,
    # and that was true when this script was four rows all about the tree. It has two rows about the all-files
    # permission flow above them now (AF-FIRSTOPEN, AF-FIRSTOPEN-EXPLAIN), and the tree-noop mutation does not touch
    # that flow: on run 47887574141 all four R03 rows went red exactly as claimed and the leg still failed with
    # "2 row(s) still passed", which is a true statement about the file and a false one about the mutation. Naming all
    # six says the whole table: the four tree rows red, and the two permission rows stay green - so a mutation that
    # broke the build broadly would red them and fail this leg.
    # THE GUARD IS TREE_NOOP=1, and it is not there to invert anything. The patch reds each row directly, so no
    # inversion is needed - but this script ends on "if grep -q '| FAIL |' results.md; then exit 1", which is right
    # for a gate and fatal for a mutation leg: the job dies at the script's exit before control_assert can rule on
    # whether the reds were the right reds. Run 47889759406 is that: the rows came back exactly as this entry names
    # them (four FAIL, two PASS) and the leg failed with "The process '/usr/bin/sh' failed with exit code 1".
    # TREE_NOOP=1 makes the script pass only when all four R03 rows red and none of them passes, which is the same
    # claim this entry states, checked one layer down before the assert sees it.
    # The patch itself: three hunks, one per row (treeRename early return, treeDelete early return, refresh drops
    # the expanded set); each reds its own row directly, so there is nothing to invert - the guard is for the
    # script's own exit, not for the patch.
    ('r03_tab_rows.sh', 'tools/qa/mutations/tree-noop.patch', 'TREE_NOOP=1', '',
     '', 'rows:AF-FIRSTOPEN=PASS,AF-FIRSTOPEN-EXPLAIN=PASS,R03-TABRENAME=FAIL,R03-EXPAND=FAIL,'
          'R03-DELOPEN=FAIL,R03-DELOPEN-SAY=FAIL'),
    # The terminal's visible text, read off the pane's own accessibility node. The twin must be all
    # green; the mutated build must come back with TXT0-TXT5 RED and TXT-OPEN/TXT-ROUTE still green,
    # and the script's own accounting (tt_bad, EXPECT=notext) decides that, so a green here is not a
    # misread. (A qa-multi wrapper for this control, which cannot carry an environment, was retired:
    # these two entries are the control.)
    # green:8 AND red:2, NOT THE DEFAULTS. These two entries carried no expectation column until run 47731524776, and
    # the default green:1 read the mutated leg as "a build expected to pass" - six FAIL rows, step 18 red, on a leg
    # whose rows were exactly right. green:8 says every one of the eight rows measured; red:2 says the mutation reds the
    # six text rows while TXT-OPEN and TXT-ROUTE still pass - those two passing on BOTH legs is what makes them a
    # control and not evidence, so they are the two this leg requires and the six are the ones it forbids.
    # No ref on these two: the script and its mutation patch landed on main with dev F, so a ref naming their branch
    # would skip them on every main dispatch and nothing would report their absence - which is what ref_lint caught
    # when it read 6 holds instead of 4.
    ('term_text_rows.sh', '', '', '', '', 'green:8'),
    ('term_text_rows.sh', 'tools/qa/mutations/terminal-text-off.patch', 'EXPECT=notext', '',
     '', 'red:2'),
    # Touch scrolling in the terminal: the rows swipe the pane and read the visible region off its own node. The
    # mutation removes the gesture detector from onTouchEvent, so the finger reaches the pane and the buffer never
    # moves - and a row that could not see that would be a row that measures nothing. Both rows must red on the
    # mutated build and both must pass on the fix tree, which is why the two entries are a pair rather than one.
    ('term_scroll_rows.sh', '', '', '', '', 'green:2'),
    # EXPECT=noscroll is a guard, not a second judge: the script refuses a PASS on the mutated build, so a row that
    # kept passing there is reported rather than counted. The mutation inverts nothing - it removes the gesture from
    # onTouchEvent, so both rows red on their own evidence.
    ('term_scroll_rows.sh', 'tools/qa/mutations/touch-scroll-off.patch', 'EXPECT=noscroll', '',
     '', 'rows:TERMSCROLL-DOWN=FAIL,TERMSCROLL-UP=FAIL'),
    # Job control in the local shell: does ash have a controlling terminal. There is no patch that takes job control
    # away honestly - it is a property of the pty the termux JNI builds and of the shell's stdin, not a code path in
    # this tree that can be inverted - so this leg carries no mutation and says why instead of inventing one. Its red
    # is the product's: a shell without a controlling terminal prints "jobs: not found", which is the shape the
    # predicate's selftest already covers.
    ('term_jobs_rows.sh', '', '', 'no mutation exists that removes job control without faking the pty or the shell: '
     'it is the termux JNI that makes the slave the controlling terminal, and a patch to this tree cannot change that '
     'without also changing what the row reads', '', 'green:3'),
    # The applets a session needs, run on a device rather than linked in a bundle. No mutation: taking an applet away
    # means rebuilding busybox, and a patch to this tree cannot do it. Its red is the product's - a PATH without the
    # applet directory, a noexec mount or a SELinux denial all show as "not found" or "Permission denied", which the
    # predicate's selftest already covers.
    ('term_applets_rows.sh', '', '', 'no mutation exists in this tree: removing an applet means rebuilding the BusyBox '
     'binary, which a patch here cannot do, and the failure the row exists for - a PATH without the applet directory, '
     'a noexec mount, a SELinux denial - is a property of the device, not of a code path a patch can invert', '',
     'green:3'),
    # Run on a LOCAL file. The pair is the point: the fix tree must run the edited buffer, and the mutated tree -
    # localRunner returning null - must refuse, so a row that passed there would be reading the terminal rather than
    # the feature.
    ('term_run_local_rows.sh', '', '', '', '', 'green:1'),
    # EXPECT=norun is a guard, not a second judge: the run refuses with the reason the feature prints, so the row reds
    # on its own evidence, and a row that still passed there is reported rather than counted.
    ('term_run_local_rows.sh', 'tools/qa/mutations/local-run-off.patch', 'EXPECT=norun', '',
     '', 'rows:TERM-RUN-LOCAL=FAIL'),
    # The terminal follows the one text-size setting, and the shell is told when it does. The pair matters: the fix
    # tree must shrink the tty's columns, and the mutated tree - setTextSize doing nothing - must not.
    ('term_zoom_rows.sh', '', '', '', '', 'green:1'),
    ('term_zoom_rows.sh', 'tools/qa/mutations/term-zoom-off.patch', 'EXPECT=nozoom', '',
     '', 'rows:TERM-ZOOM=FAIL'),
    # THE PALETTE'S ROUTE TO A COMMAND THAT HAS NO KEY. A command with no default chord is reachable only from the
    # palette, and until the door reported, that route left no line at all: the entry's own lambda ran, so a rewired
    # entry and a door that stopped reporting looked exactly like a working palette. palette-run-off.patch puts the
    # palette back on `c.run()`, which is the state the row was written for - the command still runs and the screen
    # still changes, and the only thing missing is the line that says which command ran.
    # MEANT TO RED: PALETTE-REACH, which reads `keymap cmd-run=<label>` for every entry in the generated table.
    ('palette_reach_rows.sh', '', '', '', '', 'green:1'),
    ('palette_reach_rows.sh', 'tools/qa/mutations/palette-run-off.patch', 'EXPECT=norun', '',
     '', 'rows:PALETTE-REACH=FAIL'),
    # ONE PRESS IS HANDLED ONCE. Ctrl+P from the terminal runs its DOWN in the app-chord route, which flips the focus
    # to the palette mid-press, and the matching UP then arrives with focus=PALETTE. TERMCHORD-UP counts
    # `palette key ... action=1` lines because that is paletteKey's first effect: palette-up-off.patch lets the palette
    # answer non-DOWN events, so the UP reaches the handler and logs one. The screen would look the same - a plain P
    # only types a character into the query - which is why the row reads a log line and not the list.
    # MEANT TO RED: TERMCHORD-UP. The green half of this pair is deliberately absent: green:N is a required pass count,
    # and this script has eight rows of which two (CTRLC's capture, E's manual judge) can legitimately come back
    # NO-SIGNAL, so any N written here today would be a number nobody measured.
    ('term_chords_rows.sh', 'tools/qa/mutations/palette-up-off.patch', '', '',
     '', 'rows:TERMCHORD-UP=FAIL'),
    # The corrected F19 pair as it ships, on a branch cut from the tree under test. A control branch is never
    # cut from a historical branch that happens to carry the right script: the thing being mutated has to be
    # the thing that is correct. kp-f19-roundtrip was 80 commits behind main and still held the pre-fix encode
    # body, so its no-mutation leg would have redded for exactly the reason the mutation exists.
    # green:2 - both directions must pass. One PASS and one NO-SIGNAL is a leg that measured half of itself, and
    # run 47722575092 went green on exactly that before this column carried a count.
    ('f19_pair_rows.sh', '', '', '', '', 'green:2'),
    ('f19_pair_rows.sh', 'tools/qa/mutations/eol-force-lf.patch', '',
     'the mutation inverts nothing: encode writes LF whatever ending is asked for, so the forward row reds '
     'directly (3 0 0 against an expected 0 3 3) and the reverse row still passes (2 0 0)',
     '', 'red:1'),
    ('f19_pair_rows.sh', 'tools/qa/mutations/eol-force-crlf.patch', '',
     'the mutation inverts nothing: encode writes CRLF whatever ending is asked for, so the reverse row reds '
     'directly (0 2 2 against an expected 2 0 0) and the forward row still passes (0 3 3)',
     '', 'red:1'),
    # OPEN_OFF=1 skips the fixture open, so the forward row must report NO-SIGNAL naming the fixture rather than
    # the command, and the leg is green on the one PASS it can produce. It used to carry green:2 so that it would
    # come back red on the count, which made a leg whose designed outcome is a red job: a dispatch could never be
    # all green while it was honest. The count assertion is tested in control_assert --self-test instead.
    # OPEN_FAIL_ONCE=1 makes the forward open fail on purpose, so the retry path has to open the file for real.
    # The row must then PASS with "open retries: 1" in its evidence: a retry that has never fired is a retry
    # nobody has seen work, and this is the deterministic way to see it rather than waiting for the picker.
    ('f19_pair_rows.sh', '', 'OPEN_FAIL_ONCE=1',
     'the guard fails the first open on purpose, so the row must pass with open retries: 1 in its evidence and '
     'the leg must be green on green:2 - the retry is proven rather than declared',
     '', 'green:2'),
    # green:1, not green:2, and the number is the point: the guard skips the forward open, so that row is
    # NO-SIGNAL by design and this leg can never produce more than one PASS. An entry whose designed outcome is
    # a red job is a defect in the entry - it was green:2 for exactly that long. What the leg still proves is
    # that the precondition fires: one PASS, and a NO-SIGNAL row naming the fixture on the printed line. The
    # separate claim that green:2 goes red on one PASS plus one NO-SIGNAL belongs in control_assert --self-test,
    # where it is exercised in isolation; it is not something a leg that can only produce one PASS can show.
    ('f19_pair_rows.sh', '', 'OPEN_OFF=1',
     'the guard skips the forward open, so the forward row is NO-SIGNAL naming the fixture and the leg measures '
     'the one PASS it can produce; green:1 is all it can assert and the NO-SIGNAL row is on the printed line',
     '', 'green:1'),
    # The restore-path rows: a remote windows-1252 tab (R-ENC), and the local UTF-16LE tab whose charset and
    # BOM have to survive a kill (R-ENC-16LE-FILE-GONE, R-ENC-16LE-BOM-AFTER-RESTORE). They assert what
    # reached the file and the server, so they need no mutation - the defect they prove is on the restore
    # path and the fix is what makes them pass. The script's own gate exits 1 on a FAIL row and 2 on a row
    # that measured nothing, so the job goes red on both without this workflow having to look.
    # green:6 - the six rows this script declares must all pass on the fix tree. The number is dev B's, from
    # kp-enc-log-gate 05ba457, which stated it where the column used to be empty; an empty expect is a leg that
    # never says how much of itself measured, and this builder refuses one by name.
    ('restore_enc_rows.sh', '', '', '', '', 'green:6'),
    # The git-command rows (lane GIT BEYOND STATUS). The log list renders "<hash> <date> <author>: <subject>" per
    # commit, so GITCMD-LOG-NEWEST compares that line with what git prints in the fixture repo on the throwaway sshd,
    # and the list's header count with the server's own rev-list count - a structural number, never a literal.
    # green:19 - fixture, key, ssh, newest line, order, show-title, commit, both amend cases, the four branch-delete
    # cases, both undo cases, both stash cases, the failure document and the fetch differential must all pass.
    ('gitcmd_rows.sh', '', '', '', '', 'green:19'),
    # EXPECT=stub drops the subject field from parseLog, so the list renders "hash date author: " and the two rows that
    # read the subject red; the fixture, key, ssh and show-title rows still pass (red:4 is a floor of four PASS rows
    # beside at least one FAIL). A stub leg where nothing reds exits 1 in the script itself rather than reading as a
    # control.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-log-subject.patch', 'EXPECT=stub',
     'the mutation drops the subject from parseLog, so the list renders "hash date author: " with no subject: the '
     'newest-line and order rows red directly, and the sixteen rows that do not read the subject still pass',
     '', 'red:17'),
    # The commit leg. The mutation drops -a from the commit the palette row runs, so the message lands and the tracked
    # change stays in the working tree: GITCMD-COMMIT reads the subject, the count, the working tree and HEAD's copy of
    # the file on the server, and reds on the tree and on HEAD's copy while every other row still passes. No row is
    # inverted, so no guard exists.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-commit-no-all.patch', '',
     'the mutation drops -a, so the commit records the message and leaves the tracked change behind: GITCMD-COMMIT reds '
     'directly on the server reading (dirty entries after the commit, and the appended line missing from HEAD)',
     '', 'red:18'),
    # The amend leg. The mutation drops --amend, so the command appends a commit instead of rewriting HEAD: both amend
    # rows red on the count and on the commit before HEAD, and the published case also loses the app's own line about the
    # force push. Every other row still passes.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-amend-appends.patch', '',
     'the mutation drops --amend, so the row appends a commit: the count moves and the commit before HEAD changes, which '
     'GITCMD-AMEND and GITCMD-AMEND-PUSHED both read on the server; no row is inverted, so no guard exists',
     '', 'red:17'),
    # The branch-delete leg. The mutation turns the delete into a listing, so the ref is still in the repository: the two
    # rows that assert a ref is gone red directly, and the armed case still passes because it never deletes - which is the
    # point of that row. No row is inverted, so no guard exists.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-branch-delete-noop.patch', '',
     'the mutation runs branch --list instead of deleting, so the ref survives: GITCMD-BRANCH-DELETE, -FORCE and -UPSTREAM '
     'red on the server ref counts, while the armed row still passes because its claim is that nothing was deleted',
     '', 'red:16'),
    # The undo leg. The mutation turns --soft into --hard: the commit still goes and the count still moves, but the
    # change is discarded instead of staged and the file's bytes change, which is exactly what both undo rows read.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-undo-hard.patch', '',
     'the mutation makes the undo --hard, so the content it was supposed to keep is gone: both undo rows red on the staged '
     'entries and on the file md5, and every other row still passes; no row is inverted, so no guard exists',
     '', 'red:17'),
    # The apply leg. The mutation makes apply a pop, so the entry leaves the list: the apply row reds on the count it
    # requires to stay, and every other row still passes.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-stash-apply-pop.patch', '',
     'the mutation runs stash pop, so the entry is consumed: GITCMD-STASH-APPLY reds on the stash count it requires to '
     'stay at 1 while the change does come back; no row is inverted, so no guard exists',
     '', 'red:18'),
    # The drop leg. The mutation makes drop a listing, so the entry stays: the drop row reds on the count it requires to
    # fall to 0, and the armed press still passes because it never drops.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-stash-drop-noop.patch', '',
     'the mutation runs stash list instead of dropping, so the entry stays in the list: GITCMD-STASH-DROP reds on the '
     'count after the second press; no row is inverted, so no guard exists',
     '', 'red:18'),
    # The failure leg. The mutation puts the toast back in place of the document, so the failure leaves the screen with
    # nothing to read: the row reds on the document title and on the two log fields the document branch writes.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-failure-toast.patch', '',
     'the mutation restores the two-second toast in place of the document, so a failing command leaves no readable '
     'surface: GITCMD-FAILURE-DOC reds on the title and on the log line, and no row is inverted, so no guard exists',
     '', 'red:18'),
    # The fetch leg. The mutation turns fetch into a status call, so the remote-tracking ref never moves: the row reds on
    # the differential (behind stays 0) and on the panel line that would have had to say 1 behind.
    ('gitcmd_rows.sh', 'tools/qa/mutations/git-fetch-noop.patch', '',
     'the mutation runs status instead of fetch, so the remote-tracking ref stays stale: GITCMD-FETCH reds on the behind '
     'count and on the panel line; no row is inverted, so no guard exists',
     '', 'red:18'),
    # The git-command rows (lane GIT BEYOND STATUS). The log list renders "<hash> <date> <author>: <subject>" per
    # commit, so GITCMD-LOG-NEWEST compares that line with what git prints in the fixture repo on the throwaway sshd,
    # and the list's header count with the server's own rev-list count - a structural number, never a literal.
    # green:6 - fixture, key, ssh, newest line, order, and the show-title row must all pass.
    # EXPECT=stub drops the subject field from parseLog, so the list renders "hash date author: " and the two rows that
    # read the subject red; the fixture, key, ssh and show-title rows still pass (red:4 is a floor of four PASS rows
    # beside at least one FAIL). A stub leg where nothing reds exits 1 in the script itself rather than reading as a
    # control.
    # THE LEG THAT PROVES A MEMBER MAY EXIT 0 ON A RED ROW. bracket_rows.sh is one of the seven scripts that judged
    # their own reds until 764dc8c7 deleted those exits (pre-rewrite sha, tree-identical today at 71b0109b); without a
    # leg here the deletion has no proof, because every
    # other leg in this matrix belongs to a script that never carried the exit. bracket-off-target.patch rewrites
    # BracketTools.jumpTarget so a jump lands one character right of the caret, which is the mutation the four
    # BRACKET-JUMP rows exist to catch; the patch has been in tools/qa/mutations since the jump rows were written and
    # nothing ran it.
    ('bracket_rows.sh', 'tools/qa/mutations/bracket-off-target.patch', '', 'the mutation inverts nothing: jumpTarget returns a caret one character right of where the match is, so the row that asserts a landing on the same line reds directly. MEANT TO RED: BRACKET-JUMP-SAME, and MEASURED AT run 49665791102: it reds with "want detail=at=8:14, got detail=at=8:13" while BRACKET-JUMP-STRING and BRACKET-JUMP-COMMENT still PASS - this entry first claimed all three red and the leg disproved it, so the claim is withdrawn rather than repeated. BRACKET-JUMP-NONE asserts that a jump with no match does nothing and the mutation leaves the null return alone, so it stays green. red:3 is a floor of THREE PASS ROWS beside at least one FAIL (control_assert reads red:<n> as a required PASS count, not a FAIL count, which this entry also had wrong), and the leg measured 11 PASS and 1 FAIL.', '', 'red:3'),
    # THE HUNK-STAGING STUB ARM, which is what R11A-CTL-PANEL and R11A-CTL-PALETTE exist for and had never had: no
    # patch in tools/qa/mutations touched stageHunks, so the two controls could only be run by hand against a build
    # nobody had. stage-whole-file.patch drops the GitPatch.select() call, so the single press that stages the block
    # under the view stages every hunk of the file instead - the defect the two controls describe.
    # EXPECT=stub is the script's own arm, not a mutation guard: the same steps run, and on this build the four
    # staging rows must red while the two controls pass, because a control PASSES exactly when the row above it reds
    # (r11a_hunk_rows.sh:267 and :340 assert FIX=0, so a control that redded here would be the arm failing, not the
    # control working). The four reds are direct: PANEL-STAGE and PALETTE-STAGE read the index before any commit
    # exists and require the other hunk to be absent from git diff --cached, and R11A-PANEL and R11A-PALETTE read
    # HEAD and require the commit to carry one hunk; whole-file staging puts both hunks in the index and therefore in
    # the commit.
    # *=PASS is the other half, and it is what the route precondition needs now that the two commit rows can say
    # NO-SIGNAL: r11a_hunk_rows.sh:248, :254, :321 and :327 write a resn row when the navigation left the panel's
    # selection on the file row, and a NO-SIGNAL there means no commit was made at all - so the guarded row reds for
    # the route's reason and the control passes on a route that never reached the commit. The script's own gate at
    # :344-356 cannot see it, because it greps for '| FAIL |' and a resn row writes NO-SIGNAL (it wrote MANUAL until the
    # vocabulary was made one word). An unnamed row that does
    # not PASS reds this entry instead of being counted as a red.
    ('r11a_hunk_rows.sh', 'tools/qa/mutations/stage-whole-file.patch', 'EXPECT=stub',
     'the mutation stages every hunk instead of the one asked for, so the stage and commit rows red on the index and '
     'on HEAD directly; no row is inverted, so no guard exists beyond EXPECT=stub, which is the arm rather than a '
     'mutation guard', '',
     'rows:R11A-PANEL=FAIL,R11A-PALETTE=FAIL,PANEL-STAGE=FAIL,PALETTE-STAGE=FAIL,'
     'R11A-CTL-PANEL=PASS,R11A-CTL-PALETTE=PASS,*=PASS'),    # THE CONTROL MODE WAS WRITTEN AND NOTHING EVER RAN IT. r06_focus_rows.sh carries FOCUS_OFF=1, under which its own
    # `row` helper writes the verdict INVERTED as R06-FOCUS-CTRL and FOCUSCTL requires that row to have PASSED - which it
    # can only do when the real row went red. That is a complete control, and until this entry no workflow and no matrix
    # line ever set the flag, so the mode had never run once. It is the cheapest leg in the tree because the only new
    # thing in it is this line.
    #
    # THE ROW KEEPS ITS OWN ID ON THE CONTROL BUILD, which is the one change this leg needed in the script: it used to
    # write "$1-CTRL" with the verdict inverted, so the ledger of a control run carried a row that PASSED and nothing that
    # redded, under an id built from a variable that no reader could name. Now R06-FOCUS reds on the mutated build and
    # FOCUSCTL reads that FAIL, so the leg names both: the row that must red and the row that says the script noticed.
    ('r06_focus_rows.sh', 'tools/qa/mutations/split-focus-off.patch', 'FOCUS_OFF=1',
     'the mutation stops Ctrl+1/Ctrl+2 from moving the focus, so the typing lands in the other pane and R06-FOCUS '
     'reds. Under FOCUS_OFF=1 the script keeps that row under its own id with its own verdict - it does not rename '
     'the row to say it passed - and FOCUSCTL reds unless R06-FOCUS redded, so this leg proves both halves: the '
     'row reds on the mutated build and the script noticed', '',
     'rows:R06-FOCUS=FAIL,FOCUSCTL=PASS'),
    # THE GREEN HALF. On an unmutated build the script writes R06-FOCUS itself and no FOCUSCTL at all, so the twin names
    # the id that exists in that mode and nothing else. Without it the leg above proves the control mode can pass, not
    # that it passes only because the mutation is there.
    ('r06_focus_rows.sh', '', '', '', '', 'rows:R06-FOCUS=PASS'),
    # THE FOUR THE CENSUS CALLED COMMENT-ONLY, each with a row that already measures its subject. None of them needed a
    # new row: what was missing was a build that carries the sabotage and a leg that requires the row to notice.
    ('r07_rows.sh', 'tools/qa/mutations/esc-keeps-cursors.patch', '',
     'the mutation drops ed.clearExtras(), so Esc leaves the four carets live and typing z lands four times: R07-ESC '
     'counts the z characters in the document and reds directly. No row is inverted, so no guard exists. '
     'closure_redcheck.sh already runs a SYNTHETIC version of this mutation (ZT=4 against the row source); this is the '
     'half that check says it cannot prove - that a real build carrying the mutation reaches the row', '',
     'rows:R07-ESC=FAIL'),
    ('r07_rows.sh', '', '', '', '', 'rows:R07-ESC=PASS'),
    ('f13_grammar_rows.sh', 'tools/qa/mutations/go-scope-wrong.patch', '',
     'the mutation renames the "go" extension key to "go2" in Syntax.kt, so a .go file resolves to no grammar: F13-GO '
     'asserts the tab reads source.go and reds directly. No row is inverted, so no guard exists, and GRAMMAR_OFF is not '
     'set - this is one grammar missing from the map, not the extra grammars being removed', '',
     'rows:F13-GO=FAIL'),
    ('f13_grammar_rows.sh', '', '', '', '', 'rows:F13-GO=PASS'),
    ('debug_rows.sh', 'tools/qa/mutations/pdb-route-off.patch', 'DBG_EXPECT_RED=1',
     'the mutation makes DebugKeys.pdbCommand return null, so F10/F11/F6 never reach pdb: the fixture markers all land '
     'and DBG1 reds. debug_rows.sh already carries the control mode for exactly this build (DBG_EXPECT_RED=1), and '
     'DBG1-CONTROL is the row that passes only when DBG1 redded', '', 'rows:DBG1=FAIL,DBG1-CONTROL=PASS'),
    ('debug_rows.sh', 'tools/qa/mutations/f9-off.patch', 'DBG_EXPECT_RED=1',
     'the mutation removes the f9 binding from the keymap, so no breakpoint is set and pdb runs to the end: DBG1 reds '
     'through the same control mode. The expected rows are the same as the pdb-route-off leg and the mechanisms are not: '
     'one is a keybinding missing from Settings.kt, the other is the pdb route returning null, and a leg that named one '
    # THE SYNC-FAILURE PAIR. LSP-BEHIND-SYNC reads the bar's sentence when a sync threw and no push followed, and that
    # state is produced by lsp-sync-throws.patch - so on a clean build the row can only abstain, and the clean half must
    # say exactly that. Both halves because the harness refuses either alone.
    ('problems_rows.sh', 'tools/qa/mutations/lsp-sync-throws.patch', '', '', '', 'fixture:LSP-BEHIND-SYNC=PASS'),
    ('problems_rows.sh', '', '', '', '', 'rows:LSP-BEHIND-SYNC=NO-SIGNAL'),

     'mechanism for both would leave the other unproven', '', 'rows:DBG1=FAIL,DBG1-CONTROL=PASS'),
    ('debug_rows.sh', '', '', '', '', 'rows:DBG1=PASS'),

    # A HARNESS FAULT, WHICH NO APP PATCH CAN REACH. The row it guards is subfolder_restart_dirty.sh's read of
    # lib/list_row_index.py: a helper that could not read the dump wrote an empty file, the four counts below it read 0,
    # and the leg reported "the list after the ENTER carries no '../' row" - a no-signal naming a row the app never drew.
    # SABOTAGE_ROW_INDEX=1 injects that failure AT THE CALL SITE, so the abstention branch runs on its real path rather
    # than being skipped. MEANT TO: RD-DIRTY NO-SIGNAL, with the sentence naming dirty-parent-rows.txt and the helper's
    # own stderr; a PASS here would mean the guard did not fire and a FAIL would mean the harness's failure was charged
    # to the app.
    # THE ANSWER-WINDOW PAIR, AND THE ONLY ROW IN THE TREE THAT CANNOT ANSWER WITHOUT A MUTATION. LSP-STALE-REFUSE reads
    # the refusal that stops a rename from being written when the buffer moved while the answer was on its way. That gap is
    # milliseconds, so no adb input reaches it: lsp-answer-window.patch sleeps 1.5s on the request's own thread after the
    # answer arrives, which creates the state instead of timing it. The pair is the whole claim - the mutant half must PASS
    # because the state now exists, and the clean half must name the same row NO-SIGNAL, because a row that answers on a
    # clean build would be measuring something else.
    ('lsp_rename_cross_rows.sh', 'tools/qa/mutations/lsp-answer-window.patch', '', '', '',
     'fixture:LSP-STALE-REFUSE=PASS'),
    ('lsp_rename_cross_rows.sh', '', '', '', '', 'rows:LSP-STALE-REFUSE=NO-SIGNAL'),

    ('subfolder_restart_dirty.sh', '', 'SABOTAGE_ROW_INDEX=1',
     'no app patch can reach a harness helper; the fault is an env var the row honours at its own call site', '',
     'rows:RD-DIRTY=NO-SIGNAL', 'harness-fault'),
]


def entries():
    """Every entry as a 7-tuple, so an entry written before the expect or kind column still reads."""
    return [tuple(list(e) + [''] * (7 - len(e))) for e in ENTRIES]


def select(only='', skip_mutations=False, ref='', entries_list=None):
    """(kept, skipped) for one dispatch: the entries this tree runs, and the ones written for another tree."""
    ents = entries() if entries_list is None else entries_list
    skipped = [e for e in ents if e[4] and e[4] != ref]
    kept = [e for e in ents
            if (not e[4] or e[4] == ref)
            and (not only or e[0] == only)
            and not (skip_mutations and e[1])]
    return kept, skipped


def check(kept):
    """Every defect the matrix can carry, each as a sentence naming the entry it is about."""
    bad = []
    for _e in kept:
        s, p, g, w, r, x, k = tuple(list(_e) + [''] * (7 - len(_e)))
        leg = '%s (%s)' % (s, p or 'no mutation')
        # THE SECOND KIND OF LEG. Every fault this suite found in one night was in the harness, and the matrix could only
        # break the app - so a row guarding the harness had nowhere to live and would have been a row with no mutation,
        # which is the shape that looks like a guard. A harness-fault names the environment variable that injects the
        # failure at the call site and carries no app patch; app-mutation is the default, so entries written before this
        # column keep their meaning.
        k = k or 'app-mutation'
        if k not in ('app-mutation', 'harness-fault'):
            bad.append('%s states kind %r; the two kinds are app-mutation and harness-fault' % (leg, k))
            continue
        if k == 'harness-fault' and p:
            bad.append('%s is a harness-fault and carries a patch (%s); a harness fault is an environment variable the '
                       'script honours at its own call site, not an app patch' % (leg, p))
            continue
        if k == 'harness-fault' and not g:
            bad.append('%s is a harness-fault and names no variable; the variable is what injects the failure, so a leg '
                       'without one cannot run' % leg)
            continue
        if not x:
            bad.append('%s states no expect; every leg states what it must produce, because the old default '
                       'asserted one PASS row and no FAIL' % leg)
            continue
        kind, _, n = x.partition(':')
        if kind == 'rows':
            # The named form. It exists because a count cannot say which row must red, so a leg whose defect reds
            # one row of seven has to state a floor and hope. A mutation leg using it must name at least one FAIL,
            # which is the same contradiction rule the count form has: the patch is there to red something.
            try:
                named = parse_rows_expect(n)
            except ValueError as e:
                bad.append('%s states %r, which does not parse: %s' % (leg, x, e))
                continue
            if p and not any(st == 'FAIL' for _, st in named):
                bad.append('%s carries a mutation and names no row that must FAIL; a mutated leg states which row '
                           'reds' % leg)
            continue
        if kind == 'fixture':
            # A MUTATION THAT CREATES THE PRECONDITION. Its evidence is a pair: NO-SIGNAL on the clean tree, PASS on
            # the mutant. The clean half is another entry, so it is checked here, where both are visible at once -
            # a leg's own assertion (control_assert) sees only its own results file and cannot make this claim.
            try:
                named = parse_rows_expect(n)
            except ValueError as e:
                bad.append('%s states %r, which does not parse: %s' % (leg, x, e))
                continue
            if not p:
                bad.append('%s states %r on a leg with no mutation; a fixture leg is the mutant half of a pair, and '
                           'the clean half is the entry with no patch' % (leg, x))
                continue
            off = [rid for rid, st in named if st != 'PASS']
            if off:
                bad.append('%s states %r; a fixture leg names the rows that must PASS on the mutant (%s), and their '
                           'NO-SIGNAL belongs to the clean entry' % (leg, x, ', '.join(off)))
                continue
            # THE PAIR, LOOKED UP IN THE WHOLE MATRIX AND NOT IN THIS DISPATCH: the clean entry is not run by a
            # --only or a --skip-mutations pass, and a declaration must not be called stale because the pass that
            # walked it did not include its sibling.
            pool = list(kept) + [e for e in entries() if e not in kept]
            clean = [e for e in pool if e[0] == s and not e[1]]
            if not clean:
                bad.append('%s states %r and the matrix has no clean entry for %s to carry the NO-SIGNAL half; the '
                           'pair is the evidence, so half of it is not a fixture leg' % (leg, x, s))
                continue
            cx = clean[0][5] or ''
            ckind, _, carg = cx.partition(':')
            cnamed = {}
            if ckind in ('rows', 'fixture'):
                try:
                    cnamed = dict(parse_rows_expect(carg))
                except ValueError:
                    cnamed = {}
            for rid, _st in named:
                if rid not in cnamed:
                    bad.append('%s states %r and the clean entry for %s states %r, which does not name %s; a row that '
                               'is not declared NO-SIGNAL on the clean tree has no resonance to show'
                               % (leg, x, s, cx or 'nothing', rid))
                elif cnamed[rid] != 'NO-SIGNAL':
                    bad.append('%s states %r and the clean entry for %s states %s=%s; the row was already answering on '
                               'the clean tree, so the mutation is not what made it answer'
                               % (leg, x, s, rid, cnamed[rid]))
            continue
        if kind == 'precondition':
            # The refusal path as a leg. Its designed outcome is not a row going red, it is the assert refusing a
            # ledger whose harness was starved - so it is the one shape where a mutated leg must NOT state red:N.
            # The guard is what makes the leg mean anything: without ENV_SIM in the guards, the row would read
            # PRECONDITION on a host that really had no /dev/kvm and the leg would pass for the host's reason
            # rather than because the mutation ignored the simulation.
            if not n.strip():
                bad.append('%s states %r and names no row; a precondition leg names the row it expects classed '
                           'PRECONDITION' % (leg, x))
            elif not any(g.startswith('ENV_SIM=') for g in g.split()):
                bad.append('%s states %r and exports no ENV_SIM guard; without a simulation the row can be '
                           'PRECONDITION because the host is starved, which proves nothing about the guard' % (leg, x))
            continue
        if kind == 'refused':
            # The refusal as the leg's stated outcome. Same guard requirement as precondition: without a simulation
            # the row can be PRECONDITION because the host is starved, and the refusal would then be the host's
            # rather than the mutation's. The sentence is required because "any failure" is satisfiable by a
            # failure this leg does not exist to show.
            row, _, sentence = n.partition(':')
            if not row.strip():
                bad.append('%s states %r and names no row; the form is refused:ENV-NAME:<sentence>' % (leg, x))
            elif not sentence.strip():
                bad.append('%s states %r and names no sentence; a refusal for another reason would satisfy it'
                           % (leg, x))
            elif not any(g.startswith('ENV_SIM=') for g in g.split()):
                bad.append('%s states %r and exports no ENV_SIM guard; without a simulation the row can be '
                           'PRECONDITION because the host is starved, which proves nothing about the guard'
                           % (leg, x))
            continue
        if kind not in ('green', 'red'):
            bad.append('%s states %r; the kind is green, red, rows, fixture or precondition' % (leg, x))
        elif not n.isdigit():
            bad.append('%s states %r; the count after the colon is a number' % (leg, x))
        elif int(n) < 1 and kind != 'red':
            # green:0 is a green leg that requires no PASS row at all, which measures nothing. red:0 is a real
            # claim: every measured row must red and none may still pass - the shape of r03's tree-noop leg, where
            # all four rows are measured and the mutation reds each one directly.
            bad.append('%s states %r; a green leg requires at least one PASS row' % (leg, x))
        elif p and kind != 'red':
            bad.append('%s carries a mutation and states %r; a mutated leg states red:N' % (leg, x))
        else:
            over = population_refusal(s, int(n))
            if over:
                bad.append('%s states %r; %s' % (leg, x, over))
    return bad


def population_refusal(script, count):
    """The sentence for a count the script's own rows can never reach, or '' when the two cannot be compared.

    n is a REQUIRED PASS COUNT, so green:9 on a six-row script is a leg that must fail on every dispatch, and
    red:7 on the same script requires more PASS rows than the script has - both are defects in the entry, not in the
    product, and neither can be seen in a run. Until this existed, nothing compared the number with the population it
    claims: a mutation leg written red:2 on a six-row script passed every reader in the repo, and the number was only
    wrong when someone read the script.

    Three cases are not compared, because there the literals are not the population: a script that builds an id in a
    loop declares only some of its rows literally (pty_rows.sh, python_lsp_rows.sh and 35 others do), a script whose
    ids are all built that way declares none, and a script this tree does not carry - which is every entry the
    self-test invents - cannot be read at all.
    """
    try:
        declared, dynamic = declared_population(script)
    except (OSError, ImportError):
        return ''
    ids = list(dict.fromkeys(declared))
    if dynamic or not ids:
        return ''
    if count > len(ids):
        return ('the script declares %d row id(s) (%s), so a required PASS count of %d can never be met - the number '
                'after the colon is a PASS count, not a FAIL count' % (len(ids), ', '.join(ids), count))
    return ''


def matrix(kept):
    """The job matrix, in the shape the workflow's prepare step publishes."""
    return {'include': [dict(script=s, patches=p, guards=g, why_no_guard=w, ref=r, expect=x)
                        for s, p, g, w, r, x, k in (tuple(list(_e) + [''] * (7 - len(_e))) for _e in kept)]}


def self_test():
    cases = []

    def defect_cases(name, ents, needle):
        got = check(ents)
        return (name, (True, True), (bool(got), needle in ' '.join(got)))

    # The two shapes that must pass.
    cases.append(('a numbered green leg passes', ([], ), (check([('rows.sh', '', '', '', '', 'green:2')]), )))
    # THE HARNESS-FAULT KIND, BOTH DIRECTIONS. A leg whose subject is the harness itself names the variable that injects the
    # failure instead of an app patch; a leg that claims that kind and carries a patch, or names no variable, is the
    # row-with-no-mutation this column exists to refuse.
    cases.append(('a harness fault that names its variable passes', ([], ),
                  (check([('rows.sh', '', 'SABOTAGE_X=1', '', '', 'green:1', 'harness-fault')]), )))
    cases.append(defect_cases(
        'a harness fault that carries an app patch is refused',
        [('rows.sh', 'tools/qa/mutations/x.patch', 'SABOTAGE_X=1', '', '', 'green:1', 'harness-fault')],
        'harness-fault and carries a patch'))
    cases.append(defect_cases(
        'a harness fault that names no variable is refused',
        [('rows.sh', '', '', '', '', 'green:1', 'harness-fault')],
        'harness-fault and names no variable'))
    cases.append(defect_cases(
        'an unknown kind is refused',
        [('rows.sh', '', 'X=1', '', '', 'green:1', 'harness-fualt')],
        'states kind'))
    cases.append(('a numbered mutation leg passes', ([], ), (check([('rows.sh', 'mutations/x.patch', 'X=1', '', '', 'red:1')]), )))

    # The shapes that must be refused, one case each, and the message has to say which one it is.
    cases.append(defect_cases('a mutation leg that states green is refused',
                              [('rows.sh', 'mutations/x.patch', 'X=1', '', '', 'green:2')], 'carries a mutation'))
    cases.append(defect_cases('an entry with no expect is refused',
                              [('rows.sh', '', '', '', '', '')], 'states no expect'))
    cases.append(defect_cases('a green count of zero is refused',
                              [('rows.sh', '', '', '', '', 'green:0')], 'at least one PASS row'))
    cases.append(('red:0 is allowed: every measured row must red and none may pass',
                  ([], ), (check([('rows.sh', 'mutations/x.patch', 'X=1', '', '', 'red:0')]), )))
    cases.append(defect_cases('a count that is not a number is refused',
                              [('rows.sh', '', '', '', '', 'green:two')], 'is a number'))

    # The count is a required PASS count, so it can never exceed the rows the script declares. The number in these
    # cases is READ from the script, not written down here: a script that grows must not red the self-test, and the
    # case has to keep meaning what it says about the population of that day.
    pop, _dyn = declared_population('r03_tab_rows.sh')
    n_pop = len(set(pop))
    cases.append(defect_cases('a count larger than the script declares is refused',
                              [('r03_tab_rows.sh', '', '', '', '', 'green:%d' % (n_pop + 1))],
                              'can never be met'))
    cases.append(('a count equal to the script population is allowed',
                  ([], ), (check([('r03_tab_rows.sh', '', '', '', '', 'green:%d' % n_pop)]), )))
    cases.append(defect_cases('a mutation leg that needs more PASS rows than the script has is refused',
                              [('r03_tab_rows.sh', 'mutations/x.patch', 'X=1', '', '',
                                'red:%d' % (n_pop + 1))], 'can never be met'))
    cases.append(('a count on a script that builds its ids in a loop is not compared',
                  ([], ), (check([('pty_rows.sh', '', '', '', '', 'green:999')]), )))
    cases.append(defect_cases('an unknown kind is refused',
                              [('rows.sh', '', '', '', '', 'amber:1')],
                              'the kind is green, red, rows, fixture or precondition'))
    cases.append(('a rows: expectation on a mutation leg passes when it names a FAIL',
                  ([], ), (check([('rows.sh', 'mutations/x.patch', 'X=1', '', '',
                                   'rows:A=PASS,B=FAIL')]), )))
    cases.append(defect_cases('a mutation leg whose rows: names no FAIL is refused',
                              [('rows.sh', 'mutations/x.patch', 'X=1', '', '', 'rows:A=PASS,B=PASS')],
                              'names no row that must FAIL'))
    cases.append(defect_cases('a rows: expectation with an unknown status is refused',
                              [('rows.sh', '', '', '', '', 'rows:A=SOMETIMES')], 'does not parse'))

    # THE FIXTURE PAIR: a mutation that creates the precondition the row measures. The evidence is the resonance,
    # NO-SIGNAL on the clean tree and PASS on the mutant, so every case below is about the pair and not about a count.
    clean = ('rows.sh', '', '', '', '', 'rows:ID=NO-SIGNAL')
    mut = ('rows.sh', 'mutations/fixture.patch', 'X=1', '', '', 'fixture:ID=PASS')
    cases.append(('a fixture leg with its NO-SIGNAL half on the clean entry passes', ([], ), (check([clean, mut]), )))
    cases.append(defect_cases('a fixture leg with no clean entry is refused', [mut], 'no clean entry'))
    cases.append(defect_cases('a clean half that says the row already answered is refused',
                              [('rows.sh', '', '', '', '', 'rows:ID=PASS'), mut], 'already answering'))
    cases.append(defect_cases('a clean half that does not name the row is refused',
                              [('rows.sh', '', '', '', '', 'rows:OTHER=NO-SIGNAL'), mut], 'does not name ID'))
    cases.append(defect_cases('a fixture expectation on a leg with no mutation is refused',
                              [('rows.sh', '', '', '', '', 'fixture:ID=PASS')], 'no mutation'))
    cases.append(defect_cases('a fixture leg that names its row NO-SIGNAL instead of PASS is refused',
                              [clean, ('rows.sh', 'mutations/fixture.patch', 'X=1', '', '', 'fixture:ID=NO-SIGNAL')],
                              'belongs to the clean entry'))

    # Selection: an entry written for another tree is reported and skipped, never failed; its own tree runs it.
    ents = [('a.sh', '', '', '', '', 'green:1'), ('b.sh', '', '', '', 'br', 'green:1')]
    kept, skipped = select(ref='', entries_list=ents)
    cases.append(('an entry written for another tree is skipped, not failed',
                  (['a.sh'], ['b.sh']), ([e[0] for e in kept], [e[0] for e in skipped])))
    kept, skipped = select(ref='br', entries_list=ents)
    cases.append(('its own tree runs it', (['a.sh', 'b.sh'], []), ([e[0] for e in kept], [e[0] for e in skipped])))
    ents_m = [('a.sh', '', '', '', '', 'green:1'), ('m.sh', 'mutations/x.patch', 'X=1', '', '', 'red:1')]
    kept, _ = select(skip_mutations=True, entries_list=ents_m)
    cases.append(('--skip-mutations drops only the mutation legs', (['a.sh'], ), ([e[0] for e in kept], )))

    # The live matrix parses, and every entry is a 6-tuple.
    cases.append(('a precondition leg passes when it names a row and exports the simulation',
                  ([], 0), (check([('rows.sh', 'mutations/x.patch', 'ENV_SIM=nokvm', '', '',
                                    'precondition:ENV-KVM')]), 0)))
    cases.append(defect_cases('a precondition leg with no ENV_SIM guard is refused',
                              [('rows.sh', 'mutations/x.patch', '', '', '', 'precondition:ENV-KVM')],
                              'exports no ENV_SIM guard'))
    cases.append(('a refused leg passes when it names a row, a sentence and the simulation',
                  ([], 0), (check([('rows.sh', 'mutations/x.patch', 'ENV_SIM=nokvm', '', '',
                                    'refused:ENV-KVM:expected PRECONDITION on ENV-KVM and got PASS')]), 0)))
    cases.append(defect_cases('a refused leg that names no sentence is refused',
                              [('rows.sh', 'mutations/x.patch', 'ENV_SIM=nokvm', '', '', 'refused:ENV-KVM')],
                              'names no sentence'))
    cases.append(('every entry in the live matrix reads as seven fields',
                  (True, len(ENTRIES)), (all(len(e) == 7 for e in entries()), len(entries()))))

    bad = 0
    for name, want, got in cases:
        if got == want:
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
    print('control_matrix self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--only', default=os.environ.get('ONLY', '').strip())
    ap.add_argument('--skip-mutations',
                    action='store_true',
                    default=os.environ.get('SKIP_MUTATIONS', '').strip().lower() == 'true')
    ap.add_argument('--ref', default=os.environ.get('REF', '').strip())
    ap.add_argument('--out', default=os.environ.get('GITHUB_OUTPUT', ''))
    # TWO MATRICES, BECAUSE A JOB-LEVEL `if` CANNOT READ matrix. GitHub evaluates a job's `if` before the strategy is
    # generated, so `if: startsWith(matrix.script, 'unit:')` is not a condition - it is a parse error: run 51743749562
    # concluded with zero jobs and `gh workflow run` answered 422 "Unrecognized named-value: 'matrix'". The split is made
    # here instead: prepare runs this twice, once for the row legs and once for the unit-test ones, and each job is given
    # the matrix it runs. A job that exists is then a job that runs.
    ap.add_argument('--kind', default=os.environ.get('MATRIX_KIND', 'rows'), choices=('rows', 'unit'))
    # THE OUTPUT NAME FOLLOWS THE KIND unless it is given, so a caller that asks for the unit matrix cannot overwrite the row
    # matrix by forgetting one flag.
    ap.add_argument('--out-name', default=os.environ.get('MATRIX_OUT_NAME', ''))
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    kept, skipped = select(a.only, a.skip_mutations, a.ref)
    want_unit = a.kind == 'unit'
    a.out_name = a.out_name or ('unit_matrix' if want_unit else 'matrix')
    kept = [e for e in kept if e[0].startswith('unit:') == want_unit]
    if not kept:
        # AN EMPTY MATRIX IS NOT A SKIP, IT IS A WORKFLOW THAT DOES NOT RUN. GitHub refuses a matrix with no entries, so a
        # tree with no unit legs gets one placeholder the job recognises and says so about, rather than a parse error that
        # reads like a broken workflow.
        print('no %s leg(s) in this tree: emitting the placeholder the job reports' % a.kind)
        open(a.out, 'a').write(a.out_name + '=' + json.dumps(
            {'include': [{'script': 'unit:none' if want_unit else 'none', 'patches': '', 'guards': '',
                          'why_no_guard': '', 'ref': '', 'expect': ''}]}) + '\n')
        return 0
    for e in skipped:
        print('skip (written for %s, not %s): %s %s' % (e[4], a.ref, e[0], e[1] or '(no mutation)'))
    if not kept:
        print('no matrix entry matches only=%r skip_mutations=%r ref=%r' % (a.only, a.skip_mutations, a.ref))
        return 1
    bad = check(kept)
    for d in bad:
        print('DEFECT ' + d)
    if bad:
        print('%d of %d entries cannot say what their leg must produce' % (len(bad), len(kept)))
        return 1
    m = matrix(kept)
    print('entries: %d of %d' % (len(kept), len(entries())))
    for e in m['include']:
        print('  %-20s %-45s %-12s %s' % (e['script'], e['patches'] or '(no mutation)', e['guards'] or '-',
                                          e['expect']))
    if a.out:
        open(a.out, 'a').write(a.out_name + '=' + json.dumps(m) + '\n')
    return 0


if __name__ == '__main__':
    sys.exit(main())

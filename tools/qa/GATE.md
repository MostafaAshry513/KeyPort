# KeyPort gate definition (draft for docs/, from Mostafa's 2026-12-04 instruction)

A build is not ready to hand over until all four parts pass on the SAME APK.

## 1. Every feature has rows
A feature is not done until rows exist for it. A row asserts one behaviour from a signal the build actually
produces (the saved file, the accessibility tree, the shell, or the app's own log) and fails loudly: no row may
pass by reading the same value before and after the change it is meant to separate. A MANUAL row is never a PASS.

## 2. Every new feature is tested together with all the others
Each feature's rows run alone AND on a build that carries every earlier feature. A new feature triggers a full
regression of all prior rows on the same build: the gate is the whole set, never a subset chosen for convenience.
A regression row that goes red blocks the feature that caused it, even when the feature's own rows are green.

## 3. The manual-style walk, with frames
Before hand-off, `tools/qa/gate_walk.sh <apk> <outdir>` walks the app the way Mostafa does and captures a frame per
step: fresh install, first launch, Welcome, tabs (new, close, close the last one), opening a file and saving it,
split, settings, theme, fast fling, terminal with the keyboard shown and hidden, find and clipboard bars, Arabic.
Every step writes a row; a step whose frame is missing is a FAIL. The MANUAL rows are his eye on the frames.

## 4. The gap rows
`tools/qa/gap_rows.sh` holds the behaviours he found wrong on his own device (2026-12-04): a new untitled tab after
closing Welcome, a settings page that is not full screen, a theme that reaches the editor only, a fast fling that
rebounds, an extra newline in the terminal when the keyboard shows or hides, and a split that leaves empty panes on a
non-text tab. Each row states the desired behaviour, so a red row is the reproduction of his report.

## 5. Why the census constructs the real Activity
Run 47712793650 (955834a48) compiled for debug and release and still could not launch: a performance-instrumentation
commit (8a3f971, GIT-WRAP-PERF) added `private val perfLog = (applicationInfo.flags and FLAG_DEBUGGABLE) != 0` to
MainActivity, a property initializer that reads a context member before attachBaseContext has given the Activity a
base. Kotlin compiled it, and the tests that do not construct MainActivity were untouched. Five that do construct it
went red with "this.mBase is null" and the build was correctly refused. A gate that only counts rows, or only
compiles, or only runs tests that never instantiate the Activity, cannot see this class of defect; that is the
argument for the census and for at least one row per screen that builds the real Activity.

## 6. A row that asserts on saved bytes proves the write first
A row that reads back bytes the app is supposed to have written must first require evidence that the app wrote them:
a typed marker present in those bytes, or a value the app renders into a view that only the write can produce (the
status line, below), and it reports NO-SIGNAL, never PASS, when the evidence is absent. Without that, the row
cannot tell "wrote the wrong bytes" from "wrote nothing", because a save that arms the conflict guard
(MainActivity.write:4576 for the local path, MainActivity.save:4535 and :4540 for the remote one) returns before it
touches the file and leaves the fixture exactly in the state the row expects: F19's windows-1252 row
(run_f01_f22.sh:450) reads the fixture's own `e9` and calls it a correct save, and F12's variants B and C (:262,
:268) assert the fixture's own `line1`. Two rows already do it, and they are the pattern to copy rather than an
ideal to aim at: F07 (:255) requires the typed `zz` in the server file, and R09 (:493) requires `HOLA` in the file
on disk after APPLY. A row that asserts a file did NOT change (F06, :105) cannot fail on a build that does nothing;
it carries a NO-CONTROL marker rather than a rewrite, because that assertion is the point of the row.

A Toast is not a proof. It is not in the accessibility tree, so a dump cannot see it, and a check that greps the dump
for a toast's text passes on every build whether the toast appeared or not. Two rows were built that way tonight: F19's
pair counted `Line endings: CRLF` after tapping Change-line-ending, and the charset row looked for `as UTF-8`. Both read
zero on a build where the command had run, which sent the F19 pair to NO-SIGNAL on every leg of every run for a night,
and would have made the charset row pass on the build the fix replaced. What can be seen is the status line: it carries
the charset and the line ending (`StatusLine.compact` through `EncodingTools.label`) and the dumps show it flipping
`UTF-8  LF` to `UTF-8  CRLF` on the tap. So the second option above is a value the app renders into a view, never a
toast, and a toast is a message to a person, not evidence for a script - and neither is the absence of one, since a
row asserting that no toast appeared is making a claim about something the dump never contained, in both directions.

A rule kept in one script's comment does not travel. `tools/qa/r12_rows.sh:149-151` has said since run 47227562493 that
a system Toast is its own window and does not appear in the uiautomator dump - in that run the rename and the upload both
happened and both toasts read empty - and that script proves its two saves with the tab's dirty dot instead, labelling
its toast reads "evidence only" and keeping them out of every pass criterion. The F19 pair was written afterwards,
against a toast. The knowledge existed, with the reason and the run that taught it, and it reached one script's reader.
That is why this rule is here rather than in a comment: a grep for a toast string is not a toast proof, and the
difference is a call site.

## 7. A number in a comment states how it is reproduced
A comment may state a number only if it also states how that number is reproduced, because a number without its
method is not wrong, it is undefined, and an undefined number invites the next reader to re-derive it: `app/src/test`
measured three ways on this tree gives 88 line-anchored top-level class declarations, 121 declarations (118 distinct
names), and 76 top-level classes holding a `@Test`. That is why the census compares `EXPECTED_CLASSES` against the
run's own artifact, which prints `Population: N classes reported`, and names the reference run, rather than against
a grep of the tree. A tree-derived count may be kept as a tripwire - if the run reports 76 or more classes the
constant is stale and the run says so - but never as the gate's population. The figures above are one scanner's: a
narrower one (class/object, modifiers and annotations on the same line) gives 86 line-anchored declarations, 99 at
any indentation, 98 distinct names and the same 76 with a `@Test`. Two scanners, two answers, which is the point -
the constant is compared against the run, and these numbers are only here to show why it has to be.

## 8. A claim about what the code does names the places that could do it
Before asserting that something is or is not done, name every place that could do it and say which ones were
checked, because tonight's dead claims all died the same way: a behaviour decided in more than one place, reported
from one of them. The remote open path looks like it never sets an encoding (MainActivity.kt:3128 builds the Doc with
`remote` and `remoteMtime` only) and it does set one two calls away, in `LargeOpen.apply` (LargeOpen.kt:37-38,
`doc.enc = pr.enc`, where `pr.enc` is `EncodingTools.decode`'s own reading of the bytes). The gap was in restore,
not in open: the hot-exit rebuild set `enc` to UTF-8 from the stored line ending alone, and `Persist.Meta` carried
`diskMtime`, `remoteMtime` and `remote` but no charset, so a cp1252 file on the server came back as UTF-8 and saved
with a plain "Uploaded". a1aca7c closed it for the remote branch (MainActivity.kt:4642 now calls
`HotStore.restoredEncoding`, and `Persist.Meta` at Persist.kt:25 carries the charset) and left the sibling at
MainActivity.kt:4654 still building `EncodingInfo("UTF-8", ...)` by hand, which is the same sentence one branch
lower - the rule is not satisfied by fixing the site you found. A row's precondition is the same discipline in the
harness: it exists because a row must prove it reached its subject before it judges it.

The same rule applies to what is on the remote rather than in the tree: a claim about a branch or a commit comes from
`git fetch`, a clone or the API, never from a rendered page. A cached page render answered `commits/main` with a sha
main had already moved past, three times in a row, and agreed with itself every time; `git fetch` had the real one.
A tool that repeats the same stale answer is not corroboration - it is the same read twice.

## 9. A number a reader cannot reach after the run is not evidence
A gate that prints its population has done half the job. The census step's stdout is redirected into
`$GITHUB_STEP_SUMMARY`, so "Population: N classes reported, M expected" exists on the run page and nowhere a script or an
artifact can reach it: the log archive of run 47715354826 holds a green census step with no population line in it at all,
and the verdict rested on the artifact plus an exit code that does not say what it counted. So the census writes
`CENSUS.txt` into `app/build/test-results/testDebugUnitTest/` on **every** exit path, red ones included, and
`unit-test-reports` uploads it next to the XMLs: the number and its expected value sit beside the results they judge.
`tools/qa/census_evidence_selftest.py` is the row for it - green writes `verdict=ok` with 75/443, one class missing
writes `verdict=incomplete` with 74, and a census with its `record()` calls stripped writes no file at all, which is the
control that stops the row passing on any census whatsoever. The file is a statement by the gate, never something read
back to decide anything.

An artifact's name is not evidence of its contents either. A file uploaded as `unit-test-reports` is whatever the path
glob matched, and an artifact listing orders by upload time, which can put two artifacts in the opposite order to their
meaning. Read the job log that produced the artifact and open the artifact, before citing either. The python-lsp control
on run 47714243938 is the worked case: `control-python_lsp_rows.sh-0` (id 16015121993) says `Mutation applied: none` and
holds the all-pass results, while `...-1` (id 16014623889) holds the mutated run - the indices are the reverse of the
meaning, and the ids are the reverse of the indices. A verdict read by name alone would have concluded that the mutation
reddened nothing. What settles it is the artifact's own `results.md` and the job that uploaded it, not the name.

A filter that skips silently is another way for a row to stop existing. `.github/workflows/qa-control-builds.yml` skips
every matrix entry whose `ref` names another tree and prints one line, so a row held on a branch that has landed runs
nowhere and fails nothing: in the output it is indistinguishable from a row that was never written. `tools/qa/ref_lint.py`
refuses that and counts the holds it allows.

A leg that says "green" has not said how much of itself it measured. Run 47722575092's plain leg passed one direction,
hit its NO-SIGNAL precondition on the other, and came back green: the gate's floor was "no FAIL and at least one PASS",
so a leg whose expectation was both directions went green on one. The expectation now carries the count it requires -
`green:2` for a pair where both directions must pass, `red:1` for a mutation leg that must red one row and leave the
other passing - and the zero-PASS case is that count read at 0 rather than a string of its own. A count the gate asserts
is the difference between a green that means "both" and a green that means "something".

## 10. An example cites a line so it can be read tonight, and a name so it can be found tomorrow
Every example in this file that cites a line also names the thing at that line - a function, a row id, a helper -
because the coordinate drifts and the name does not: the write-proof rule points at F19's windows-1252 row and the
EOLBYTES helper rather than at a line in run_f01_f22.sh, and the restore example points at
`HotStore.restoredEncoding` and `Persist.Meta` rather than at a MainActivity line, which moved twice tonight. A
citation whose subject cannot be found again from what is written beside it is a dead citation, and keeping it alive
costs one noun.

## 11. A check that runs on a branch cannot see the merge
The F19 control landed on 7482c2ddb verified with a zero-line diff against run 47719946143: the merged tree was
byte-identical to the tree that was certified. Main went red anyway. `tools/qa/ROW_INDEX.md` no longer matched the
scripts - 71 row lines had moved in `run_f01_f22.sh` and `f19_pair.inc.sh` since the index was last generated at
808e8a1, with no row id added or removed - and the run that certified the branch does not check the index, so a diff
against that run could not see one. The next landing, 044464c, carried its own zero-line diff and inherited the red
without seeing it. The lesson is not that the merge broke something: the branch was already stale before it landed, and
a branch check cannot catch that because the branch's own runs do not make it either. That is why `qa-host.yml` runs
`tools/qa/doc_rows_check.py` on main and not only on branches: the branch proves the rows can pass, main proves the tree
they landed in still agrees with itself. The general form is the one this file keeps arriving at - a green states what
was measured, never that the measurement still applies to the tree it is quoted about.

## 12. A tool's success message is not evidence that the change exists
A push that prints `Everything up-to-date` says the remote already had the ref, not that the commit you meant to make was
made: dev F's commit step failed without failing, the push reported up-to-date, and the branch log still showed the old
head. The evidence is the object, not the message - `git log -1 <ref>` printing the sha, a diff of zero lines against the
tree you claim, the artifact holding the row. Every check in this file that failed silently failed this way: something
reported success about work it had not done. Read the object, and when the tool cannot show it, the absence is the
finding.

## 13. A dump is not evidence until it is proved newer than the question
`uiautomator dump` writes `/sdcard/u.xml` and leaves the previous file in place when it fails, which is what happens right
after a restart while the app is still coming up. The row scripts here call it the same way - `dump() { adb shell
uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml"; }` - discarding the
command's output and its exit status, then reading the file. Measured on this tree: 49 scripts define that helper, 50
carry that line (the extra is `tap_text` in `run_f01_f22.sh`, which dumps inline), 0 check the exit status or the
resulting file, and 0 compare hashes. dev B's R-ENC-16LE-RESTORE run hit it: two dumps that had to differ came back
byte-identical, and every post-restart row was certifying a screen from before the kill. Because the path is shared by
every script, a failed dump can return the previous row's screen too, which is the same defect with a longer memory. A
check must be able to show its evidence is not older than the question: prove the dump succeeded, or that the file
changed, or that the dump carries a value only the new screen has, before any row asserts on what is in it. The failure
this meets most often is not a stale file at all: across 56 dumps in five legs, every failure was a cold-start dump that
returned "null root node returned by UiTestAutomationBridge", exited 0 and wrote nothing, and every one of them recovered
by the third attempt. An empty file that exits 0 is the same defect with better manners - the row reads nothing and calls
it a screen.

A fresh dump is still not enough when the row asserts an absence, or a string that was already true before the action. A
row that says "no error dialog appeared" is making a claim about a screen it cannot prove was after the tap, and a row
that says "the tab is still open" passes on a tab that never closed. The verdict has to rest on a fact that could not
exist before the action: assert the transition (`2 -> 0` markers, `LF -> CRLF` in the status line, the dirty dot
appearing and then clearing), or conjoin a line the action itself writes - a logcat line with the action's own id, a
counter the app increments on that path - so the assertion and the proof of the action are the same observation. The
hardest case is a row whose correct behaviour leaves the screen identical across the action, such as a restart that
keeps the label it was supposed to keep: there is nothing on the screen to differ, so anchor on the process instead. The
pid plus field 22 of `/proc/<pid>/stat`, its start time in ticks since boot, cannot exist before the action and does not
come from the screen at all; read the pair before and after, and the row has proved it looked at the new process rather
than a screen that outlived the old one. Where none of this is possible, the row reports NO-SIGNAL and says which fact
it could not establish, rather than passing on a screen that would have looked the same without the feature.

A wait condition is a dump too, and this rule applies one layer up. `fresh()` in the row scripts waits for the editor by
grepping a dump for the state it expects. With a stale dump the wait is satisfied by the pre-restart screen, returns at
once, and hands the next three rows an app that has not booted - so a wait whose condition an older screen can satisfy is
not a wait. Prove the dump fresh first and only then look for the condition in it; the freshness proof comes before the
content check, never after it. If the condition is still absent when the bounded wait runs out, the row is NO-SIGNAL and
names the state it never saw, not green.

## 14. The verdict and the evidence come from the same measurement
A row reads a screen once and decides from that reading. When the evidence cell and the verdict are computed from separate
passes they can disagree, and the disagreement is invisible in the output: dev F's row printed "header x1 then x1" in its
cell - true - while the verdict predicate asked for two headers in a single dump and answered no. The row was red for the
predicate's reason, not the build's, and nothing a reader could see said so. So: read once, decide from that reading, and
print the fact the decision used. A cell assembled from a different pass than the predicate is not evidence for that
verdict. If the two can disagree, the disagreement is the finding, and the row reports it rather than either of its sides.

## Running it
    tools/qa/gate_walk.sh app-debug.apk gate-out      # walk + gap rows + full regression, fails on any FAIL
    GATE_SCRIPTS="bracket_rows.sh pty_rows.sh" tools/qa/gate_walk.sh app-debug.apk out   # narrower set, for a fix
A green gate means: zero FAIL rows, every walk frame present, and every prior row script green on that build.

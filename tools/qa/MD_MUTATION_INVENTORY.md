# Markdown test mutation inventory

WHAT THIS IS. One question per test class: is there a single edit to the code under test that makes a case in it fail?
A case whose failure has never been observed is not a passing case, it is a case nobody has asked a question - and the
difference between that and a case that checks nothing is only visible once the question has been put.

HOW A ROUND WORKS. One mutation per behaviour: a single edit to the product source in a scratch copy, the pure-JVM
markdown family recompiled and run, the failing case names recorded. A class is ASKED when a mutation aimed at the
behaviour it tests was run against it. A low red count on an asked class means the WRONG QUESTION was asked, not that the
class is weak: a slug mutation says nothing about footnote ordering. So the table names the mutation, and a class asked by
one function is asked about that function only.

VERIFY THE DIFF BEFORE BELIEVING A SILENT MUTATION. The first outline mutation written here replaced a line with itself,
applied cleanly, and red nothing - which reads exactly like an unguarded class and was a no-op. A mutation is only a
finding once `diff` shows the product source changed.

NOT ASKED is not a verdict. Classes marked NOT ASKED YET are not decoration and they are not covered: nobody has put a
question to them, and this file says so rather than counting their green as evidence.

## The mutations run so far

| mutation | edit to the code under test | cases red |
| --- | --- | --- |
| `scroll` | `MdScrollSync.itemForLine`: an item that starts exactly at the caret line no longer matches | 3 |
| `slug` | `MdAnchors.slug`: underscore and hyphen stop being part of the word | 10 |
| `find` | `MdFind.findAll`: the search returns nothing at all | 7 |
| `toc` | `MdToc.build`: a document with headings still writes no list | 8 |
| `images` | `MdImages.resolve`: every target resolves to Unsupported | 22 |
| `frontmatter` | `MdFrontMatter.count`: front matter is never skipped | 6 |
| `codespans` | `MdCodeSpans.clip`: a slice keeps its spans in block coordinates instead of re-basing them | 2 |
| `codespansgaps` | `MdCodeSpans.gaps`: the gaps between runs are never emitted | 3 |
| `tasktoggle` | `MdTaskToggle.toggle`: the box is never flipped at all | 4 |
| `outline` | `MdOutline.entries`: a paragraph becomes an outline entry and a heading stops being one | 5 |
| `rename` | `MdHeadingRename.rename`: a rename changes nothing | 9 |
| `checkbox` | `MdPreview`: a task item is drawn as an ordinary bullet | 7 |
| `codecopy` | `MdCodeCopy.textOf`: the slices of a block are joined with a newline the author did not write | 3 |
| `imageonly` | `MdPreview`: a paragraph that holds only a picture draws an empty row above it | 1 |
| `html` | `MdHtml.blocks`: the export carries no block at all | 6 |
| `htmlcomment` | `MdHtml.blankComments`: a comment is never blanked, so it reaches the preview as text | 4 |
| `remoteimages` | `MdRemoteImages.sampleFor`: the sample never follows the smaller side | 1 |
| `tokenizeonce` | `MdPreview`: the block is tokenized twice instead of once | 2 |

| `exportname` | `MdExport.htmlName`: the markdown extension is kept, so `notes.md` exports as `notes.md.html` | 1 |
| `exportquestion` | `MdExport.besideQuestion`: a document with nothing relative is asked where to save anyway | 2 |
| `exportsingular` | `MdExport`: one relative target is counted in the plural | 1 |
| `exportcount` | `MdExport.elsewhereNote`: the warning counts two targets whatever the document has | 2 |

### The silent mutation, and what became of it

A mutation of `normalise`'s first clamp was silent: it removed the line, the diff showed the source changed, and nothing
red. The cause was measured rather than argued: the merge loop below it starts from `reached = 0` and takes `maxOf(s.start, reached)`, so a span arriving with a
negative start is floored there. The first clamp was redundant rather than untested - and a case feeding
`MdCodeSpan(-5, 3, 2)` passes with it removed, which is how that was proved rather than asserted.

So the clamp is deleted and the case stays:
`MdCodeSpansTest.aSpanThatStartsBeforeTheTextIsClampedToItsStart` pins the behaviour a caller depends on (no negative
offset survives `normalise`), and the merge loop is the one line that carries the floor. The mutation that asked the
question is gone from the table with it, because there is no longer a line to remove.

## Per class

| class | cases | what it was asked | verdict |
| --- | --- | --- | --- |
| `MdLinkCheckTest` | 18 | images, slug | asked: images, slug -> 9 red |
| `MdHeadingRenameTest` | 8 | rename | asked: rename -> 8 red |
| `MdTocTest` | 10 | toc | asked: toc -> 8 red |
| `MdFindTest` | 9 | find | asked: find -> 7 red |
| `MdImagesTest` | 11 | images | asked: images -> 7 red |
| `MdAnchorsTest` | 9 | slug | asked: slug -> 6 red |
| `MdHtmlTest` | 10 | html | asked: html -> 6 red |
| `MdFrontMatterTest` | 11 | frontmatter, rename | asked: frontmatter, rename -> 5 red |
| `MdHtmlCommentTest` | 9 | checkbox, htmlcomment | asked: checkbox, htmlcomment -> 5 red |
| `MdOutlineTest` | 6 | outline | asked: outline -> 5 red |
| `MdCheckboxTest` | 7 | checkbox | asked: checkbox -> 4 red |
| `MdCodeSpansTest` | 15 | codespans, codespansgaps | asked: codespans, codespansgaps -> 4 red |
| `MdPercentPathTest` | 5 | images | asked: images -> 4 red |
| `MdTaskToggleTest` | 9 | tasktoggle | asked: tasktoggle -> 4 red |
| `MdCodeCopyTest` | 11 | codecopy | asked: codecopy -> 3 red |
| `MdCodeTokenizeOnceTest` | 5 | codespans, tokenizeonce | asked: codespans, tokenizeonce -> 3 red |
| `MdImageOnlyBlockTest` | 7 | checkbox, imageonly | asked: checkbox, imageonly -> 3 red |
| `MdScrollSyncTest` | 7 | scroll | asked: scroll -> 3 red |
| `MdImageItemTest` | 6 | images | asked: images -> 2 red |
| `MdLinksTest` | 6 | images | asked: images -> 2 red |
| `MdFootnoteRefTest` | 8 | slug | asked: slug -> 1 red |
| `MdRemoteImagesTest` | 9 | remoteimages | asked: remoteimages -> 1 red |
| `MdSourceLinesTest` | 16 | frontmatter | asked: frontmatter -> 1 red |
| `MdTableCellImageTest` | 3 | images | asked: images -> 1 red |
| `MarkdownFenceTest` | 3 | fenceblock (a grammar edit) | asked: `fenceblock` -> 1 of 3 cases red |
| `MarkdownMemoDiffTest` | 3 | hr (a renderer edit) | asked: `hr` -> 1 of 3 cases red (4 of 3524 documents differ) |
| `MarkdownRendererTest` | 75 | hr (a renderer edit) | asked: `hr` -> 2 of 75 cases red (`hr`, `hr not list`) |
| `MarkdownThemeTest` | 6 | themeheading, themebundled, themedouble, themeforeground (asset edits) | asked: those four -> 4 of 6 cases red, 6 red in all; must run with cwd=`app/` |
| `MdCodeTokenizerTest` | 6 | - | cannot run on a bare JVM (android/tm4e), so not asked here |
| `MdExportTest` | 5 | exportname, exportquestion, exportsingular, exportcount | asked: those four -> 5 of 5 cases red, 6 red in all |
| `MdPreviewTest` | 52 | previewalign (a preview edit) | asked: `previewalign` -> 2 of 52 cases red |

## Not asked yet

Nothing in this family is unasked. The last three were asked in the round recorded under "The object-main
suites" below: `fenceblock` reds 1 of MarkdownFenceTest's 3 cases, `hr` reds 1 of MarkdownMemoDiffTest's 3, and
`previewalign` reds 2 of MdPreviewTest's 52. The counts in the table are the numbers each suite's own runner
prints, which is why they are larger than the @Test methods JUnit can see - a census of methods is not a count
of cases.

The three still listed above run through their own runner rather than JUnit's (see "The object-main suites"
below), so asking them is a different harness call and not a different question.
`MdCodeTokenizerTest` cannot run on a bare JVM at all - it imports the tm4e grammar types - so it is asked by the Gradle
build or not at all. `MdCodeSpansTest` is asked by three mutations and 3 of its 15 cases red: `indexFor` and `runs` have
not been asked, so that class is partially asked and is not claimed as covered.

## The object-main suites: a second harness, and what it answered

Four suites in this family are not JUnit classes. `MarkdownRendererTest`, `MarkdownMemoDiffTest` and
`MdPreviewTest` are Kotlin objects with a `main` that prints its own pass/fail line, and `MarkdownFenceTest` is
a @Test class that JUnitCore can run but the runner above does not include. So the runner's numbers say nothing
about them, which is why they sat in this file as NOT ASKED rather than as covered.

The harness is `/tmp/RunAll.kt`: it invokes each object's `main` reflectively and lets a @Test class go through
JUnitCore, so one call covers all four. Compiled with the same pure-JVM source set as the runner, cwd `app/`.

BASELINE, no mutation applied: MarkdownRendererTest 75 passed, MarkdownFenceTest 3, MarkdownMemoDiffTest 3
(3524 documents compared, 0 differences), MdPreviewTest 52 (a 330 KB model, 13992 items) - 133 cases, 0
failures.

FOUR PROBES, each a mutation the JUnit family already knows, each recompiled through this harness:

| mutation | reds in the JUnit family | object-main result |
| --- | --- | --- |
| `imageonly` | 4 | 133 cases, 0 failures |
| `tokenizeonce` | 5 | 133 cases, 0 failures |
| `slug` | 13 | 133 cases, 0 failures |
| `checkbox` | 10 | 133 cases, 0 failures |

32 failing JUnit case lines between them and not one of these 133 cases moves. That is information about the
mutation set, not a verdict on the suites: a mutation aimed at a paragraph that holds only a picture says
nothing about a fence, a memo diff or a model size. The honest conclusion is the narrow one - THESE SUITES ARE
NOT A SUPERSET OF THE JUNIT FAMILY. They answer a different, smaller question, and their 133 greens must not be
read as covering what the JUnit cases cover.

ONE MUTATION THAT DOES ASK THEM: `hr` - `reHr.matches` returns false, so no line can ever be a thematic break.
MarkdownRendererTest 73 passed, 2 failed: `hr` and `hr not list`. That is the first edit to MarkdownRenderer.kt
anything in this file has ever made, and it is the shape the other three need: a mutation written for what the
suite tests, not one borrowed from a suite it does not.

The edit, so it can be re-run without re-deriving it: in MarkdownRenderer.kt, `private object reHr`'s
`fun matches(l: String): Boolean {` gets `if (true) return false` as its first statement, and the file is
substituted for the real one in the compile set (only that file - see the harness mistake below).

A HARNESS MISTAKE WORTH KEEPING. The first two attempts substituted the scratch copy's path for every source
rather than only the mutated file, and produced 16 compile errors. The fix is one line - substitute the file
that exists in the scratch directory and nothing else - but a harness that quietly compiled a stale copy
instead would have printed a green that meant nothing at all.

THREE MORE MUTATIONS, ONE PER SUITE, EACH WRITTEN FOR WHAT THAT SUITE TESTS:

| mutation | edit | cases red |
| --- | --- | --- |
| `fenceblock` | one fence block is deleted from the grammar (`fenced_code_block_css` out of markdown.tmLanguage.json) | 1 of 3 |
| `hr` | `reHr.matches` returns false, so no line can be a thematic break | 1 of 3 (4 of 3524 documents differ) |
| `previewalign` | the preview's table header is built with `align = emptyList()` instead of the parser's spec | 2 of 52 |

The fence one is an asset edit like the theme's: MarkdownFenceTest reads the bundled grammar, so the way to ask
it a question is to change the grammar, not the Kotlin. Its guard is the count - the case asserts the grammar
declares 56 named blocks, and removing one reds it with 55.

The memo one is the differential case: `hr` makes the current parser disagree with the pre-memo one, and the
suite reports `4 of 3524 differ` with the first document quoted. That is the case working as intended - the
memo is only allowed to change nothing.

THE HARNESS CAN ONLY REPORT ONE FAILING SUITE PER RUN, and this is why the first probe round looked like it
stopped early. An object-main suite whose cases fail calls `System.exit(1)` (MarkdownMemoDiffTest's `main` does
it explicitly, and MarkdownRendererTest exits the same way), so the JVM is gone before the next suite's `main`
is reached. Each suite therefore has to be run in its own process when it is expected to fail; a harness that
runs all four in one JVM reports the first failure and silently omits the rest, which reads exactly like the
other three passing.

## The export and link layers: six mutations on the decision objects

The two features added after the check work have decision objects with their own tests - MdExportDone (the line
after a save, and whether there is a file to offer), MdPasteLink (a URL pasted over selected words), MdLinkRetarget
(an existing link's address changed from the clipboard). Same rule as everywhere else in this file: a green whose
failure has never been seen is not evidence yet.

| mutation | edit | cases red |
| --- | --- | --- |
| `exportnote` | the picker branch never appends the note (`if (false)`) | 1: savedElsewhereCarriesTheCountTheQuestionPromised |
| `exportoffer` | open and share are true whether or not a file was written | 1: theTwoActionsAreOfferedExactlyWhenAFileWasWritten |
| `pastescope` | the markdown-only gate is removed | 1: codeIsNeverGivenAMarkdownLink |
| `pasteempty` | the empty-selection guard is removed | 0 - see below |
| `retargetsame` | the same-address refusal is removed | 1: theSameAddressIsNoEditAtAll |
| `retargettitle` | the whitespace/parens refusal narrowed to empty-only | 1: aLinkWithATitleIsRefusedRatherThanLosingTheTitle |
| `pasteimage` | the `!` is never read, so a picture becomes a link | 1: aSelectionThatStartsWithABangAsksForAPicture |
| `retargetnest` | the bracket scan stops counting depth, so a nested label closes at the inner `]` | 4: the three caret cases and theInnermostLinkIsTheOneTheCaretIsIn |
| `retargetouter` | innermost preference weakened from `>` to `>=` on the label start | 0 - an equivalent mutant, see below |
| `exportkeys` | the two chords are named whether or not a file was written | 1: theLineCarriesTheTwoKeysThatActOnTheFile |

Five of the six red, which is what a case has to do before it counts.

`retargetouter` is the one silent mutation here that is NOT a redundant line and NOT a gap. `labelStart > bestLabelStart`
and `labelStart >= bestLabelStart` differ only when two links share a label start, and no document can produce that - a
label start is the index of a `[`, and one index cannot open two labels. No case could distinguish the two, so no case is
missing; the mutation is equivalent, which is a different finding from "nobody asked". Recorded so the next reader does
not spend a round rediscovering it.

The sixth is the same shape as `codespansnormalise` earlier in this file, and it was answered the same way.
`pasteempty` deleted `if (selection.isEmpty()) return Plan.Plain` from MdPasteLink.plan and red nothing, because
an empty selection falls through to the label check, which trims to nothing and refuses it there. The guard was
redundant rather than untested, so the guard is deleted, the case (nothingSelectedIsAnOrdinaryPaste) stays, and
the line that carries the floor says so in a comment where the next reader will meet it. Two checks where one
suffices is a line a reader will later treat as load-bearing and be afraid to touch.

## Asset mutations: the theme class

`MarkdownThemeTest` does not test a Kotlin object. It reads the bundled grammar and the theme JSON under
`app/src/main/assets/textmate` and asks whether every scope a reader can see has a rule, exactly one selector
claiming it, and a foreground or a font style at the end. So the mutation is an edit to a theme file, and the
script above does not carry these: it edits Kotlin sources only. Run them by hand, in a scratch copy of the
assets, with the working directory at `app/` - the test resolves `src/main/assets` relative to the process cwd,
so run from anywhere else and it reads nothing and says nothing useful.

    mkdir -p /tmp/mt-a/src/main && cp -r app/src/main/assets /tmp/mt-a/src/main/
    # edit /tmp/mt-a/src/main/assets/textmate/<theme>.json, then:
    cd /tmp/mt-a && java -cp "<classes>:<stdlib>:<junit>" org.junit.runner.JUnitCore app.keyport.ide.MarkdownThemeTest

| mutation | edit | cases red |
| --- | --- | --- |
| `themeheading` | darcula's heading rule loses the `heading.1..6.markdown` scopes, keeping `markup.heading` | 2 |
| `themebundled` | the same loss in ayu-dark, which is not the default theme | 2 |
| `themedouble` | `heading.1.markdown` is added to a second rule, so two selectors claim it | 1 |
| `themeforeground` | darcula's heading rule keeps its scope but loses `foreground` and `fontStyle` | 1 |

Four of the class's six cases red: everyVisibleMarkdownScopeHasARuleInEveryBundledTheme and
theScopesTheDeviceFoundGreyAreTheOnesWithARuleInEveryTheme (both on `themeheading` and on `themebundled`, which
is what makes the second one more than a darcula check), oneSelectorClaimsEachVisibleScope (`themedouble`), and
everyVisibleMarkdownScopeEndsWithAForegroundOrAFontStyle (`themeforeground`). Not asked: everyBundledThemeIsDiscovered
and aThemeThatOnlyBoldsAHeadingIsReportedByThatCase.

## Re-running a round

    python3 tools/qa/jvm/md_mutation_round.py --list          # the mutations this round knows
    python3 tools/qa/jvm/md_mutation_round.py <mutation>      # writes /tmp/mdmut-<mutation>.txt with the failing cases

The script (tools/qa/jvm/md_mutation_round.py) compiles the pure-JVM markdown sources and tests, applies the one edit,
runs JUnit over the classes, and writes the failing case names. A new mutation is added to its table and this document is
updated in the same round rather than at the end, so an interrupted round still leaves a true record.

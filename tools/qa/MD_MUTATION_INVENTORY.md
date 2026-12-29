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
| `MarkdownFenceTest` | 3 | - | NOT ASKED YET |
| `MarkdownMemoDiffTest` | 2 | - | NOT ASKED YET |
| `MarkdownRendererTest` | 2 | - | NOT ASKED YET |
| `MarkdownThemeTest` | 6 | themeheading, themebundled, themedouble, themeforeground (asset edits) | asked: those four -> 4 of 6 cases red, 6 red in all; must run with cwd=`app/` |
| `MdCodeTokenizerTest` | 6 | - | cannot run on a bare JVM (android/tm4e), so not asked here |
| `MdExportTest` | 5 | exportname, exportquestion, exportsingular, exportcount | asked: those four -> 5 of 5 cases red, 6 red in all |
| `MdPreviewTest` | 2 | - | NOT ASKED YET |

## Not asked yet

4 classes, 9 cases:

1. `MarkdownFenceTest` (3)
2. `MarkdownMemoDiffTest` (2)
3. `MarkdownRendererTest` (2)
4. `MdPreviewTest` (2)

The four object-`main` suites among them (MarkdownRendererTest, MarkdownFenceTest, MarkdownMemoDiffTest, MdPreviewTest)
run through their own runner rather than JUnit's, so asking them is a different harness call and not a different question.
`MdCodeTokenizerTest` cannot run on a bare JVM at all - it imports the tm4e grammar types - so it is asked by the Gradle
build or not at all. `MdCodeSpansTest` is asked by three mutations and 3 of its 15 cases red: `indexFor` and `runs` have
not been asked, so that class is partially asked and is not claimed as covered.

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

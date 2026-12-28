# Markdown test mutation inventory

WHAT THIS IS. One question per test class: is there a single edit to the code under test that makes a case in it fail?
A case whose failure has never been observed is not a passing case, it is a case nobody has asked a question - and the
difference between that and a case that checks nothing is only visible once the question has been put.

HOW A ROUND WORKS. One mutation per behaviour: a single edit to the product source, the whole pure-JVM markdown family
recompiled and run, and the failing case names recorded. A class is ASKED when a mutation aimed at the behaviour it
tests was run against it. A low red count on an asked class means the WRONG QUESTION was asked, not that the class is
weak: a slug mutation says nothing about footnote ordering, and reading its silence as a weakness is the same mistake as
reading a green as coverage.

NOT ASKED is not a verdict. The classes below marked NOT ASKED YET are not decoration and they are not covered - nobody
has asked them anything yet, and this file says so rather than counting their green as evidence.

## The mutations run so far

| mutation | edit to the code under test | cases red |
| --- | --- | --- |
| `scroll` | `MdScrollSync.itemForLine`: an item that starts exactly at the caret line no longer matches | 6 |
| `slug` | `MdAnchors.slug`: underscore and hyphen stop being part of the word | 13 |
| `find` | `MdFind.findAll`: the search returns nothing at all | 10 |
| `toc` | `MdToc.build`: a document with headings still writes no list | 11 |
| `images` | `MdImages.resolve`: every target resolves to Unsupported | 25 |
| `frontmatter` | `MdFrontMatter.count`: front matter is never skipped | 9 |

## Per class

| class | cases | what it was asked | verdict |
| --- | --- | --- | --- |
| `MdLinkCheckTest` | 18 | images, slug | asked: images, slug -> 9 red |
| `MdTocTest` | 10 | toc | asked: toc -> 8 red |
| `MdFindTest` | 9 | find | asked: find -> 7 red |
| `MdImagesTest` | 11 | images | asked: images -> 7 red |
| `MdAnchorsTest` | 9 | slug | asked: slug -> 6 red |
| `MdFrontMatterTest` | 11 | frontmatter | asked: frontmatter -> 5 red |
| `MdPercentPathTest` | 5 | images | asked: images -> 4 red |
| `MdScrollSyncTest` | 7 | scroll | asked: scroll -> 3 red |
| `MdImageItemTest` | 6 | images | asked: images -> 2 red |
| `MdLinksTest` | 6 | images | asked: images -> 2 red |
| `MdFootnoteRefTest` | 8 | slug | asked: slug -> 1 red |
| `MdSourceLinesTest` | 17 | frontmatter | asked: frontmatter -> 1 red |
| `MdTableCellImageTest` | 3 | images | asked: images -> 1 red |
| `MarkdownFenceTest` | 3 | - | NOT ASKED YET |
| `MarkdownMemoDiffTest` | 2 | - | NOT ASKED YET |
| `MarkdownRendererTest` | 2 | - | NOT ASKED YET |
| `MarkdownThemeTest` | 6 | - | NOT ASKED YET |
| `MdCheckboxTest` | 7 | - | NOT ASKED YET |
| `MdCodeCopyTest` | 11 | - | NOT ASKED YET |
| `MdCodeSpansTest` | 14 | - | NOT ASKED YET |
| `MdCodeTokenizeOnceTest` | 5 | - | NOT ASKED YET |
| `MdCodeTokenizerTest` | 6 | - | cannot run on a bare JVM (android/tm4e), so not asked here |
| `MdExportTest` | 5 | - | NOT ASKED YET |
| `MdHeadingRenameTest` | 8 | - | NOT ASKED YET |
| `MdHtmlCommentTest` | 9 | - | NOT ASKED YET |
| `MdHtmlTest` | 10 | - | NOT ASKED YET |
| `MdImageOnlyBlockTest` | 7 | - | NOT ASKED YET |
| `MdOutlineTest` | 6 | - | NOT ASKED YET |
| `MdPreviewTest` | 2 | - | NOT ASKED YET |
| `MdRemoteImagesTest` | 9 | - | NOT ASKED YET |
| `MdTaskToggleTest` | 9 | - | NOT ASKED YET |

## Not asked yet

17 classes, 115 cases. Ordered by what a user would feel first, so a round
that runs out of time runs out on the internal ones:

1. `MdCodeSpansTest` (14) - syntax colouring inside a fenced block, visible on every code block.
2. `MdTaskToggleTest` (9) - tapping a checkbox writes to the file.
3. `MdCheckboxTest` (7) - the box a task list draws.
4. `MdExportTest` (5) - what an exported file is called and where it goes.
5. `MdHeadingRenameTest` (8) - renaming a heading updates what points at it.
6. `MdOutlineTest` (6) - the outline a document produces.
7. `MdCodeCopyTest` (11) - the copy button on a code block.
8. `MdImageOnlyBlockTest` (7) - a block that holds only a picture draws no empty row.
9. `MdHtmlTest` (10) and `MdHtmlCommentTest` (9) - raw HTML and comments in a preview.
10. `MdRemoteImagesTest` (9) - an image fetched over the network.
11. `MarkdownThemeTest` (6) - a theme colours the grammar it is given.
12. `MdCodeTokenizeOnceTest` (5) - a block is tokenized once, not per slice.
13. `MarkdownFenceTest` (3), `MarkdownMemoDiffTest` (2), `MarkdownRendererTest` (2), `MdPreviewTest` (2) - the older
    object-`main` suites, which need their own runner rather than JUnit's.

`MdCodeTokenizerTest` (6) cannot run on a bare JVM at all - it imports the tm4e grammar types - so it is asked by the
Gradle build or not at all.

## Re-running a round

    python3 tools/qa/jvm/md_mutation_round.py --list          # the mutations this round knows
    python3 tools/qa/jvm/md_mutation_round.py <mutation>      # writes /tmp/mdmut-<mutation>.txt with the failing cases

The script (tools/qa/jvm/md_mutation_round.py) compiles the pure-JVM markdown sources and tests it can find, applies the one edit, runs JUnit over the
classes, and prints the failing case names. Its mutation table is the source of the "mutations run so far" section, so a
new mutation is added there first and this document is updated in the same round rather than at the end.

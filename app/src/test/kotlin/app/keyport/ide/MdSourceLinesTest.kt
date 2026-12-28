package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Every block and every item says which document line it came from.
 *
 * Without it the editor and the pane are two coordinate systems with nothing between them: the caret knows a line, the
 * pane knows an item, and no scroll can follow anything. A missing line is invisible - the pane still draws, it just
 * cannot be told where the reader is - so each kind of block is named here rather than trusted to the default.
 */
class MdSourceLinesTest {

    private val all = """
        # Title

        A paragraph

        ```kotlin
        val x = 1
        ```

            indented

        > quoted

        - item

        | a | b |
        |---|---|
        | 1 | 2 |

        ---
    """.trimIndent() + "\n"

    @Test fun everyKindOfBlockCarriesTheLineItStartsOn() {
        val blocks = Markdown.parse(all)
        val seen = blocks.map { it::class.simpleName to lineOf(it) }
        assertEquals(
            listOf(
                "Heading" to 0,
                "Paragraph" to 2,
                "CodeBlock" to 4,
                "CodeBlock" to 8,
                "BlockQuote" to 10,
                "ListBlock" to 12,
                "Table" to 14,
                "ThematicBreak" to 18,
            ),
            seen,
        )
    }

    @Test fun aBlockInsideAQuoteCarriesTheDocumentsLineNotTheQuotesOwn() {
        val q = Markdown.parse("intro\n\n> ## In the quote\n> body\n").filterIsInstance<MdBlock.BlockQuote>().single()
        assertEquals(2, q.line)
        val inner = q.blocks
        assertEquals("the heading inside the quote", 2, lineOf(inner[0]))
        assertEquals("and the paragraph after it", 3, lineOf(inner[1]))
    }

    @Test fun aListItemAndItsFirstBlockNameTheSameLine() {
        val list = Markdown.parse("- one\n- two\n\n- three\n").filterIsInstance<MdBlock.ListBlock>().single()
        assertEquals(0, list.line)
        assertEquals(listOf(0, 1, 3), list.items.map { it.line })
        assertEquals(listOf(0, 1, 3), list.items.map { lineOf(it.blocks[0]) })
    }

    @Test fun thePaneItemsCarryTheBlocksLine() {
        val items = MdFlatten.display(Markdown.parse("# Head\n\ntext\n\n```\ncode\n```\n\n| a |\n|---|\n| 1 |\n"))
        assertEquals(0, items.filterIsInstance<MdItem.Heading>().single().line)
        assertEquals(2, items.filterIsInstance<MdItem.Para>().single().line)
        assertEquals(4, items.filterIsInstance<MdItem.Code>().single().line)
        assertEquals(8, items.filterIsInstance<MdItem.TableRow>().first().line)
    }

    @Test fun aBulletCarriesItsItemsLine() {
        val items = MdFlatten.display(Markdown.parse("- one\n- two\n"))
        assertEquals(listOf(0, 1), items.filterIsInstance<MdItem.Bullet>().map { it.line })
    }

    @Test fun everySliceOfALongCodeBlockKnowsWhereItStarts() {
        val lines = (1..(MdFlatten.CODE_CHUNK_LINES + 5)).joinToString("\n")
        val items = MdFlatten.display(Markdown.parse("```\n$lines\n```\n"))
        val slices = items.filterIsInstance<MdItem.Code>()
        assertEquals(2, slices.size)
        assertEquals("the block starts on line 0, its first slice too", 0, slices[0].line)
        assertEquals("the second slice starts CODE_CHUNK_LINES into the block", MdFlatten.CODE_CHUNK_LINES, slices[1].line)
    }

    @Test fun aNotePrintedAtTheEndHasNoLineInTheDocument() {
        // The notes are printed where they are read, not where they were written, so placing them would point the pane at
        // a line that has nothing to do with them.
        val blocks = Markdown.parse("text[^1]\n\n[^1]: the note\n")
        val notes = blocks.last() as MdBlock.ListBlock
        assertEquals(-1, notes.line)
        assertEquals(-1, notes.items[0].line)
    }

    @Test fun aRuleCarriesTheLineItWasDrawnOn() {
        // THE RULE IS THE ONE BLOCK THAT COULD NOT BE PLACED. It was an object, so the pane drew the divider and answered
        // -1 when anything asked where it was: a scroll to it, or a contents link that landed on it, moved nothing.
        val blocks = Markdown.parse("text\n\n---\n\nmore\n")
        val rule = blocks.filterIsInstance<MdBlock.ThematicBreak>().single()
        assertEquals("the rule is on line 2, not the paragraph's line", 2, rule.line)
        val item = MdFlatten.display(blocks).filterIsInstance<MdItem.Rule>().single()
        assertEquals("the pane's rule names the same line the block does", 2, item.line)
    }

    @Test fun aRuleBelowFrontMatterKeepsTheDocumentLine() {
        // The front matter is SKIPPED, not trimmed: the rule is the seventh line of the file, and an index taken from the
        // trimmed document would say 3 - a line that holds the front matter's closing marker, not the rule.
        val blocks = Markdown.parse("---\na: 1\n---\n\nbody\n\n---\n")
        assertEquals(6, blocks.filterIsInstance<MdBlock.ThematicBreak>().single().line)
    }

    @Test fun everyTableRowCarriesTheLineItWasWrittenOn() {
        // THE ROW, NOT THE TABLE. Every body row used to take the header's line, which made a table one line to the pane
        // however many rows it had - the defect this whole suite exists for, one level below the block.
        val blocks = Markdown.parse("intro\n\n| a | b |\n|---|---|\n| 1 | 2 |\n| 3 | 4 |\n| 5 | 6 |\n")
        val table = blocks.filterIsInstance<MdBlock.Table>().single()
        assertEquals("the header keeps the table's own line", 2, table.line)
        assertEquals("each body row names the line it was written on", listOf(4, 5, 6), table.rowLines)
        val rows = MdFlatten.display(blocks).filterIsInstance<MdItem.TableRow>()
        assertEquals("the pane's rows: the header's line, then each row's own", listOf(2, 4, 5, 6), rows.map { it.line })
    }

    @Test fun aTableBelowFrontMatterNumbersItsRowsFromTheFile() {
        // The front matter is skipped, not trimmed, so the row lines have to carry the same offset the blocks do.
        val blocks = Markdown.parse("---\na: 1\n---\n\n| a |\n|---|\n| 1 |\n")
        val table = blocks.filterIsInstance<MdBlock.Table>().single()
        assertEquals("the header is the file's fifth line, not the trimmed document's second", 4, table.line)
        assertEquals("and the one body row is the seventh", listOf(6), table.rowLines)
    }

    @Test fun anImageCarriesTheLineOfTheBlockItSitsIn() {
        // AN IMAGE WAS THE ONE ITEM THAT COULD NOT SAY WHERE IT WAS. It carried -1 whether it stood in a paragraph or in
        // a list item, so the pane could not be told a line and could not name one back.
        val items = MdFlatten.display(Markdown.parse("para\n\nsee ![alt](p.png) here\n\n- item ![b](q.png)\n"))
        assertEquals("the paragraph's picture and the bullet's", listOf(2, 4), items.filterIsInstance<MdItem.Image>().map { it.line })
    }

    @Test fun anImageInsideAMultiLineParagraphNamesItsOwnLine() {
        // THE PICTURE'S OWN LINE, not the paragraph's. A span carries no line, but the block keeps its line breaks, so the
        // breaks walked past before the picture are its offset inside the block - this one is on the second line.
        val items = MdFlatten.display(Markdown.parse("one\ntwo ![alt](p.png)\nthree\n"))
        assertEquals(1, items.filterIsInstance<MdItem.Image>().single().line)
    }

    @Test fun aHardBreakIsALineToo() {
        // "one  \ntwo": two trailing spaces break the line, and the picture after them is on the second line, not the first.
        val items = MdFlatten.display(Markdown.parse("one  \ntwo ![alt](p.png)\n"))
        assertEquals(1, items.filterIsInstance<MdItem.Image>().single().line)
    }

    @Test fun aBreakInsideABoldRunMovesThePictureAfterIt() {
        // THE CASE THAT MAKES THE RETURN VALUE LOAD-BEARING: the break sits inside the bold run, so a walk that counted
        // only the paragraph's own top-level spans would put this picture on line 0.
        val items = MdFlatten.display(Markdown.parse("**one\ntwo** ![alt](p.png)\n"))
        assertEquals(1, items.filterIsInstance<MdItem.Image>().single().line)
    }

    @Test fun aPictureInsideALinkCountsTheLinesBeforeIt() {
        val items = MdFlatten.display(Markdown.parse("one\ntwo [![alt](p.png)](x)\n"))
        assertEquals(1, items.filterIsInstance<MdItem.Image>().single().line)
    }

    private fun lineOf(b: MdBlock): Int = when (b) {
        is MdBlock.Heading -> b.line
        is MdBlock.Paragraph -> b.line
        is MdBlock.CodeBlock -> b.line
        is MdBlock.BlockQuote -> b.line
        is MdBlock.ListBlock -> b.line
        is MdBlock.Table -> b.line
        is MdBlock.ThematicBreak -> b.line
    }
}

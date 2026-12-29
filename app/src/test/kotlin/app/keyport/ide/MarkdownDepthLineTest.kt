package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A DOCUMENT NESTED PAST THE PARSER'S GUARD STILL KNOWS WHERE IT IS.
 *
 * The parser stops recursing at 32 levels of quoting and hands the rest of the text back as one code block. That
 * block is built at the guard, and the source line of the block it replaces is sitting in the same scope one
 * argument away - so when it was built without that argument, every line inside 32 levels of nesting reached the
 * preview with no line at all, and the pane could not name the item a caret was on.
 *
 * The property: nothing the parser emits from a document that HAS a line may carry -1. -1 means "this block has no
 * place in the document", and it is right for the two things that genuinely have none (the footnote body, which is
 * printed where the notes are read, and the preview-failure message) - not for a block that is sitting on line 31.
 */
class MarkdownDepthLineTest {

    /** A document whose 40th line is nested 40 quotes deep, so the guard is reached at depth 32. */
    private fun deepDocument() = (1..40).joinToString("\n") { ">".repeat(it) + " level $it" }

    private fun lineOf(b: MdBlock): Int = when (b) {
        is MdBlock.Heading -> b.line
        is MdBlock.Paragraph -> b.line
        is MdBlock.CodeBlock -> b.line
        is MdBlock.BlockQuote -> b.line
        is MdBlock.ListBlock -> b.line
        is MdBlock.Table -> b.line
        is MdBlock.ThematicBreak -> b.line
    }

    private fun walk(bs: List<MdBlock>, out: MutableList<Pair<MdBlock, Int>>, depth: Int = 0) {
        for (b in bs) {
            out.add(b to depth)
            if (b is MdBlock.BlockQuote) walk(b.blocks, out, depth + 1)
        }
    }

    @Test fun theBlockTheGuardBuildsCarriesTheLineItStandsOn() {
        val all = ArrayList<Pair<MdBlock, Int>>()
        walk(Markdown.parse(deepDocument()), all)
        val guarded = all.last { (b, _) -> b is MdBlock.CodeBlock }
        assertEquals("the guard fires at depth 32", 32, guarded.second)
        // Line 32 of the document is `>>...>> level 32` - the block the guard replaces starts there, and that is line
        // index 31. Asserted as a number because the number is the whole finding: -1 was the defect.
        assertEquals("a block past the guard names its source line", 31, lineOf(guarded.first))
    }

    @Test fun nothingParsedFromADocumentCarriesNoLine() {
        val all = ArrayList<Pair<MdBlock, Int>>()
        walk(Markdown.parse(deepDocument()), all)
        val lost = all.filter { (b, _) -> lineOf(b) < 0 }
        assertTrue("blocks with no line at all: " + lost.map { it.first::class.simpleName + "@depth" + it.second }, lost.isEmpty())
    }
}

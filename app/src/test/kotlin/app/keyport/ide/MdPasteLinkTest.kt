package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The paste decision: a URL over selected words becomes a link, and nothing else changes. Every refusal below is a
 * decision - a wrong edit the reader has to notice and undo is worse than the typing this saves.
 */
class MdPasteLinkTest {

    private val md = MdPasteLink.MARKDOWN

    @Test fun aUrlOverSelectedWordsBecomesALinkAndTheCaretGoesAfterIt() {
        val p = MdPasteLink.plan(md, "the docs", "https://example.com/a")
        assertEquals(MdPasteLink.Plan.Linked("[the docs](https://example.com/a)", "[the docs](https://example.com/a)".length), p)
    }

    @Test fun aSelectionThatStartsWithABangAsksForAPicture() {
        val p = MdPasteLink.plan(md, "!logo", "https://example.com/l.png")
        assertEquals(MdPasteLink.Plan.Linked("![logo](https://example.com/l.png)", "![logo](https://example.com/l.png)".length), p)
    }

    @Test fun nothingSelectedIsAnOrdinaryPaste() {
        assertEquals(MdPasteLink.Plan.Plain, MdPasteLink.plan(md, "", "https://example.com"))
    }

    @Test fun aPasteThatIsNotAUrlReplacesTheSelectionAsAlways() {
        for (t in listOf("print(1)", "./notes.md", "a sentence", "ftp", "https://exa mple.com", "")) {
            assertEquals("clipboard '$t'", MdPasteLink.Plan.Plain, MdPasteLink.plan(md, "words", t))
        }
    }

    @Test fun codeIsNeverGivenAMarkdownLink() {
        // The same paste, in a Python file: the selection must be replaced, not wrapped.
        assertEquals(MdPasteLink.Plan.Plain, MdPasteLink.plan("source.python", "result", "https://example.com"))
    }

    @Test fun aSelectionWithBracketsOrLinesIsLeftAlone() {
        for (sel in listOf("a [b]", "a ]b", "one\ntwo")) {
            assertEquals("selection '$sel'", MdPasteLink.Plan.Plain, MdPasteLink.plan(md, sel, "https://example.com"))
        }
    }

    @Test fun theCaretLandsAfterTheClosingParenSoTheNextWordIsNotInsideTheLink() {
        val p = MdPasteLink.plan(md, "x", "https://e.co") as MdPasteLink.Plan.Linked
        assertEquals("the caret is at the end of what was inserted", p.text.length, p.caretAfter)
        assertTrue("the inserted text is the whole link", p.text.endsWith(")"))
    }

    @Test fun aMailtoAddressIsALinkToo() {
        val p = MdPasteLink.plan(md, "write to us", "mailto:hi@example.com")
        assertEquals(MdPasteLink.Plan.Linked("[write to us](mailto:hi@example.com)", "[write to us](mailto:hi@example.com)".length), p)
    }
}

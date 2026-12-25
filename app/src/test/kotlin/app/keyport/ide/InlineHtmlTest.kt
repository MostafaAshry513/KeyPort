package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Inline HTML for the tags the pane can draw, and nothing else: what it cannot draw stays visible. */
class InlineHtmlTest {

    private fun p(src: String) = Markdown.parseInline(src)
    private fun text(src: String) = Markdown.plainText(p(src))

    @Test fun boldAndItalicAndCode() {
        assertEquals(listOf(MdSpan.Bold(listOf(MdSpan.Text("x")))), p("<b>x</b>"))
        assertEquals(listOf(MdSpan.Bold(listOf(MdSpan.Text("x")))), p("<strong>x</strong>"))
        assertEquals(listOf(MdSpan.Italic(listOf(MdSpan.Text("x")))), p("<i>x</i>"))
        assertEquals(listOf(MdSpan.Italic(listOf(MdSpan.Text("x")))), p("<em>x</em>"))
        assertEquals(listOf(MdSpan.Code("x")), p("<code>x</code>"))
    }

    @Test fun brIsALineBreak() {
        assertEquals(listOf(MdSpan.Text("a"), MdSpan.LineBreak(true), MdSpan.Text("b")), p("a<br>b"))
        assertEquals(listOf(MdSpan.Text("a"), MdSpan.LineBreak(true), MdSpan.Text("b")), p("a<br/>b"))
    }

    @Test fun nestingClosesInnerFirst() {
        assertEquals("a b c", text("<b>a <i>b</i> c</b>"))
        val nested = p("<b>a <i>b</i> c</b>").single() as MdSpan.Bold
        assertTrue("the italic survives inside the bold", nested.children.any { it is MdSpan.Italic })
        assertEquals("ac", text("<b>a<b>c</b></b>"))
    }

    @Test fun anAnchorTakesItsAddressAndItsWords() {
        val link = p("see <a href=\"https://x.io/p\">the page</a>").filterIsInstance<MdSpan.Link>().single()
        assertEquals("the address comes from the attribute", "https://x.io/p", link.url)
        assertEquals("the words come from between the tags", "the page", Markdown.plainText(link.children))
        assertEquals("https://x.io/q", p("<a href='https://x.io/q'>q</a>").filterIsInstance<MdSpan.Link>().single().url)
    }

    @Test fun anAnchorWithoutAnHrefStaysVisible() {
        val spans = p("see <a name=\"top\">here</a>")
        assertEquals("see <a name=\"top\">here</a>", Markdown.plainText(spans))
        assertTrue("nothing was turned into a link", spans.none { it is MdSpan.Link })
    }

    @Test fun mismatchedAndUnclosedTagsKeepTheirMarkup() {
        // a close with no open is not swallowed: it stays visible as text, and the pair it sits inside still applies
        assertEquals("a</i> b", text("<b>a</i> b</b>"))
        assertTrue("the stray close is still visible", p("<b>a</i> b</b>").single() is MdSpan.Bold)
        // a tag that is never closed is not guessed at either
        assertEquals("<b>a", text("<b>a"))
    }

    @Test fun unknownTagsStayVisible() {
        assertEquals("x <span>y</span>", text("x <span>y</span>"))
        assertEquals("a <div>b</div> c", text("a <div>b</div> c"))
    }

    @Test fun codeIsNeverHtml() {
        val spans = p("`<b>` is literal")
        assertEquals("<b> is literal", Markdown.plainText(spans))
        assertTrue("the sample is a Code span, not bold", spans.any { it is MdSpan.Code })
    }

    @Test fun ordinaryTextIsUntouched() {
        assertEquals(listOf(MdSpan.Text("2 < 3 and 4 > 1")), p("2 < 3 and 4 > 1"))
        assertEquals("plain words", text("plain words"))
    }
}

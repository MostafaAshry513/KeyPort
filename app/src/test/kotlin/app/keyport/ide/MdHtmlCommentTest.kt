package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** HTML comments: blanked out of the pane, with line numbers and code spans left alone. */
class MdHtmlCommentTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(MdHtml.blankComments(src)), null)
    private fun text(items: List<MdItem>) = items.joinToString("|") {
        when (it) {
            is MdItem.Heading -> it.pieces.joinToString("") { p -> p.text }
            is MdItem.Para -> it.pieces.joinToString("") { p -> p.text }
            is MdItem.Bullet -> it.pieces.joinToString("") { p -> p.text }
            is MdItem.Checkbox -> it.pieces.joinToString("") { p -> p.text }
            is MdItem.Code -> it.code
            else -> ""
        }
    }

    @Test fun aCommentParagraphIsNotDrawn() {
        val drawn = text(items("<!-- PROJECT SHIELDS -->\n\nreal words\n"))
        assertTrue(drawn, !drawn.contains("SHIELDS"))
        assertTrue(drawn, drawn.contains("real words"))
    }

    @Test fun aMultiLineCommentIsNotDrawn() {
        val drawn = text(items("<!--\n  author note\n  second line\n-->\n\nreal words\n"))
        assertTrue(drawn, !drawn.contains("author note"))
        assertTrue(drawn, drawn.contains("real words"))
    }

    @Test fun wordsAroundAnInlineCommentSurvive() {
        val drawn = text(items("before <!-- hidden --> after\n"))
        assertTrue(drawn, drawn.contains("before"))
        assertTrue(drawn, drawn.contains("after"))
        assertTrue(drawn, !drawn.contains("hidden"))
    }

    @Test fun aCommentInsideAFenceIsCode() {
        val drawn = text(items("```\n<!-- kept -->\n```\n"))
        assertTrue(drawn, drawn.contains("<!-- kept -->"))
    }

    @Test fun aCommentInsideAnInlineSpanIsText() {
        val drawn = text(items("use `<!-- kept -->` here\n"))
        assertTrue(drawn, drawn.contains("<!-- kept -->"))
    }

    @Test fun lineNumbersBelowACommentDoNotMove() {
        // the whole reason the comment is blanked rather than deleted: a tick edits the line the parser reported
        val src = "<!-- note\nnote continued -->\n\n- [ ] first\n- [x] second\n"
        val boxes = items(src).filterIsInstance<MdItem.Checkbox>()
        assertEquals(listOf(3, 4), boxes.map { it.line })
    }

    @Test fun anUnterminatedCommentBlanksToTheEnd() {
        val drawn = text(items("real words\n\n<!-- never closed\nmore text\n"))
        assertTrue(drawn, drawn.contains("real words"))
        assertTrue(drawn, !drawn.contains("more text"))
    }

    @Test fun theTextKeepsItsLengthSoOffsetsDoNotMove() {
        // line numbers are one promise; character offsets are the other, and a dropped "<!--" broke it by four
        for (src in listOf("a <!-- x --> b\n", "<!-- one -->\n<!-- two -->\n", "before <!--\nmulti\n--> after\n")) {
            assertEquals(src, src.length, MdHtml.blankComments(src).length)
        }
    }

    @Test fun aDocumentWithoutCommentsIsUnchanged() {
        val src = "## Title\n\n- item\n"
        assertEquals(src, MdHtml.blankComments(src))
    }
}

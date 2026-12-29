package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Retargeting an existing link: the span that changes is the inside of the parens, and nothing else does. Every refusal
 * below is a decision - a link with a title loses the title if the target span is replaced, which is the reader having
 * to notice and retype something this feature was supposed to save.
 */
class MdLinkRetargetTest {

    private val md = MdPasteLink.MARKDOWN
    private val doc = "see [the docs](https://old.example) now"
    private val old = "https://old.example"
    private val new = "https://new.example/a"

    private fun retarget(text: String, caret: Int, clip: String = new, scope: String = md) =
        MdLinkRetarget.plan(scope, text, caret, clip)

    @Test fun aCaretInTheLabelRetargetsThatLinksTargetAndNothingElse() {
        val p = retarget(doc, doc.indexOf("docs")) as MdLinkRetarget.Plan.Retarget
        val start = doc.indexOf(old)
        assertEquals("the span is the target, not the link", start, p.start)
        assertEquals("the span ends at the closing paren", start + old.length, p.end)
        assertEquals(new, p.replacement)
        // The resulting text, built the way a caller would: proves the span and the replacement agree.
        val result = doc.substring(0, p.start) + p.replacement + doc.substring(p.end)
        assertEquals("see [the docs](https://new.example/a) now", result)
        assertEquals("the caret is just after the closing paren", result.indexOf(')') + 1, p.caret)
    }

    @Test fun aCaretInsideTheTargetRetargetsTheSameSpan() {
        val p = retarget(doc, doc.indexOf(old) + 3) as MdLinkRetarget.Plan.Retarget
        assertEquals(doc.indexOf(old), p.start)
    }

    @Test fun anImageLinkIsRetargetedTheSameWay() {
        val text = "![logo](https://old.example)"
        val p = retarget(text, 3) as MdLinkRetarget.Plan.Retarget
        val result = text.substring(0, p.start) + p.replacement + text.substring(p.end)
        assertEquals("![logo](https://new.example/a)", result)
    }

    @Test fun aCaretOutsideEveryLinkDoesNothing() {
        assertEquals(MdLinkRetarget.Plan.Plain, retarget(doc, doc.length - 1))
        assertEquals(MdLinkRetarget.Plan.Plain, retarget("no links here", 3))
    }

    @Test fun aLinkWithATitleIsRefusedRatherThanLosingTheTitle() {
        val text = "see [the docs](https://old.example \"the title\") now"
        assertEquals(MdLinkRetarget.Plan.Plain, retarget(text, text.indexOf("docs")))
    }

    @Test fun theSameAddressIsNoEditAtAll() {
        assertEquals(MdLinkRetarget.Plan.Plain, retarget(doc, doc.indexOf("docs"), clip = old))
    }

    @Test fun aClipboardThatIsNotAUrlChangesNothing() {
        for (c in listOf("print(1)", "./notes.md", "a sentence", "")) {
            assertEquals("clipboard '$c'", MdLinkRetarget.Plan.Plain, retarget(doc, doc.indexOf("docs"), clip = c))
        }
    }

    @Test fun codeIsNeverGivenAMarkdownEdit() {
        assertEquals(MdLinkRetarget.Plan.Plain, retarget(doc, doc.indexOf("docs"), scope = "source.python"))
    }

    @Test fun theInnermostLinkIsTheOneTheCaretIsIn() {
        val text = "[outer [inner](https://old.example) tail](https://outer.example)"
        val p = retarget(text, text.indexOf("inner")) as MdLinkRetarget.Plan.Retarget
        val result = text.substring(0, p.start) + p.replacement + text.substring(p.end)
        assertEquals("[outer [inner](https://new.example/a) tail](https://outer.example)", result)
        assertTrue("the outer target is untouched: $result", result.contains("https://outer.example"))
    }
}

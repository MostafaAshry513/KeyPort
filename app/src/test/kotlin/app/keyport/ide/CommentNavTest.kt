package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GO: NEXT / PREVIOUS COMMENT - the prefix comes from CommentSyntax, the search starts at the NEXT line, it does not wrap,
 * a block-delimiter language is walked by its delimiters, and a language with no comment has nothing to walk.
 */
class CommentNavTest {
    private val py = "def f():\n    # one\n    return 1\n\n    # two\n    return 2\n"

    @Test fun theNextCommentIsFound() {
        assertEquals(1, CommentNav.step(py, 0, true, "source.python"))
        assertEquals("asking for the next one from a comment moves on", 4, CommentNav.step(py, 1, true, "source.python"))
    }

    @Test fun thePreviousCommentIsFound() {
        assertEquals(1, CommentNav.step(py, 4, false, "source.python"))
        assertEquals("asking for the previous one from a comment moves back", 1, CommentNav.step(py, 4, false, "source.python"))
    }

    @Test fun itDoesNotWrap() {
        assertNull("nothing below the last comment", CommentNav.step(py, 4, true, "source.python"))
        assertNull("nothing above the first comment", CommentNav.step(py, 1, false, "source.python"))
    }

    @Test fun aBlockDelimiterLanguageIsWalkedByItsDelimiters() {
        val html = "<p>a</p>\n<!-- note -->\n<p>b</p>"
        assertEquals(1, CommentNav.step(html, 0, true, "text.html.basic"))
        val css = "a { }\n * continuation\nb { }"
        assertEquals(1, CommentNav.step(css, 0, true, "source.css"))
    }

    @Test fun aLanguageWithNoCommentHasNothingToWalk() {
        assertNull(CommentNav.step("a\nb", 0, true, "text.plain"))
        assertNull(CommentNav.step("a\nb", 0, true, null))
        assertNull(CommentNav.step("", 0, true, "source.python"))
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Next Comment\", id = \"go.nextComment\", \"\") { stepComment(true) }"))
        assertTrue(act.contains("Cmd(\"Go: Previous Comment\", id = \"go.prevComment\", \"\") { stepComment(false) }"))
        assertTrue(act.contains("\"go.nextComment\" to { stepComment(true) }"))
        assertTrue(act.contains("\"go.prevComment\" to { stepComment(false) }"))
        val helper = Regex("private fun stepComment\\(forward: Boolean\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("CommentNav.step("))
        assertTrue("the scope decides the syntax", helper.contains("doc.scope"))
        assertTrue("the caret is moved", helper.contains("jumpToLine("))
        assertTrue("nothing to move to is said out loud", helper.contains("No comment"))
    }
}

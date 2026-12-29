package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SELECT THE COMMENT BLOCK - the run of contiguous comment lines around the caret, a blank line ending it, and a
 * caret outside any comment refused. The predicate both commands share is pinned here too.
 */
class CommentBlockTest {
    private val py = "def f():\n    # one\n    # two\n\n    # three\n    return 1\n"

    @Test fun theRunAroundTheCaretIsTheBlock() {
        assertEquals(1 to 2, CommentBlock.range(py, 1, "source.python"))
        assertEquals("any line of the run answers the same block", 1 to 2, CommentBlock.range(py, 2, "source.python"))
        assertEquals("a blank line ends the run", 4 to 4, CommentBlock.range(py, 4, "source.python"))
    }

    @Test fun aCaretOutsideACommentIsRefused() {
        assertNull(CommentBlock.range(py, 0, "source.python"))
        assertNull(CommentBlock.range(py, 5, "source.python"))
        assertNull(CommentBlock.range("", 0, "source.python"))
        assertNull(CommentBlock.range(py, 99, "source.python"))
    }

    @Test fun aLanguageWithNoCommentHasNoBlock() {
        assertNull(CommentBlock.range("a\nb", 0, "text.plain"))
        assertNull(CommentBlock.range("a\nb", 0, null))
    }

    @Test fun theSharedPredicateAnswersForBothShapes() {
        assertTrue(CommentLines.isComment("    # note", "source.python"))
        assertTrue(CommentLines.isComment("// note", "source.java"))
        assertTrue(CommentLines.isComment("<!-- note -->", "text.html.basic"))
        assertTrue(CommentLines.isComment(" * continuation", "source.css"))
        assertTrue(CommentLines.isComment(" */", "source.css"))
        assertFalse(CommentLines.isComment("code();", "source.java"))
        assertFalse(CommentLines.isComment("", "source.java"))
        assertFalse("a language with no comment has no comment lines", CommentLines.isComment("# x", "text.plain"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select the Comment Block\", id = \"edit.selectCommentBlock\", \"\") { selectCommentBlock() }"))
        assertTrue(act.contains("\"edit.selectCommentBlock\" to { selectCommentBlock() }"))
        val helper = Regex("private fun selectCommentBlock\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("CommentBlock.range("))
        assertTrue("the scope decides the syntax", helper.contains("doc.scope"))
        assertTrue("the block is selected", helper.contains("setSelectionRegion("))
        assertTrue("no block is said out loud", helper.contains("not in a comment"))
    }
}

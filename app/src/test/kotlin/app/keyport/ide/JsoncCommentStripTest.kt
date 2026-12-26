package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The strip behind the jsonc checker, as pure text: comments out, strings left alone, length unchanged.
 *
 * These are the cases a naive stripper gets wrong, and the first one is why the scanner is BracketTools' single walk
 * rather than a second one written here - a `//` inside a string is a string, not a comment.
 */
class JsoncCommentStripTest {
    @Test fun aLineCommentIsBlankedAndTheLengthIsKept() {
        val src = "{\"a\": 1} // note"
        val out = BracketTools.stripComments(src)
        assertEquals(src.length, out.length)
        // "// note" is seven characters, and the space before it was never a comment character
        assertEquals("{\"a\": 1} " + " ".repeat(7), out)
    }

    @Test fun aBlockCommentIsBlankedAndItsNewlinesStay() {
        val src = "{\n/* one\n   two */\n\"a\": 1\n}"
        val out = BracketTools.stripComments(src)
        assertEquals(src.length, out.length)
        assertEquals(src.count { it == '\n' }, out.count { it == '\n' })
        // "/* one" is six characters and "   two */" is nine; the newlines between them stay newlines
        assertEquals("{\n" + " ".repeat(6) + "\n" + " ".repeat(9) + "\n\"a\": 1\n}", out)
    }

    @Test fun aSlashSlashInsideAStringIsNotAComment() {
        val src = "{\"url\": \"http://x\"} // note"
        val out = BracketTools.stripComments(src)
        assertTrue("the url must survive untouched", out.contains("\"http://x\""))
        assertFalse("the comment must not", out.contains("note"))
    }

    @Test fun anEscapedQuoteDoesNotCloseTheString() {
        val src = "{\"k\": \"a\\\"//b\"} // note"
        val out = BracketTools.stripComments(src)
        assertTrue(out.contains("a\\\"//b"))
        assertFalse(out.contains("note"))
    }

    @Test fun aLineCommentAtTheEndWithNoNewlineIsBlankedToTheEnd() {
        val src = "{\"a\": 1} //"
        assertEquals("{\"a\": 1} " + " ".repeat(2), BracketTools.stripComments(src))
    }

    @Test fun anUnclosedBlockCommentBlanksToTheEndOfTheFile() {
        val src = "{\"a\": 1}\n/* never closed"
        val out = BracketTools.stripComments(src)
        assertEquals(src.length, out.length)
        assertFalse(out.contains("never"))
    }

    @Test fun aFileWithNoCommentIsReturnedUnchanged() {
        val src = "{\"a\": [1, 2, 3]}"
        assertEquals(src, BracketTools.stripComments(src))
    }
}

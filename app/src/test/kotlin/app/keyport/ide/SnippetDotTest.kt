package app.keyport.ide

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The after-dot question the third snippet publisher asks before it publishes, walked at its boundaries.
 *
 * THE DEFECT THIS HOLDS SHUT. SnippetLanguage published the pack on every auto-completion request. After `foo.` the
 * computed prefix is empty and an empty prefix matches every snippet, so a member request was answered with the whole
 * pack - 62 rows over the nine scopes that take this path.
 *
 * BOTH DIRECTIONS ARE ASKED. A false answer where there is a dot brings the pack back to member requests; a true answer
 * where there is no dot hides the pack from the states it belongs to - the direction that loses rows, and the one that
 * makes every unreadable position answer false.
 */
class SnippetDotTest {

    private fun line(s: String): (Int) -> Char = { i -> s[i] }

    @Test
    fun aCaretRightAfterADotIsAfterADot() {
        assertTrue(SnippetDot.afterDot(4, line("foo.")))
        assertTrue("the dot at the start of a line", SnippetDot.afterDot(1, line(".")))
        assertTrue("a dot with text after it, caret between them", SnippetDot.afterDot(2, line("a.b")))
        assertTrue("a line ending in a carriage return", SnippetDot.afterDot(4, line("foo.\r")))
        assertTrue("two dots", SnippetDot.afterDot(3, line("a..")))
    }

    @Test
    fun aCaretAnywhereElseIsNot() {
        assertFalse("before the first character", SnippetDot.afterDot(0, line("foo.")))
        assertFalse("after a letter", SnippetDot.afterDot(3, line("foo")))
        assertFalse("after a space the dot's line has moved on", SnippetDot.afterDot(5, line("foo. ")))
        assertFalse("an empty line", SnippetDot.afterDot(0, line("")))
        assertFalse("a dot two characters back", SnippetDot.afterDot(3, line("a.b")))
        assertFalse("a negative column", SnippetDot.afterDot(-1, line("foo.")))
    }

    @Test
    fun aPositionTheReaderRefusesLeavesThePackAlone() {
        // the real reader is content.charAt(line, column), which throws for a column the line does not have
        assertFalse("a column past the end of the line", SnippetDot.afterDot(9, line("foo.")))
        assertFalse("a line the document does not have", SnippetDot.afterDot(1) { _: Int ->
            throw IndexOutOfBoundsException("no such line")
        })
        assertFalse("a reference that was invalidated", SnippetDot.afterDot(1) { _: Int ->
            throw IllegalStateException("dirty content")
        })
    }
}

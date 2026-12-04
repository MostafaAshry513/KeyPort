package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BracketToolsTest {
    @Test fun autoCloseOpener() {
        val e = BracketTools.autoClose("foo ", 4, '(')!!
        assertEquals("foo ()", e.apply("foo "))
        assertEquals(5, e.selStart)
    }

    @Test fun autoCloseSkippedBeforeWord() {
        assertNull(BracketTools.autoClose("abc", 0, '('))
    }

    @Test fun typeOverCloser() {
        val e = BracketTools.autoClose("f()", 2, ')')!!
        assertEquals("f()", e.apply("f()"))
        assertEquals(3, e.selStart)
    }

    @Test fun quoteAfterWordIsApostrophe() {
        assertNull(BracketTools.autoClose("don", 3, '\''))
        assertEquals("\"\"", BracketTools.autoClose("", 0, '"')!!.apply(""))
    }

    @Test fun backspaceDeletesEmptyPair() {
        val e = BracketTools.backspace("a()b", 2)!!
        assertEquals("ab", e.apply("a()b"))
        assertEquals(1, e.selStart)
        assertNull(BracketTools.backspace("a(x)b", 2))
    }

    @Test fun surroundKeepsInnerSelected() {
        val e = BracketTools.surround("a word b", 2, 6, '(')!!
        assertEquals("a (word) b", e.apply("a word b"))
        assertEquals(3, e.selStart)
        assertEquals(7, e.selEnd)
        assertNull(BracketTools.surround("abc", 1, 1, '('))
        assertNull(BracketTools.surround("abc", 0, 2, 'x'))
    }

    @Test fun enterBetweenBracesGivesThreeLines() {
        val t = "  {}"
        val e = BracketTools.enterBetween(t, 3, "    ")!!
        assertEquals("  {\n      \n  }", e.apply(t))
        assertEquals(3 + 1 + 2 + 4, e.selStart)
        assertNull(BracketTools.enterBetween("{x}", 2))
    }

    @Test fun enclosingIsInnermost() {
        val t = "a(b[c]d)e"
        assertEquals(3 to 5, BracketTools.enclosing(t, 4))
        assertEquals(1 to 7, BracketTools.enclosing(t, 2))
        assertNull(BracketTools.enclosing(t, 0))
    }

    @Test fun selectEnclosingGrows() {
        val t = "a(b[c]d)e"
        assertEquals(4 to 5, BracketTools.selectEnclosing(t, 4, 4))
        assertEquals(3 to 6, BracketTools.selectEnclosing(t, 4, 5))
        assertEquals(2 to 7, BracketTools.selectEnclosing(t, 3, 6))
        assertEquals(1 to 8, BracketTools.selectEnclosing(t, 2, 7))
        assertNull(BracketTools.selectEnclosing(t, 1, 8))
    }

    @Test fun bracketInStringOrCommentIsIgnored() {
        val t = "x(\")\" /* ) */ y)"
        val m = BracketTools.codeMask(t)
        assertEquals(t.length - 1, BracketTools.findMatch(t, 1, m))
        val c = "// (\nz"
        assertNull(BracketTools.enclosing(c, 5))
    }
}

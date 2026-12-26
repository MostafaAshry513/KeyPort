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

    @Test fun typeOverIsItsOwnDecision() {
        // The skip is asked for by the caller before it decides whether the caret is inside a string, because a closing
        // quote is typed from inside one. These cases pin the decision itself: same character after the caret, skip.
        val q = BracketTools.typeOver("\"A\"", 2, '"')!!
        assertEquals("\"A\"", q.apply("\"A\""))
        assertEquals(3, q.selStart)
        assertEquals(2, BracketTools.typeOver("()", 1, ')')!!.selStart)
        assertNull(BracketTools.typeOver("A", 0, '"'))
        assertNull(BracketTools.typeOver("a", 1, '('))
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

    // The jump keeps the caret's side of the bracket, so a second jump returns to where the first one started. Keying
    // the target on the direction of the match made the round trip land one column left: 2 -> 5 -> 1 on "x(ab)".
    @Test fun jumpTargetRoundTripReturnsToTheStart() {
        assertEquals(5, BracketTools.jumpTarget("x(ab)", 2))
        assertEquals(2, BracketTools.jumpTarget("x(ab)", 5))
    }

    @Test fun jumpTargetFromBeforeTheOpenerIsSymmetric() {
        assertEquals(4, BracketTools.jumpTarget("x(ab)", 1))
        assertEquals(1, BracketTools.jumpTarget("x(ab)", 4))
    }

    @Test fun jumpTargetNullWhenNoBracket() {
        assertNull(BracketTools.jumpTarget("x(ab)", 3))
        assertNull(BracketTools.jumpTarget("abc", 1))
    }

    @Test fun bracketInStringOrCommentIsIgnored() {
        val t = "x(\")\" /* ) */ y)"
        val m = BracketTools.codeMask(t)
        assertEquals(t.length - 1, BracketTools.findMatch(t, 1, m))
        val c = "// (\nz"
        assertNull(BracketTools.enclosing(c, 5))
    }

    @Test fun theEndOfTheTopLevelValueIsPastTheClosingBracket() {
        assertEquals(8, BracketTools.endOfTopLevelValue("{\"a\": 1} garbage"))
        assertEquals(6, BracketTools.endOfTopLevelValue("[1, 2]  \n"))
        assertEquals(8, BracketTools.endOfTopLevelValue("{\"a\": 1}"))
    }

    @Test fun aBracketInsideAStringIsNotStructure() {
        val src = "{\"a\": \"}\"}"
        assertEquals(src.length, BracketTools.endOfTopLevelValue(src))
    }

    @Test fun noTopLevelValueOrAnUnclosedOneAnswersMinusOne() {
        assertEquals(-1, BracketTools.endOfTopLevelValue("not json"))
        assertEquals(-1, BracketTools.endOfTopLevelValue("{\"a\": 1"))
    }

    @Test fun aCommentIsContentUnlessTheCallerSaysOtherwise() {
        // the JSON checker passes no comment syntax, because in JSON a comment is exactly what makes the file invalid
        assertEquals(8, BracketTools.endOfTopLevelValue("{\"a\": 1} // note"))
        assertEquals(8, BracketTools.endOfTopLevelValue("{\"a\": 1} // note", listOf("//"), true))
    }
}

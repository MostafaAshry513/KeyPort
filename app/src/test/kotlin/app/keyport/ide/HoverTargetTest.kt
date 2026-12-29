package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HoverTargetTest {
    private val line = "x = f(a)"

    @Test fun aCaretOnALetterIsOnAName() {
        assertTrue(HoverTarget.underCaret(line, 0))
        assertTrue(HoverTarget.underCaret(line, 4))
    }

    @Test fun aCaretJustPastANameIsStillOnIt() {
        // the caret sits after the last character typed, so col 1 is the end of "x"
        assertTrue(HoverTarget.underCaret(line, 1))
        assertTrue(HoverTarget.underCaret("a", 1))
    }

    @Test fun anUnderscoreIsPartOfAName() {
        assertTrue(HoverTarget.underCaret("_tmp = 1", 0))
        assertTrue(HoverTarget.underCaret("a_b", 1))
    }

    @Test fun aDigitCountsBecauseTheServerAnswersAboutItsType() {
        // measured: pylsp answers int's docstring for 42, so the caret is on something the server has an answer about
        assertTrue(HoverTarget.underCaret("x = 42", 4))
        assertTrue(HoverTarget.underCaret("x = 42", 5))
    }

    @Test fun aCaretOnADigitInsideANameIsOnThatName() {
        assertTrue(HoverTarget.underCaret("x1 = 1", 0))
        assertTrue("the caret is between x and 1, inside the name", HoverTarget.underCaret("x1 = 1", 1))
        assertTrue(HoverTarget.underCaret("foo2()", 3))
        assertTrue(HoverTarget.underCaret("_3d = 1", 1))
    }

    @Test fun aBlankLineHasNoNameOnIt() {
        assertFalse(HoverTarget.underCaret("", 0))
        assertFalse(HoverTarget.underCaret("", 3))
    }

    @Test fun whitespaceAndPunctuationHaveNoName() {
        assertFalse(HoverTarget.underCaret("    ", 2))
        assertFalse(HoverTarget.underCaret(")", 0))
        assertFalse(HoverTarget.underCaret("  =  ", 2))
    }

    @Test fun theBarNamesTheAnswerBeforeItGivesIt() {
        assertEquals("x\nint([x]) -> integer", HoverTarget.bar("x", "int([x]) -> integer"))
    }

    @Test fun theNameIsThereEvenWhenThereIsNoAnswer() {
        assertEquals("a\nNo info", HoverTarget.bar("a", "No info"))
    }

    @Test fun anEmptyNameLeavesTheBodyAlone() {
        assertEquals("int([x]) -> integer", HoverTarget.bar("", "int([x]) -> integer"))
    }
}

package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: WRAP THE SELECTION IN BRACKETS - the four pairs go on the ends, the pair the reader named is the pair that comes
 * off, a different pair nests instead of removing, and nothing to wrap is answered with null.
 */
class BracketWrapTest {
    @Test fun everyPairWrapsBothEnds() {
        assertEquals("(a b)", BracketWrap.toggle("a b", BracketWrap.Pair.ROUND))
        assertEquals("[a b]", BracketWrap.toggle("a b", BracketWrap.Pair.SQUARE))
        assertEquals("{a b}", BracketWrap.toggle("a b", BracketWrap.Pair.CURLY))
        assertEquals("<a b>", BracketWrap.toggle("a b", BracketWrap.Pair.ANGLE))
    }

    @Test fun theSamePairComesOffAgain() {
        for (p in BracketWrap.Pair.values()) {
            val once = BracketWrap.toggle("value", p)!!
            assertEquals("a second run removes what the first added", "value", BracketWrap.toggle(once, p))
        }
    }

    @Test fun aDifferentPairNestsInsteadOfRemoving() {
        assertEquals("[(a)]", BracketWrap.toggle("(a)", BracketWrap.Pair.SQUARE))
        assertEquals("{(a)}", BracketWrap.toggle("(a)", BracketWrap.Pair.CURLY))
        assertEquals("(x)", BracketWrap.toggle("x", BracketWrap.Pair.ROUND))
    }

    @Test fun halfAPairIsNotAPair() {
        assertFalse(BracketWrap.isWrapped("(a", BracketWrap.Pair.ROUND))
        assertFalse(BracketWrap.isWrapped("a)", BracketWrap.Pair.ROUND))
        assertFalse(BracketWrap.isWrapped("(a]", BracketWrap.Pair.ROUND))
        assertFalse("one character cannot carry two", BracketWrap.isWrapped("(", BracketWrap.Pair.ROUND))
        assertTrue(BracketWrap.isWrapped("()", BracketWrap.Pair.ROUND))
    }

    @Test fun nothingToWrapIsRefused() {
        assertNull(BracketWrap.toggle("", BracketWrap.Pair.ROUND))
        assertNull(BracketWrap.toggle("   ", BracketWrap.Pair.SQUARE))
        assertNull(BracketWrap.toggle("\n\t ", BracketWrap.Pair.CURLY))
    }

    @Test fun aMultiLineSelectionKeepsItsLines() {
        assertEquals("(a\nb)", BracketWrap.toggle("a\nb", BracketWrap.Pair.ROUND))
        assertEquals("a\nb", BracketWrap.toggle("(a\nb)", BracketWrap.Pair.ROUND))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Wrap the Selection in Brackets...\", \"\") { wrapSelectionInBrackets() }"))
        assertTrue(act.contains("\"edit.wrapBrackets\" to { wrapSelectionInBrackets() }"))
        val helper = Regex("private fun wrapSelectionInBrackets\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the selection is required before any list is shown", helper.contains("if (!c.isSelected)"))
        assertTrue(helper.contains("BracketWrap.isWrapped(body, p)"))
        assertTrue("the pair is a choice, not a hard-coded character", helper.contains("BracketWrap.Pair.values()"))
        val apply = Regex("private fun applyBracketWrap\\(pair: BracketWrap.Pair\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(apply.contains("BracketWrap.toggle("))
        assertTrue("one batch edit, one undo", apply.contains("beginBatchEdit()") && apply.contains("endBatchEdit()"))
        assertTrue(apply.contains("doc.dirty = true"))
    }
}

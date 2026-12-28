package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: REMOVE THE DUPLICATE WORDS - the first occurrence stays with its separator, a dropped word takes its own
 * separator with it so no comma dangles, the suffix stays, and the comparison is case-insensitive with the first
 * spelling winning.
 */
class DuplicateWordsTest {
    @Test fun theFirstOccurrenceStays() {
        assertEquals("a b", DuplicateWords.remove("a b a"))
        assertEquals("flag one two", DuplicateWords.remove("flag one two one"))
    }

    @Test fun theDroppedWordTakesItsSeparatorWithIt() {
        assertEquals("a, b", DuplicateWords.remove("a, b, a"))
        assertEquals("a; b", DuplicateWords.remove("a; b; a"))
        assertEquals("a | b", DuplicateWords.remove("a | b | a"))
    }

    @Test fun theCaseIsIgnoredAndTheFirstSpellingWins() {
        assertEquals("A b", DuplicateWords.remove("A b a"))
        assertEquals("\"a\" \"b\"", DuplicateWords.remove("\"a\" \"b\" \"a\""))
    }

    @Test fun theSuffixStays() {
        assertEquals("a b  ", DuplicateWords.remove("a b a  "))
        assertEquals("  a b", DuplicateWords.remove("  a b a"))
    }

    @Test fun theWordsKeepTheirOwnPunctuation() {
        assertEquals("[a] [b]", DuplicateWords.remove("[a] [b] [a]"))
        assertEquals("#a #b", DuplicateWords.remove("#a #b #a"))
    }

    @Test fun aMultiLineSelectionDedupesAcrossItsLines() {
        assertEquals("a b\nc", DuplicateWords.remove("a b\na\nc"))
    }

    @Test fun nothingDroppedIsRefused() {
        assertNull(DuplicateWords.remove(""))
        assertNull(DuplicateWords.remove("a b c"))
        assertNull("one word is not a list", DuplicateWords.remove("a"))
        assertNull(DuplicateWords.remove("   "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Remove the Duplicate Words\", \"\") { removeDuplicateWords() }"))
        assertTrue(act.contains("\"edit.dedupeWords\" to { removeDuplicateWords() }"))
        val helper = Regex("private fun removeDuplicateWords\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("DuplicateWords.remove("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing dropped is said out loud", helper.contains("No duplicate words"))
    }
}

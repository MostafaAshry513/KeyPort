package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SORT THE SELECTED WORDS - the words move between the separators, the separators stay where they were, and a
 * line that is already in order is answered with null rather than rewritten.
 */
class WordSortTest {
    @Test fun theCommasStayWhereTheyAre() {
        assertEquals("json, os, sys", WordSort.sort("os, sys, json"))
        assertEquals("a; b; c", WordSort.sort("c; b; a"))
        assertEquals("a | b | c", WordSort.sort("c | b | a"))
    }

    @Test fun aWordKeepsItsOwnPunctuation() {
        assertEquals("\"a\" \"b\"", WordSort.sort("\"b\" \"a\""))
        assertEquals("[a] [b]", WordSort.sort("[b] [a]"))
        assertEquals("#a #b", WordSort.sort("#b #a"))
    }

    @Test fun theLeadingAndTrailingSpaceStayAtTheEnds() {
        assertEquals("    a b c  ", WordSort.sort("    c b a  "))
        assertEquals("\ta b", WordSort.sort("\tb a"))
    }

    @Test fun caseIsIgnoredAndTheTiebreakIsTheText() {
        assertEquals("Apple apple", WordSort.sort("apple Apple"))
        assertEquals("Alpha beta Gamma", WordSort.sort("Gamma beta Alpha"))
    }

    @Test fun nothingToSortIsRefused() {
        assertNull("one word is not a list", WordSort.sort("word"))
        assertNull(WordSort.sort(""))
        assertNull(WordSort.sort("   "))
        assertNull("already in order", WordSort.sort("a b c"))
        assertNull("already in order, case-insensitively", WordSort.sort("Apple apple"))
    }

    @Test fun aMultiLineSelectionSortsAcrossItsLines() {
        assertEquals("a\nb\nc", WordSort.sort("c\nb\na"))
        assertEquals("a b\nc", WordSort.sort("c b\na"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Sort the Selected Words\", \"\") { sortSelectedWords() }"))
        assertTrue(act.contains("\"edit.sortWords\" to { sortSelectedWords() }"))
        val helper = Regex("private fun sortSelectedWords\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the caret's line is the scope when nothing is selected", helper.contains("c.leftLine"))
        assertTrue(helper.contains("WordSort.sort("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("already-ordered is said, not silently ignored", helper.contains("already in order"))
    }
}

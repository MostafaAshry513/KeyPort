package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SORT THE SELECTED LINES BY THEIR LAST WORD - the key is the last run of non-space text, compared case-insensitively
 * with the line as the tiebreak, blank lines kept at the end, and nothing to sort refused.
 */
class LastWordSortTest {
    @Test fun aNameListSortsBySurname() {
        assertEquals(listOf("Grace Hopper", "Ada Lovelace", "Alan Turing"),
            LastWordSort.sort(listOf("Alan Turing", "Ada Lovelace", "Grace Hopper")))
    }

    @Test fun aKeyValueListSortsByValue() {
        assertEquals(listOf("b=1", "a=2", "c=3"), LastWordSort.sort(listOf("c=3", "b=1", "a=2")))
        assertEquals(listOf("x: apple", "y: banana"), LastWordSort.sort(listOf("y: banana", "x: apple")))
    }

    @Test fun theKeyIsCaseInsensitiveAndTheLineBreaksTies() {
        assertEquals(listOf("a apple", "b Apple"), LastWordSort.sort(listOf("b Apple", "a apple")))
        assertEquals(listOf("a apple", "b Apple"), LastWordSort.sort(listOf("b Apple", "a apple")))
    }

    @Test fun blankLinesAreKeptAtTheEnd() {
        assertEquals(listOf("a 1", "b 2", ""), LastWordSort.sort(listOf("", "b 2", "a 1")))
    }

    @Test fun aSingleWordLineSortsByThatWord() {
        assertEquals("apple", LastWordSort.lastWord("apple"))
        assertEquals("z", LastWordSort.lastWord("  a z  "))
        assertEquals("", LastWordSort.lastWord("   "))
    }

    @Test fun nothingToSortIsRefused() {
        assertNull(LastWordSort.sort(emptyList()))
        assertNull(LastWordSort.sort(listOf("one line")))
        assertNull(LastWordSort.sort(listOf("", "  ")))
        assertNull("already in order", LastWordSort.sort(listOf("a 1", "b 2")))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Sort the Selected Lines by Their Last Word\", id = \"edit.sortByLastWord\", \"\") { sortLinesByLastWord() }"))
        assertTrue(act.contains("\"edit.sortByLastWord\" to { sortLinesByLastWord() }"))
        val helper = Regex("private fun sortLinesByLastWord\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("LastWordSort.sort("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to sort is said out loud", helper.contains("Nothing to sort"))
    }
}

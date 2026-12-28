package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: FIND THE NEXT OCCURRENCE OF THE SELECTION - the next place the selected text appears, wrapping at the end, with
 * the same rules the multi-caret Select Next Occurrence uses.
 */
class FindNextSelectionTest {
    private val doc = "alpha beta alpha gamma alpha"

    @Test fun theNextOccurrenceAfterTheSelectionIsFound() {
        val hit = MultiOps.nextOccurrence(doc, listOf(Sel(0, 5)), "alpha")!!
        assertEquals(11, hit.start)
        assertEquals(16, hit.end)
    }

    @Test fun itWrapsToTheFirstOccurrenceAtTheEnd() {
        val hit = MultiOps.nextOccurrence(doc, listOf(Sel(23, 28)), "alpha")!!
        assertEquals("wrapped back to the first one", 0, hit.start)
    }

    @Test fun aTextThatAppearsOnceHasNoOtherOccurrence() {
        assertNull(MultiOps.nextOccurrence("only one here", listOf(Sel(0, 4)), "only"))
        assertNull(MultiOps.nextOccurrence(doc, listOf(Sel(0, 5)), ""))
    }

    @Test fun thePreviousOccurrenceBeforeTheSelectionIsFound() {
        val hit = MultiOps.prevOccurrence(doc, listOf(Sel(23, 28)), "alpha")!!
        assertEquals(11, hit.start)
        assertEquals(16, hit.end)
    }

    @Test fun itWrapsToTheLastOccurrenceAtTheTop() {
        val hit = MultiOps.prevOccurrence(doc, listOf(Sel(0, 5)), "alpha")!!
        assertEquals("wrapped to the last one", 23, hit.start)
    }

    @Test fun aNeedleThatStartsWhereTheSelectionDoesIsSkipped() {
        val hit = MultiOps.prevOccurrence(doc, listOf(Sel(11, 16)), "alpha")!!
        assertEquals("the one under the selection is not its own previous", 0, hit.start)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Find the Next Occurrence of the Selection\", \"\") { findNextOccurrence() }"))
        assertTrue(act.contains("\"edit.findNextSelection\" to { findNextOccurrence() }"))
        assertTrue(act.contains("Cmd(\"Edit: Find the Previous Occurrence of the Selection\", \"\") { findPrevOccurrence() }"))
        assertTrue(act.contains("\"edit.findPrevSelection\" to { findPrevOccurrence() }"))
        val helper = Regex("private fun findNextOccurrence\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.findNextSelection\", \"Select the text to find first\"); return }"))
        assertTrue(helper.contains("MultiOps.nextOccurrence(ed.text.toString(), listOf(Sel(c.left, c.right)), needle)"))
        assertTrue(helper.contains("ed.setSelectionRegion(p.line, p.column, q.line, q.column)"))
        assertTrue(helper.contains("\"No other occurrence\""))
    }
}

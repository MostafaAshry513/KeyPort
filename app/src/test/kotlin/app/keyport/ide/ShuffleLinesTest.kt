package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SHUFFLE THE SELECTED LINES - the multiset is preserved, a seed is deterministic, blank lines stay at the end, and
 * fewer than two lines is refused.
 */
class ShuffleLinesTest {
    private val rows = listOf("a", "b", "c", "d", "e")

    @Test fun nothingIsLostAndNothingIsInvented() {
        val out = ShuffleLines.shuffle(rows, 7)!!
        assertEquals("the same lines, in some order", rows.sorted(), out.sorted())
        assertEquals(rows.size, out.size)
    }

    @Test fun theSeedIsDeterministic() {
        assertEquals(ShuffleLines.shuffle(rows, 42)!!, ShuffleLines.shuffle(rows, 42)!!)
    }

    @Test fun differentSeedsUsuallyDiffer() {
        val orders = (1..8).mapNotNull { ShuffleLines.shuffle(rows, it) }.toSet()
        assertTrue("eight seeds produced one order: $orders", orders.size > 1)
    }

    @Test fun blankLinesStayAtTheEnd() {
        val out = ShuffleLines.shuffle(listOf("a", "", "b", "  ", "c"), 3)!!
        assertEquals(5, out.size)
        assertEquals("the last two are the blank lines", listOf("", "  "), out.takeLast(2))
    }

    @Test fun fewerThanTwoLinesIsRefused() {
        assertNull(ShuffleLines.shuffle(listOf("one"), 1))
        assertNull(ShuffleLines.shuffle(listOf("", "  "), 1))
        assertNull(ShuffleLines.shuffle(emptyList(), 1))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Shuffle the Selected Lines\", id = \"edit.shuffleLines\", \"\") { shuffleSelectedLines() }"))
        assertTrue(act.contains("\"edit.shuffleLines\" to { shuffleSelectedLines() }"))
        val helper = Regex("private fun shuffleSelectedLines\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ShuffleLines.shuffle("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to shuffle is said out loud", helper.contains("Nothing to shuffle"))
    }
}

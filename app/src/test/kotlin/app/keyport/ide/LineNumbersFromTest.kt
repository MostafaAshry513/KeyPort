package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: NUMBER THE SELECTED LINES FROM... - the first item gets the number the reader typed, the count is still the
 * number of items, and the default start keeps `Number the Selected Lines` answering exactly as it did.
 */
class LineNumbersFromTest {
    private fun applied(content: String, first: Int, last: Int, start: Int): String {
        val plan = LineNumbers.plan(content, first, last, start)
        var out = content
        for (e in plan.edits.asReversed()) out = out.substring(0, e.start) + e.text + out.substring(e.end)
        return out
    }

    @Test fun theFirstItemGetsTheNumberThatWasTyped() {
        assertEquals("5. a\n6. b", applied("a\nb", 0, 1, 5))
        assertEquals("0. a\n1. b", applied("a\nb", 0, 1, 0))
    }

    @Test fun theCountIsStillTheNumberOfItems() {
        assertEquals(2, LineNumbers.plan("a\nb", 0, 1, 5).count)
        assertEquals(2, LineNumbers.plan("a\n\nb", 0, 2, 100).count)
    }

    @Test fun theDefaultStartIsOne() {
        assertEquals("1. a\n2. b", applied("a\nb", 0, 1, 1))
        assertEquals(LineNumbers.plan("a\nb", 0, 1, 1).edits.map { it.text },
            LineNumbers.plan("a\nb", 0, 1).edits.map { it.text })
    }

    @Test fun anExistingNumberIsStillReplaced() {
        assertEquals("7. a", applied("3. a", 0, 0, 7))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Number the Selected Lines From...\", \"\") { numberSelectedLinesFrom() }"))
        assertTrue(act.contains("\"edit.numberLinesFrom\" to { numberSelectedLinesFrom() }"))
        assertTrue("the plain command keeps its own id", act.contains("\"edit.numberLines\" to { numberSelectedLines() }"))
        val helper = Regex("private fun numberSelectedLinesFrom\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("LineNumbers.plan("))
        assertTrue("the start is asked for", helper.contains("promptInput("))
        assertTrue("a non-number is refused", helper.contains("Not a number"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
    }
}

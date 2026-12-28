package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SORT LINES NATURALLY - numbers inside text are read as numbers, text case-insensitively, a shorter line first, and
 * a tie falls back to the exact text so the order is total.
 */
class NaturalSortTest {
    @Test fun numbersInsideTextSortAsNumbers() {
        assertEquals(listOf("item2", "item10"), NaturalSort.sort(listOf("item10", "item2")))
        assertEquals(listOf("v1.9", "v1.10"), NaturalSort.sort(listOf("v1.10", "v1.9")))
        assertEquals(listOf("step 2", "step 10"), NaturalSort.sort(listOf("step 10", "step 2")))
    }

    @Test fun leadingZerosDoNotMatterAndTheTextIsCaseInsensitive() {
        assertEquals("equal numbers fall back to the exact text, so 007 sorts before 7",
            listOf("a007", "a7"), NaturalSort.sort(listOf("a7", "a007")))
        assertEquals("case does not decide the order, only the exact-text tiebreak does",
            listOf("Item2", "item2"), NaturalSort.sort(listOf("item2", "Item2")))
        assertTrue("so they are ordered, not equal", NaturalSort.compare("Item2", "item2") != 0)
        assertEquals(listOf("A", "b"), NaturalSort.sort(listOf("b", "A")))
    }

    @Test fun aShorterLineComesFirstAndTiesAreTotal() {
        assertEquals(listOf("item", "item2"), NaturalSort.sort(listOf("item2", "item")))
        assertTrue("equal lines compare equal", NaturalSort.compare("x", "x") == 0)
        assertEquals("a stable order for equal lines", listOf("x", "x"), NaturalSort.sort(listOf("x", "x")))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Sort Lines Naturally (numbers inside text)\", \"\") { editOp { EditOps.sortLinesNatural(it) } }"))
        assertTrue(act.contains("\"edit.sortNatural\" to { editOp { EditOps.sortLinesNatural(it) } }"))
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        val fn = Regex("fun sortLinesNatural\\(ed: CodeEditor\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(ops)?.groupValues?.get(1) ?: ""
        assertTrue("the same scope rule as the other sorts", fn.contains("if (!ed.cursor.isSelected)"))
        assertTrue(fn.contains("NaturalSort.sort(lines)"))
        assertTrue("a block already in order is left alone", fn.contains("if (sorted == lines) return"))
    }
}

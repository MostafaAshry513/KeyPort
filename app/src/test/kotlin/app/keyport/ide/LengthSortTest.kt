package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SORT LINES BY LENGTH - shortest first or longest first, equal lengths keeping their original order, and a block already
 * in order refused. The two palette commands are wired to this one function.
 */
class LengthSortTest {
    private val rows = listOf("ccc", "a", "bb")

    @Test fun theShortestComesFirst() {
        assertEquals(listOf("a", "bb", "ccc"), LengthSort.sort(rows, false))
    }

    @Test fun theLongestComesFirst() {
        assertEquals(listOf("ccc", "bb", "a"), LengthSort.sort(rows, true))
    }

    @Test fun equalLengthsKeepTheirOriginalOrder() {
        assertEquals("a stable sort, not a second alphabetical one", listOf("a", "cc", "bb"),
            LengthSort.sort(listOf("cc", "bb", "a"), false))
        assertEquals("descending, and the two equal lengths keep their order", listOf("aa", "bb", "c"),
            LengthSort.sort(listOf("aa", "c", "bb"), true))
    }

    @Test fun nothingToSortIsRefused() {
        assertNull(LengthSort.sort(listOf("a"), false))
        assertNull(LengthSort.sort(emptyList(), false))
        assertNull("already shortest first", LengthSort.sort(listOf("a", "bb"), false))
        assertNull("already longest first", LengthSort.sort(listOf("bb", "a"), true))
    }

    @Test fun theCommandsAreWiredToThisFunction() {
        val ops = File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assertTrue(ops.contains("LengthSort.sort(lines, desc)"))
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("\"edit.sortLength\" to { editOp { EditOps.sortLinesByLength(it) } }"))
        assertTrue(act.contains("\"edit.sortLengthDesc\" to { editOp { EditOps.sortLinesByLength(it, true) } }"))
    }
}

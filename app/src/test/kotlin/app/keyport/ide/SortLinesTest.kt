package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * SORTING LINES THE WAY A READER EXPECTS: case does not decide the order, and the exact text decides a tie.
 *
 * Ordinal sorting puts `Zebra` before `apple`. That is correct for bytes and wrong for the thing a person actually sorts - a
 * word list, a set of labels, an import block - so the cases below are the ones that distinction shows up in, including the
 * two that must NOT change: indentation travelling with its line, and a script without case sorting as it always did.
 */
class SortLinesTest {
    @Test fun caseDoesNotDecideTheOrder() {
        assertEquals(listOf("apple", "Banana", "Zebra"), EditOps.sortBlock(listOf("Zebra", "apple", "Banana"), false))
    }

    @Test fun descendingIsThatSameOrderReversed() {
        assertEquals(listOf("Zebra", "Banana", "apple"), EditOps.sortBlock(listOf("Zebra", "apple", "Banana"), true))
        val lines = listOf("Zebra", "apple", "Banana")
        assertEquals(EditOps.sortBlock(lines, false).reversed(), EditOps.sortBlock(lines, true))
    }

    @Test fun linesThatDifferOnlyInCaseHaveAFixedOrder() {
        // The exact text breaks the tie, so the answer does not depend on which the sort happened to leave first.
        assertEquals(listOf("B", "b"), EditOps.sortBlock(listOf("b", "B"), false))
        assertEquals(listOf("b", "B"), EditOps.sortBlock(listOf("b", "B"), true))
    }

    @Test fun indentationTravelsWithItsLine() {
        // A leading space sorts before a letter, and that is the line's own text - the sort never re-indents anything.
        assertEquals(listOf("  b", "a"), EditOps.sortBlock(listOf("a", "  b"), false))
    }

    @Test fun textWithoutCaseSortsByCodePointExactlyAsBefore() {
        assertEquals(listOf("أول", "ثاني"), EditOps.sortBlock(listOf("ثاني", "أول"), false))
    }

    @Test fun duplicatesAndAlreadySortedListsAreLeftAlone() {
        assertEquals(listOf("a", "a", "B"), EditOps.sortBlock(listOf("a", "B", "a"), false))
        val sorted = listOf("a", "b", "c")
        assertEquals(sorted, EditOps.sortBlock(sorted, false))
        assertEquals(listOf("c", "b", "a"), EditOps.sortBlock(listOf("c", "b", "a"), true))
    }

    @Test fun theEditorPathStillGoesThroughTheBlockSort() {
        // The commands are unchanged; what changed is the order they ask for. A sort written inline in the editor would not be
        // covered by any of the cases above.
        val src = java.io.File("src/main/kotlin/app/keyport/ide/EditOps.kt").readText()
        assert(Regex("val sorted = sortBlock\\(lines, desc\\)").containsMatchIn(src))
    }
}

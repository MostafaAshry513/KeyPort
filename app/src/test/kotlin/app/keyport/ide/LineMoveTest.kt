package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MOVING LINES WITH SEVERAL CARETS: the ordering rule first, because that is where this goes wrong.
 *
 * Two carets on adjacent lines are a block that keeps its own order; runs separated by untouched lines move independently; the
 * edges refuse. A per-caret loop gets all three wrong, and the failure looks like lines swapping under some caret counts, which is
 * exactly what this file exists to pin.
 */
class LineMoveTest {
    @Test fun oneLineMovesOneStepAndTheOthersCloseUp() {
        val p = LineMove.plan(listOf("a", "b", "c"), setOf(1), down = true)
        assertEquals(listOf("a", "c", "b"), p.lines)
        assertEquals(mapOf(1 to 2), p.moved)
        assertTrue(p.changed)
        val up = LineMove.plan(listOf("a", "b", "c"), setOf(1), down = false)
        assertEquals(listOf("b", "a", "c"), up.lines)
        assertEquals(mapOf(1 to 0), up.moved)
    }

    @Test fun adjacentLinesAreOneBlockNotTwoMoves() {
        // Down: the pair keeps its order and swaps with the line below it.
        val down = LineMove.plan(listOf("a", "b", "c"), setOf(0, 1), down = true)
        assertEquals(listOf("c", "a", "b"), down.lines)
        assertEquals(mapOf(0 to 1, 1 to 2), down.moved)
        // Up: the same pair swaps with the line above it.
        val up = LineMove.plan(listOf("a", "b", "c", "d"), setOf(1, 2), down = false)
        assertEquals(listOf("b", "c", "a", "d"), up.lines)
        assertEquals(mapOf(1 to 0, 2 to 1), up.moved)
    }

    @Test fun runsSeparatedByAnUntouchedLineMoveIndependently() {
        val down = LineMove.plan(listOf("a", "b", "c", "d"), setOf(0, 2), down = true)
        assertEquals(listOf("b", "a", "d", "c"), down.lines)
        assertEquals(mapOf(0 to 1, 2 to 3), down.moved)
    }

    @Test fun theEdgesRefuseAndSayNothingMoved() {
        assertFalse(LineMove.plan(listOf("a", "b"), setOf(0), down = false).changed)
        assertFalse(LineMove.plan(listOf("a", "b"), setOf(1), down = true).changed)
        // A block that runs to the end of the file cannot move down either, and its carets stay where they were.
        assertFalse(LineMove.plan(listOf("a", "b", "c"), setOf(1, 2), down = true).changed)
        assertFalse(LineMove.plan(emptyList(), setOf(0), down = true).changed)
        assertFalse(LineMove.plan(listOf("a"), emptySet(), down = true).changed)
    }

    @Test fun oneRunThatCanMoveStillMovesWhenAnotherCannot() {
        // The bottom pair is against the end, the top line is not: the top one moves, the pair stays.
        val p = LineMove.plan(listOf("a", "b", "c", "d"), setOf(0, 2, 3), down = true)
        assertEquals(listOf("b", "a", "c", "d"), p.lines)
        assertEquals(mapOf(0 to 1), p.moved)
    }

    /** The wiring: several carets take the ordering path, one caret keeps the block swap it always had. */
    @Test fun theCommandRoutesOnCaretCountAndTheEditorUsesThePlan() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(Regex("Cmd\\(\"Edit: Move Line Up\", id = \"edit.moveLineUp\", \"Alt\\+Up\"\\) \\{ moveLine\\(false\\) }").containsMatchIn(act))
        assertTrue(Regex("Cmd\\(\"Edit: Move Line Down\", id = \"edit.moveLineDown\", \"Alt\\+Down\"\\) \\{ moveLine\\(true\\) }").containsMatchIn(act))
        assertTrue(
            "several carets go through moveLinesAll",
            Regex("private fun moveLine\\(down: Boolean\\) \\{[\\s\\S]{0,300}?if \\(kp != null && kp\\.extras\\.isNotEmpty\\(\\)\\) \\{ kp\\.moveLinesAll\\(down\\); return }").containsMatchIn(act),
        )
        val ed = File("src/main/kotlin/app/keyport/ide/KpEditor.kt").readText()
        assertTrue("the editor asks LineMove for the ordering", Regex("val plan = LineMove\\.plan\\(lines, moving, down\\)").containsMatchIn(ed))
        assertTrue("and refuses with a reason when nothing can move", ed.contains("The last line cannot move down"))
    }
}

package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * ALT+CLICK'S DECISION, WITHOUT THE EDITOR.
 *
 * The branch that brought same-line carets tested the whole gesture through Robolectric, which needs an Android runtime.
 * The decision underneath it is a pure function - [MultiOps.toggleCaret] takes the text, the primary caret, the extra
 * carets and the clicked offset, and answers with the complete caret set or a named refusal - so the part that can be
 * wrong in a way a reader notices is measurable on a JVM.
 *
 * The contract, and every case below is one clause of it:
 *  - a click where no caret is adds an extra caret THERE and leaves the primary exactly where it was;
 *  - two empty carets on one line at different offsets are two carets, not one;
 *  - a click on an existing extra removes that extra and does not touch the primary;
 *  - a click on the primary removes it and promotes a survivor, because the editor always has a primary;
 *  - the last caret cannot be removed;
 *  - a click inside a selection is refused WITH A REASON, not silently turned into a caret that normalize would swallow.
 */
class CaretToggleTest {

    private val text = "abcdef"

    private fun toggle(primary: Sel, extras: List<Sel>, offset: Int) = MultiOps.toggleCaret(text, primary, extras, offset)

    @Test fun aClickWhereNoCaretIsAddsAnExtraOnTheSameLine() {
        val r = toggle(Sel(2, 2), emptyList(), 4)
        assertTrue("refused: $r", r is CaretToggle.Changed)
        r as CaretToggle.Changed
        assertEquals("the extra lands where the click was", listOf(Sel(4, 4)), r.extras)
    }

    @Test fun thePrimaryDoesNotMoveWhenAnExtraIsAdded() {
        val r = toggle(Sel(2, 2), emptyList(), 4) as CaretToggle.Changed
        assertEquals("adding a caret must not move the one every single-caret reader uses", Sel(2, 2), r.primary)
    }

    @Test fun twoEmptyCaretsOnOneLineStayTwo() {
        val first = toggle(Sel(2, 2), emptyList(), 4) as CaretToggle.Changed
        val second = toggle(first.primary, first.extras, 1) as CaretToggle.Changed
        assertEquals("both are kept, and neither is merged away", 2, second.extras.size)
        assertTrue("the one from the first click survives: ${second.extras}", Sel(4, 4) in second.extras)
        assertTrue("and the new one is there: ${second.extras}", Sel(1, 1) in second.extras)
        assertEquals(Sel(2, 2), second.primary)
    }

    @Test fun aClickOnAnExistingExtraRemovesItAndLeavesThePrimary() {
        val r = toggle(Sel(2, 2), listOf(Sel(4, 4)), 4) as CaretToggle.Changed
        assertEquals("the extra is gone", emptyList<Sel>(), r.extras)
        assertEquals("and the primary did not move", Sel(2, 2), r.primary)
    }

    @Test fun aClickOnThePrimaryRemovesItAndPromotesASurvivor() {
        val r = toggle(Sel(2, 2), listOf(Sel(4, 4)), 2) as CaretToggle.Changed
        assertEquals("a survivor becomes the primary", Sel(4, 4), r.primary)
        assertEquals("and it is not also left among the extras", emptyList<Sel>(), r.extras)
    }

    @Test fun theLastCaretCannotBeRemoved() {
        val r = toggle(Sel(2, 2), emptyList(), 2)
        assertTrue("refused: $r", r is CaretToggle.Refused)
        assertEquals("the last caret stays", (r as CaretToggle.Refused).reason)
    }

    @Test fun aClickInsideASelectionIsRefusedWithAReason() {
        // a caret placed inside a live selection would be swallowed by the next normalize, so the click says so instead
        val r = toggle(Sel(1, 4), emptyList(), 2)
        assertTrue("refused: $r", r is CaretToggle.Refused)
        assertTrue("the reason names the selection: ${(r as CaretToggle.Refused).reason}",
            r.reason.contains("selection"))
    }

    @Test fun aClickOutsideTheDocumentIsRefused() {
        assertTrue(toggle(Sel(2, 2), emptyList(), -1) is CaretToggle.Refused)
        assertTrue(toggle(Sel(2, 2), emptyList(), text.length + 1) is CaretToggle.Refused)
    }

    @Test fun aClickAtTheEndOfTheLineIsACaretNotARefusal() {
        val r = toggle(Sel(2, 2), emptyList(), text.length)
        assertTrue("the end of the text is a position, not past it: $r", r is CaretToggle.Changed)
        assertEquals(listOf(Sel(text.length, text.length)), (r as CaretToggle.Changed).extras)
    }
}

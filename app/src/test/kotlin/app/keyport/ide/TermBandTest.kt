package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE BAND MUST NEVER EAT THE PANE IT EXISTS TO SIT BESIDE.
 *
 * The terminal replaced the editor column in every orientation, so a document and a terminal could never be on screen
 * together and the debugger could not be driven from the keyboard. The band fixes that only if the editor keeps a usable
 * height: a band that leaves four lines of code is the same defect wearing a different shape.
 *
 * Both floors are asserted over the whole plausible range of window heights, not only the sizes measured on the device,
 * because the failure this guards against is a future window size nobody thought about.
 */
class TermBandTest {
    private fun editor(windowDp: Int) = windowDp - TermBand.height(windowDp)

    @Test fun theMeasuredLandscapeWindowGetsABandAndKeepsTheEditor() {
        // 363dp is the landscape window measured on fbcf9a00: `layout w=866 h=363 land=1 short=1`.
        assertEquals("a 363dp landscape window gets a 145dp band", 145, TermBand.height(363))
        assertEquals("which leaves the editor 218dp", 218, editor(363))
    }

    @Test fun theFloorProtectsTheEditorNotTheTerminal() {
        // 320dp still has room: the band shrinks to its own floor and the editor keeps exactly its floor.
        assertEquals(120, TermBand.height(320))
        assertEquals(200, editor(320))
        // 300dp cannot hold both floors, so there is no band at all and the terminal keeps the column - the pre-band
        // behaviour rather than a layout that squeezes the editor under its floor.
        assertEquals("no band when both floors cannot hold", 0, TermBand.height(300))
    }

    @Test fun theBandNeverTakesMoreThanFortyPercent() {
        for (h in 200..1400 step 1) {
            val band = TermBand.height(h)
            if (band == 0) continue
            assertTrue("band $band at h=$h is more than 40%", band <= (h * TermBand.FRACTION).toInt() + 1)
        }
    }

    @Test fun everyWindowEitherHasABandThatKeepsBothFloorsOrHasNone() {
        for (h in 1..1400 step 1) {
            val band = TermBand.height(h)
            if (band == 0) {
                assertTrue("h=$h has no band, so it must genuinely be too small: room ${h - TermBand.EDITOR_MIN_DP}",
                    h - TermBand.EDITOR_MIN_DP < TermBand.BAND_MIN_DP)
                continue
            }
            assertTrue("band $band at h=$h is under its own floor", band >= TermBand.BAND_MIN_DP)
            assertTrue("band $band at h=$h leaves the editor ${h - band}, under its floor",
                h - band >= TermBand.EDITOR_MIN_DP)
        }
    }

    @Test fun aStackedSplitGetsTheFloorPerPane() {
        // A stacked editor split (Ctrl+backslash in a window too narrow to put the panes side by side) halves whatever
        // the editor gets, so the same 363dp window must give the band less than it does for a single pane - otherwise
        // each of the two panes ends up with 109dp, which is the band eating the thing it exists to sit beside.
        assertEquals("one pane: 145dp", 145, TermBand.height(363))
        assertEquals("two stacked panes: the band shrinks to 123dp", 123, TermBand.height(363, 2))
        assertEquals("and each pane keeps its floor", 120, (363 - TermBand.height(363, 2)) / 2)
        // A 320dp window cannot hold a band and two panes at all.
        assertEquals(0, TermBand.height(320, 2))
    }

    @Test fun everyStackedWindowEitherHasABandThatKeepsThePerPaneFloorOrHasNone() {
        for (h in 1..1400 step 1) {
            val band = TermBand.height(h, 2)
            if (band == 0) {
                assertTrue("h=$h has no band for two panes, so it must genuinely be too small",
                    h - TermBand.PANE_MIN_DP * 2 < TermBand.BAND_MIN_DP)
                continue
            }
            assertTrue("band $band at h=$h leaves each of two panes ${(h - band) / 2}, under the per-pane floor",
                h - band >= TermBand.PANE_MIN_DP * 2)
            assertTrue("band $band at h=$h is more than 40%", band <= (h * TermBand.FRACTION).toInt() + 1)
        }
    }

    @Test fun aNonsenseWindowGetsNoBand() {
        assertEquals(0, TermBand.height(0))
        assertEquals(0, TermBand.height(-100))
    }
}

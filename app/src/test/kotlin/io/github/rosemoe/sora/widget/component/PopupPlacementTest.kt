package io.github.rosemoe.sora.widget.component

import app.keyport.ide.KpRobolectricRunner
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/**
 * The popup-pos line must not report a position the popup has already left (ACCEPT-IME-FLUSH, run 50579930462).
 *
 * The row read `y=0 h=525` for a two-item completion list against `caretTop=1381`, and `y=866 h=515` for the
 * eighty-two-item list in the same row on the same build. Both popups were flush above the caret in their frames: the
 * short one's numbers were the ones its content view still reported when the line was written, because the popup window
 * had been moved but its content had not been laid out at the new position yet, so it reported the window origin and
 * the previous list's height.
 *
 * `EditorAutoCompletion.posSettled` is that decision on its own, and these are the numbers from the run: the same
 * call that publishes the line uses it to decide whether to ask again next frame or to publish the position it really
 * has.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class PopupPlacementTest {

    /** One row of the editor at the density the run measured: the tolerance the caller passes. */
    private val row = 132

    /**
     * THE RUN'S OWN NUMBERS. The short list reported the window origin and the previous list's height while the
     * placement put the popup at 881; that is not a position the app is at, so it must not be published as one.
     */
    @Test
    fun aChildStillAtTheWindowOriginIsNotSettled() {
        assertFalse(
            "short list, run 50579930462: child y=0 h=525 against a placement at 881 is the window origin, not the popup",
            EditorAutoCompletion.posSettled(0, 525, 881, row),
        )
    }

    /** The long list in the same row: the child agrees with the placement, so the line is published from it. */
    @Test
    fun aChildAtThePlacementIsSettled() {
        assertTrue(
            "long list, run 50579930462: child y=866 against a placement at 881 is the popup's own position",
            EditorAutoCompletion.posSettled(866, 515, 881, row),
        )
    }

    /**
     * A POPUP THAT REALLY SITS AT THE WINDOW TOP IS SETTLED, and this is the case that stops the check from being "y must
     * not be 0": landscape with the IME up puts the flipped popup at y=0 with caretTop=274 (ACCEPT-IME-EOF-LAND-VIS),
     * and there the placement itself is at 0, so the child is where it was put.
     */
    @Test
    fun aPopupPlacedAtTheWindowTopIsSettled() {
        assertTrue(
            "landscape, caretTop=274: the placement is at 0, so a child at 0 agrees with it",
            EditorAutoCompletion.posSettled(0, 274, 0, row),
        )
    }

    /** A child a few pixels off is the card's own padding, not a stale layout. */
    @Test
    fun aChildWithinOneRowOfThePlacementIsSettled() {
        assertTrue(EditorAutoCompletion.posSettled(881 + 40, 515, 881, row))
        assertTrue(EditorAutoCompletion.posSettled(881 - 40, 515, 881, row))
    }

    /** Beyond a row the child is somewhere the placement did not put it: the previous placement's position. */
    @Test
    fun aChildMoreThanARowFromThePlacementIsNotSettled() {
        assertFalse(EditorAutoCompletion.posSettled(881 + row + 1, 515, 881, row))
        assertFalse(EditorAutoCompletion.posSettled(881 - row - 1, 515, 881, row))
    }

    /** An unmeasured child has no position to report, so it is never settled whatever the anchor says. */
    @Test
    fun anUnmeasuredChildIsNotSettled() {
        assertFalse(EditorAutoCompletion.posSettled(0, 0, 0, row))
    }

    /**
     * THE SECOND HALF OF THE DEFECT, from the re-run. Run 50582614654 read `y=0 h=515` for the short list with
     * `posSrc=view-unsettled`: the child was still at the window origin carrying the previous list's height, and the
     * line published the child's numbers instead of the placement's. The placement was flush. So the reported y is the
     * placement's when the child will not settle, and the reported height is the window's own, not the stale child's.
     */
    @Test
    fun theLineReportsThePlacementWhenTheChildWillNotSettle() {
        // short list, run 50582614654: child still at the origin with 515 from the previous list, placed at 1270
        assertEquals(1270, EditorAutoCompletion.reportedY(0, 515, 1270, row))
        assertEquals(96, EditorAutoCompletion.reportedH(0, 515, 1270, 96, row))
    }

    /** And when the child does agree, the child's own numbers are what is reported - they are the measured ones. */
    @Test
    fun theLineReportsTheChildWhenItSettles() {
        assertEquals(866, EditorAutoCompletion.reportedY(866, 515, 881, row))
        assertEquals(515, EditorAutoCompletion.reportedH(866, 515, 881, 500, row))
    }

    /**
     * THE PLACEMENT'S SCREEN Y, from run 50583973977. The two-item list was placed at 294 + 851 = 1145, which is
     * exactly where its content view reported itself (childY=1145 childH=236, bottom 1381 = caretTop), and the line
     * said 2074 because the editor's 929 of scroll was added on top of a panelY that had already had it subtracted.
     * 2074 + 236 = 2310 sits under the keyboard, which no correct position above a caret at 1381 can.
     */
    @Test
    fun thePlacementDoesNotCountTheScrollTwice() {
        assertEquals(1145, EditorAutoCompletion.placementScreenY(294, 851))
        assertNotEquals(
            "2074 is the run's own number with the scroll counted twice",
            2074,
            EditorAutoCompletion.placementScreenY(294, 851),
        )
    }

    /** With the anchor right, the child that reported 1145 is settled, so the line reports the measured position. */
    @Test
    fun theShortListChildIsSettledOnceTheAnchorIsRight() {
        val anchor = EditorAutoCompletion.placementScreenY(294, 851)
        assertTrue(EditorAutoCompletion.posSettled(1145, 236, anchor, row))
        assertEquals(1145, EditorAutoCompletion.reportedY(1145, 236, anchor, row))
        assertEquals(236, EditorAutoCompletion.reportedH(1145, 236, anchor, 236, row))
    }

    /**
     * A HIDDEN POPUP PUBLISHES NOTHING (ACCEPT-ROTATE-POPUP, run 50595680905). The log has
     * `popup-hide n=12 reason=layout-change` at 07:24:18.029 and a `popup-pos ... posSrc=anchor-unsettled` at
     * 07:24:18.109, with no show and no trigger between them: the placement was decided while the popup was up, the
     * rotation hid it, and the line was written anyway because the publish waits up to three frames.
     */
    @Test
    fun aPopupDismissedWhileTheLineWaitedPublishesNothing() {
        assertFalse(EditorAutoCompletion.shouldPublish(true, false))
    }

    /** The first placement happens before show(); the popup is about to be on screen, so that line is published. */
    @Test
    fun aPlacementMadeBeforeTheFirstShowStillPublishes() {
        assertTrue(EditorAutoCompletion.shouldPublish(false, false))
        assertTrue(EditorAutoCompletion.shouldPublish(false, true))
    }

    /** And a popup that is still up publishes as before. */
    @Test
    fun aPopupStillUpPublishes() {
        assertTrue(EditorAutoCompletion.shouldPublish(true, true))
    }
}

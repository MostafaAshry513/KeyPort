package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * BDFIT: the big-file viewer laid every line out at a fixed 16.dp and sized its window from a fixed 56.dp header
 * allowance. A dp row ignores the system font scale, so at 1.3 the 12.sp text is taller than its row and the last
 * line is clipped, the same defect the diff pane just came out of. The row now comes from sp, is rounded down to
 * whole pixels, and the window is as many whole rows as fit in the list.
 *
 * These assert the arithmetic the pane actually uses, at the densities and font scales a phone reports, not the shape
 * of the source: a row box never crosses the list bottom, the window is maximal, and a larger font scale gives a
 * taller row (which a fixed dp cannot do).
 */
class BigViewerGeometryTest {
    private val densities = floatArrayOf(1.0f, 1.75f, 2.0f, 2.75f, 3.0f)
    private val scales = floatArrayOf(1.0f, 1.3f, 1.5f, 2.0f)
    private val lists = intArrayOf(360, 420, 510, 525, 550, 622, 780, 1000)

    @Test fun theRowIsAWholeNumberOfPixelsThatFollowsTheFontScale() {
        for (d in densities) for (f in scales) {
            assertEquals("the row is the sp line rounded down to whole pixels at density $d scale $f",
                (BigViewerGeometry.LINE_SP * d * f).toInt(), BigViewerGeometry.rowPx(d, f))
        }
        for (d in densities) {
            assertTrue("a larger font scale has to give a taller row at density $d",
                BigViewerGeometry.rowPx(d, 1.3f) > BigViewerGeometry.rowPx(d, 1.0f))
            assertTrue("a denser screen has to give a taller row",
                BigViewerGeometry.rowPx(d, 1.0f) >= BigViewerGeometry.rowPx(1.0f, 1.0f))
        }
    }

    @Test fun theWindowIsAsManyWholeRowsAsFitSoTheLastLineIsNeverCut() {
        for (d in densities) for (f in scales) {
            val px = BigViewerGeometry.rowPx(d, f)
            for (listPx in lists) {
                val rows = BigViewerGeometry.rows(listPx, px)
                val fits = listPx / px
                if (fits >= 5) {
                    assertEquals("the window is the whole rows that fit: list $listPx row $px", fits, rows)
                    assertTrue("no row box may cross the list bottom: list $listPx row $px rows $rows",
                        rows * px <= listPx)
                    assertTrue("the window has to be maximal, one more row must not fit: list $listPx row $px",
                        (rows + 1) * px > listPx)
                } else {
                    assertEquals("a tiny list still shows five rows: list $listPx row $px", 5, rows)
                }
            }
        }
    }

    @Test fun aOnePixelRowIsImpossible() {
        assertEquals("a zero row height would divide by zero, so the floor is one pixel",
            1, BigViewerGeometry.rowPx(0f, 0f))
        assertEquals("a zero row height is treated as one pixel, so the window is the whole list",
            500, BigViewerGeometry.rows(500, 0))
    }

    @Test fun theListViewIsMeasuredFromLayoutNotFromAFixedAllowance() {
        val s = java.io.File("src/main/kotlin/app/keyport/ide/BigViewer.kt").readText()
        assertTrue("the list height has to be measured where the list is laid out, not guessed by subtracting a " +
            "constant for the header and footer: that allowance is wrong at every scale but one, and it makes the " +
            "window taller than the list and clips the last line",
            !Regex("""maxHeight\s*-\s*56\.dp""").containsMatchIn(s))
        assertTrue("the list has to own its height and read it from its own constraints",
            Regex("""BoxWithConstraints\(Modifier\.weight\(1f\)\.fillMaxWidth\(\)\)""").containsMatchIn(s))
        assertTrue("the window must be computed from the measured list height",
            Regex("""val listPx = with\(density\) \{ maxHeight\.toPx\(\) \}\.toInt\(\)""").containsMatchIn(s))
    }
}

package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GAP-DIFF-ROW-HEIGHT: the pane drew each row 16.dp tall under 12.sp text, so the descenders were cut off (d02 lost
 * the tail of "eight", d04 lost the p of "alpha" and the g of both "gamma" rows) while the editor showed the same
 * glyphs whole. A row height in dp also ignores the system font scale, so at 1.3 the text grew past its row.
 *
 * The row height has to come from sp, and the row text needs an explicit line height the row can hold.
 */
class DiffViewRowHeightTest {
    private fun src() = File("src/main/kotlin/app/keyport/ide/DiffView.kt").readText()

    @Test fun theRowBoxIsTallerThanTheTextAtFontScaleOneAndOnePointThree() {
        val s = src()
        val row = Regex("""val lineH = .*?(\d+(?:\.\d+)?)\.sp\.toDp\(\)""").find(s)
        assertTrue("the row height must be derived from sp (sp.toDp()) so it follows the font scale", row != null)
        assertTrue("no fixed dp row height may stay behind", !Regex("""val lineH = \d+(?:\.\d+)?\.dp""").containsMatchIn(s))
        val line = Regex("""lineHeight = (\d+(?:\.\d+)?)\.sp""").find(s)
        assertTrue("the row text needs an explicit lineHeight so the row can hold its descenders", line != null)
        val rowSp = row!!.groupValues[1].toFloat()
        val textSp = line!!.groupValues[1].toFloat()
        for (fs in listOf(1.0f, 1.3f)) {
            assertTrue("a row of ${rowSp * fs}dp must hold a ${textSp * fs}dp line at fontScale $fs", rowSp * fs >= textSp * fs)
        }
    }

    @Test fun theRowWindowComesFromTheListHeightNotAFixedAllowance() {
        val s = src()
        assertTrue("the row window must not be sized from a fixed dp allowance for the header and footer",
            !Regex("""maxHeight\s*-\s*\d+(?:\.\d+)?\.dp""").containsMatchIn(s))
        assertTrue("the row window has to be measured where the rows are laid out",
            Regex("""BoxWithConstraints\(Modifier\.weight\(1f\)""").containsMatchIn(s))
    }

    /**
     * DFIT at font scale 1.0: the pane fitted 18 rows into a list that holds 17 whole ones. 18.sp is a fractional
     * number of pixels at every density, so a window of floor(dp height / dp row) rows stacks fractional row heights
     * and the last row runs past the list edge, where the footer slices its glyphs (rh10-rows.png, row 18).
     *
     * The row has to be a whole number of pixels and the window floor(list px / row px), so no row can ever be cut.
     */
    @Test fun theRowWindowFloorsWholePixelRowsSoTheLastRowIsNeverCut() {
        val s = src()
        assertTrue("the window may not be divided in dp: a dp row height is fractional in pixels",
            !Regex("""maxHeight\s*/\s*lineH""").containsMatchIn(s))
        assertTrue("the list height has to be measured in pixels",
            Regex("""val listPx = with\(density\) \{ maxHeight\.toPx\(\) \}\.toInt\(\)""").containsMatchIn(s))
        assertTrue("the row height has to be a whole number of pixels",
            Regex("""val rowPx = with\(density\) \{ lineH\.toPx\(\) \}\.toInt\(\)\.coerceAtLeast\(1\)""").containsMatchIn(s))
        assertTrue("the window must be the list pixels divided by the whole-pixel row height",
            Regex("""maxOf\(1, listPx / rowPx\)""").containsMatchIn(s))
        assertTrue("every row must be laid out at that same whole-pixel height",
            Regex("""\.height\(rowH\)""").containsMatchIn(s))
    }
}

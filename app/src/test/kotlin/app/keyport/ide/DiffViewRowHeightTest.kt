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
}

package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PICKING A PROBLEMS ROW LANDS ON ITS LINE **AND** ITS COLUMN.
 *
 * The row says `E 12:5`, so the caret has to end up at line 12 column 5; jumping to the line alone dropped the reader at column 0 of a
 * diagnostic that named a column, which on a long line is a hunt. The editor state is not reachable from a plain JVM test, so this pins
 * the wiring: the row's action must clamp both numbers against the line the tab holds and place the caret with both.
 */
class ProblemsJumpTest {
    @Test fun theRowActionUsesTheColumnToo() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        // The three claims, each a fragment of the row's action; a regex window is not used because the action spans a brace and the
        // first '}' belongs to the inner call, which is exactly the trap that made the first cut of this test assert nothing.
        assertTrue("it jumps to the line", act.contains("ed.jumpToLine(l)"))
        assertTrue("it clamps the column against that line", act.contains("d.col.coerceIn(0, ed.text.getColumnCount(l))"))
        assertTrue("and it puts the caret there", act.contains("ed.setSelectionRegion(l, c, l, c)"))
        assertTrue("the row is still built from ProblemsList.row", act.contains("PRow(ProblemsList.row(d)) {"))
    }
}

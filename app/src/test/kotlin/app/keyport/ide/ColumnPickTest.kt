package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COPY THE COLUMN - one-based columns, a short row contributing an empty line rather than being skipped, the
 * delimiter decided once, a quoted cell keeping its delimiter, and a bad column refused.
 */
class ColumnPickTest {
    @Test fun theColumnComesOutOneValuePerLine() {
        assertEquals("1\n2\n3", ColumnPick.of("a, 1\nb, 2\nc, 3", 2, ','))
        assertEquals("a\nb", ColumnPick.of("a\t1\nb\t2", 1, '\t'))
    }

    @Test fun aShortRowContributesAnEmptyLine() {
        assertEquals("1\n\n3", ColumnPick.of("a, 1\nb\nc, 3", 2, ','))
    }

    @Test fun aQuotedCellKeepsItsDelimiter() {
        assertEquals("b,c", ColumnPick.of("a,\"b,c\"", 2, ','))
    }

    @Test fun blankLinesAreNotValues() {
        assertEquals("1\n2", ColumnPick.of("a, 1\n\nb, 2\n", 2, ','))
    }

    @Test fun aBadColumnIsRefused() {
        assertNull(ColumnPick.of("a, 1", 0, ','))
        assertNull(ColumnPick.of("", 1, ','))
        assertNull(ColumnPick.of("   \n\n", 1, ','))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Copy the Column...\", id = \"edit.copyColumn\", \"\") { copyColumn() }"))
        assertTrue(act.contains("\"edit.copyColumn\" to { copyColumn() }"))
        val helper = Regex("private fun copyColumn\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ColumnPick.of("))
        assertTrue("the column is asked for", helper.contains("promptInput("))
        assertTrue("the delimiter is the block's", helper.contains("ColumnSort.delimiterOf("))
        assertTrue("the clipboard is written", helper.contains("setClipboard("))
        assertTrue("a bad column is refused", helper.contains("whole number"))
    }
}

package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: INSERT TABLE - the skeleton a phone cannot type comfortably, shaped by a pure builder.
 *
 * The size grammar is strict enough that a typo is refused rather than producing a wrong table, rows count the header
 * (1xN is a header and separator, the smallest valid table), and every line of the output has the same number of
 * cells. The command's wiring is read from the source, the way the other palette features are pinned.
 */
class MdTableTest {
    @Test fun sizesAcceptXTimesAndSpacesWithinTheLimits() {
        assertEquals(3 to 4, MdTable.parse("3x4"))
        assertEquals(3 to 4, MdTable.parse(" 3 X 4 "))
        assertEquals(3 to 4, MdTable.parse("3×4"))
        assertEquals(1 to 1, MdTable.parse("1x1"))
        assertEquals(MdTable.MAX_ROWS to MdTable.MAX_COLS, MdTable.parse("${MdTable.MAX_ROWS}x${MdTable.MAX_COLS}"))
    }

    @Test fun sizesOutsideTheGrammarOrLimitsAreRefused() {
        assertNull(MdTable.parse(""))
        assertNull(MdTable.parse("3"))
        assertNull(MdTable.parse("3 by 4"))
        assertNull(MdTable.parse("0x3"))
        assertNull(MdTable.parse("3x0"))
        assertNull(MdTable.parse("3x4x5"))
        assertNull(MdTable.parse("${MdTable.MAX_ROWS + 1}x2"))
        assertNull(MdTable.parse("2x${MdTable.MAX_COLS + 1}"))
        assertNull(MdTable.parse("-2x3"))
        assertNull(MdTable.parse("abcx3"))
    }

    @Test fun aTwoRowThreeColumnTableIsHeaderSeparatorAndOneBodyRow() {
        assertEquals(
            "|  |  |  |\n| --- | --- | --- |\n|  |  |  |",
            MdTable.build(2, 3),
        )
    }

    @Test fun theSmallestTableIsAHeaderAndItsSeparator() {
        assertEquals("|  |\n| --- |", MdTable.build(1, 1))
    }

    @Test fun everyLineHasTheSameNumberOfCellsAndTheTotalIsRowsPlusTheSeparator() {
        val table = MdTable.build(4, 5)
        val lines = table.lines()
        assertEquals(5, lines.size) // 4 counted rows (header + 3 body) + the separator
        for (line in lines) {
            assertTrue(line.startsWith("|") && line.endsWith("|"))
            assertEquals(6, line.count { it == '|' }) // 5 cells have 6 pipe boundaries
        }
        assertTrue(lines[1].contains("---"))
    }

    @Test fun outOfRangeSizesAreClampedToTheSupportedShape() {
        assertEquals(MdTable.build(1, 1), MdTable.build(0, 0))
        assertEquals(MdTable.build(MdTable.MAX_ROWS, MdTable.MAX_COLS), MdTable.build(999, 999))
    }

    @Test fun thePaletteRowAndBindableIdReachTheCommand() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(src.contains("Cmd(\"Markdown: Insert Table...\", \"\") { insertMarkdownTable() }"))
        assertTrue(src.contains("\"markdown.insertTable\" to { insertMarkdownTable() }"))
        val handler = Regex("private fun insertMarkdownTable\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("asks for a size", handler.contains("promptInput("))
        assertTrue("reads the size through the pure parser", handler.contains("MdTable.parse(spec)"))
        assertTrue("builds through the pure builder", handler.contains("MdTable.build(size.first, size.second)"))
        assertTrue("inserts at the captured caret", handler.contains("ed.text.insert(atLine, atCol, table + \"\\n\")"))
        assertTrue("puts the caret after the table", handler.contains("ed.setSelection(atLine + table.count { it == '\\n' } + 1, 0)"))
        assertTrue("marks the document dirty", handler.contains("dirty = true"))
        assertTrue("refuses an unreadable size with a message", handler.contains("say(\"markdown.insertTable\""))
    }
}

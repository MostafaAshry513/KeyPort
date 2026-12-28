package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: COPY THE TABLE AS CSV - the separator row is syntax and does not become a row, the padding is not data, an
 * escaped pipe is a pipe again, and a cell that carries a comma or a quote is quoted the way a spreadsheet reads it.
 */
class MdTableCsvTest {
    @Test fun theSeparatorRowIsNotARow() {
        val table = "| name | size |\n| --- | ---: |\n| a.txt | 12 |\n| b.txt | 3 |"
        assertEquals("name,size\na.txt,12\nb.txt,3", MdTableCsv.of(table))
    }

    @Test fun thePaddingIsNotData() {
        assertEquals("a,b", MdTableCsv.of("|   a   |   b   |"))
        assertEquals("a,b\nc,d", MdTableCsv.of("|a|b|\n|-|-|\n|  c  |  d  |"))
    }

    @Test fun aTableWithoutOuterPipesStillParses() {
        assertEquals("a,b\n1,2", MdTableCsv.of("a | b\n--|--\n1 | 2"))
    }

    @Test fun anEscapedPipeIsAPipeAgain() {
        assertEquals("a|b,c", MdTableCsv.of("| a\\|b | c |"))
        assertEquals("a\\b,c", MdTableCsv.of("| a\\\\b | c |"))
    }

    @Test fun aCellWithACommaOrAQuoteIsQuoted() {
        assertEquals("\"a,b\",c", MdTableCsv.of("| a,b | c |"))
        assertEquals("\"say \"\"hi\"\"\",c", MdTableCsv.of("| say \"hi\" | c |"))
    }

    @Test fun theAlignmentColonsDoNotSurvive() {
        assertEquals("h1,h2", MdTableCsv.of("|:--|--:|\n| h1 | h2 |"))
        assertEquals("h1,h2", MdTableCsv.of("| :-: | --- |\n| h1 | h2 |"))
    }

    @Test fun noTableIsRefused() {
        assertNull(MdTableCsv.of(""))
        assertNull(MdTableCsv.of("just a paragraph\nwith no pipes"))
        assertNull("a separator row alone is not a table", MdTableCsv.of("| --- | --- |"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Copy the Table as CSV\", \"\") { copyMarkdownTableAsCsv() }"))
        assertTrue(act.contains("\"markdown.tableToCsv\" to { copyMarkdownTableAsCsv() }"))
        val helper = Regex("private fun copyMarkdownTableAsCsv\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableCsv.of("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("the clipboard is written once, with the result", helper.contains("setClipboard("))
        assertTrue("no table is said out loud", helper.contains("No table"))
    }
}

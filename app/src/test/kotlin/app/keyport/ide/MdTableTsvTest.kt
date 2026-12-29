package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: COPY THE TABLE AS TSV - the same table as tabs, with a tab or a line break inside a cell folded to a space
 * because TSV has no quoting standard, and a comma left alone because a tab-separated reader does not care about commas.
 */
class MdTableTsvTest {
    @Test fun theTableComesOutTabSeparated() {
        val table = "| name | size |\n| --- | --- |\n| a.txt | 12 |"
        assertEquals("name\tsize\na.txt\t12", MdTableCsv.tsv(table))
    }

    @Test fun aCommaIsLeftAlone() {
        assertEquals("a,b\tc", MdTableCsv.tsv("| a,b | c |"))
    }

    @Test fun aTabOrALineBreakInsideACellBecomesASpace() {
        assertEquals("a b\tc", MdTableCsv.tsv("| a\tb | c |"))
    }

    @Test fun theCsvFormIsUnchanged() {
        assertEquals("a,b\nc,d", MdTableCsv.of("| a | b |\n| - | - |\n| c | d |"))
        assertEquals("\"a,b\",c", MdTableCsv.of("| a,b | c |"))
    }

    @Test fun noTableIsRefused() {
        assertNull(MdTableCsv.tsv("no table here"))
        assertNull(MdTableCsv.tsv(""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Copy the Table as TSV\", id = \"markdown.tableToTsv\", \"\") { copyMarkdownTableAsTsv() }"))
        assertTrue(act.contains("\"markdown.tableToTsv\" to { copyMarkdownTableAsTsv() }"))
        val helper = Regex("private fun copyMarkdownTableAsTsv\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableCsv.tsv("))
        assertTrue("the clipboard is written", helper.contains("setClipboard("))
        assertTrue("no table is said out loud", helper.contains("No table"))
    }
}

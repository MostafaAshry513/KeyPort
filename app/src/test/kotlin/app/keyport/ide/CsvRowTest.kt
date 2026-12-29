package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * CSV ROW SPLITTING - a quoted field keeps its delimiter, `""` is one quote inside a quoted field, an unquoted field is
 * taken as it is, an unbalanced quote takes the rest of the line, and the delimiter search ignores the quoted spans.
 */
class CsvRowTest {
    @Test fun aPlainLineSplitsOnTheDelimiter() {
        assertEquals(listOf("a", "b", "c"), CsvRow.split("a,b,c", ','))
        assertEquals(listOf("a", "b"), CsvRow.split("a\tb", '\t'))
    }

    @Test fun aQuotedFieldKeepsItsDelimiter() {
        assertEquals(listOf("a", "b,c", "d"), CsvRow.split("a,\"b,c\",d", ','))
        assertEquals("the quotes come off", listOf("a", "b c"), CsvRow.split("a,\"b c\"", ','))
    }

    @Test fun aDoubledQuoteIsOneQuote() {
        assertEquals(listOf("say \"hi\""), CsvRow.split("\"say \"\"hi\"\"\"", ','))
    }

    @Test fun anUnbalancedQuoteTakesTheRestOfTheLine() {
        assertEquals(listOf("a", "b,c"), CsvRow.split("a,\"b,c", ','))
    }

    @Test fun theDelimiterSearchIgnoresQuotedSpans() {
        assertFalse("the comma is inside the quotes", CsvRow.hasDelimiterOutsideQuotes("a\t\"b,c\"", ','))
        assertTrue(CsvRow.hasDelimiterOutsideQuotes("a,b", ','))
        assertTrue(CsvRow.hasDelimiterOutsideQuotes("a\tb", '\t'))
    }

    @Test fun aQuotedFieldMaySpanLines() {
        val rows = CsvRow.splitBlock("a,\"b\nc\",d\ne,f,g", ',')
        assertEquals(2, rows.size)
        assertEquals(listOf("a", "b\nc", "d"), rows[0])
        assertEquals(listOf("e", "f", "g"), rows[1])
    }

    @Test fun aTrailingNewlineDoesNotMakeAnEmptyRow() {
        assertEquals(1, CsvRow.splitBlock("a,b\n", ',').size)
        assertEquals(1, CsvRow.splitBlock("a,b\n\n", ',').size)
    }

    @Test fun theTableBuilderReadsACellWithANewlineInIt() {
        val table = MdTable.fromDelimited("a,\"b\nc\"\nd,e")!!
        assertTrue("the cell keeps its newline: $table", table.startsWith("| a | b\nc |"))
        assertTrue("and the second row is still a row: $table", table.contains("| d | e |"))
    }

    @Test fun theRowCommandReadsAQuotedCellBack() {
        // The round trip the last report said was asymmetric: the CSV export quotes a cell with a comma in it, and this is
        // the reading half of that pair.
        assertEquals("| a | b,c | d |", MdTableRowFrom.of("a,\"b,c\",d"))
    }
}

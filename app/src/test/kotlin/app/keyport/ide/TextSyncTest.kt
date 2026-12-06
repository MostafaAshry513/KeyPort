package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The sync path is handed the whole text after every change. What it must never do is send a change the server
 * cannot apply to what it already holds: every case here is checked by applying the change back to the old text.
 */
class TextSyncTest {
    private val doc = buildString {
        for (i in 1..40) append("val line$i = compute($i, \"text\")\n")
    }

    @Test
    fun oneTypedCharacterIsAZeroWidthInsert() {
        val new = doc.replace("val line20 = ", "val line20 = x")
        val c = TextSync.singleChange(doc, new)!!

        assertEquals("x", c.text)
        assertEquals("an insert replaces nothing", c.startLine to c.startCol, c.endLine to c.endCol)
        assertEquals(new, LspClient.applyChange(doc, c))
    }

    @Test
    fun aDeletedCharacterIsARangeWithEmptyText() {
        val new = doc.replace("compute(20", "compte(20")
        val c = TextSync.singleChange(doc, new)!!

        assertEquals("", c.text)
        assertEquals(new, LspClient.applyChange(doc, c))
    }

    @Test
    fun theRangeCarriesTheRealLineAndColumn() {
        val new = doc.replace("val line3 = ", "val line3X = ")
        val c = TextSync.singleChange(doc, new)!!

        assertEquals("line index is zero based", 2, c.startLine)
        assertEquals("column is where the two texts part", 9, c.startCol)
        assertEquals("X", c.text)
        assertEquals(new, LspClient.applyChange(doc, c))
    }

    @Test
    fun aMultiLineChangeCarriesItsNewlines() {
        val new = doc.replace("val line7 = ", "val inserted = 1\nval line7 = ")
        val c = TextSync.singleChange(doc, new)!!

        assertTrue("the payload spans a line break: " + c.text, c.text.contains("\n"))
        assertEquals(new, LspClient.applyChange(doc, c))
    }

    @Test
    fun everyEditRoundTrips() {
        val edits = listOf(
            doc.replace("val line5 = compute(5", "val line5 = calculate(5"),
            doc.replace("compute(9, \"text\")", "compute(9, \"other\")"),
            doc + "val tail = 0\n",
            "\n" + doc,
            doc.replace("val line40 = compute(40, \"text\")\n", ""),
        )
        for (new in edits) {
            val c = TextSync.singleChange(doc, new)
            assertTrue("a one-region edit must be describable: ${new.take(30)}", c != null)
            assertEquals(new, LspClient.applyChange(doc, c!!))
        }
    }

    @Test
    fun identicalTextIsNotAnEdit() {
        assertNull(TextSync.singleChange(doc, doc))
    }

    @Test
    fun aChangeCoveringTheWholeDocumentFallsBackToFullText() {
        assertNull(TextSync.singleChange(doc, "completely different\ncontent\nhere\n"))
    }

    @Test
    fun anEmptyDocumentBecomingSomethingFallsBackToFullText() {
        assertNull(TextSync.singleChange("", "val a = 1\n"))
    }

    @Test
    fun aSurrogatePairIsNeverCutInHalf() {
        val old = "val a = \"\uD83D\uDE00\"\nval b = 2\n"
        val new = "val a = \"\uD83D\uDE01\"\nval b = 2\n"
        val c = TextSync.singleChange(old, new)!!

        assertTrue("the replaced text holds both halves: " + c.text, c.text.contains("\uD83D\uDE01"))
        assertEquals(new, LspClient.applyChange(old, c))
    }

    @Test
    fun columnsAreUtf16CodeUnits() {
        // The emoji is two UTF-16 units, so the column after it counts two, not one.
        assertEquals(0 to 3, TextSync.lineCol("a\uD83D\uDE00b\nc", 3))
        assertEquals(0 to 4, TextSync.lineCol("a\uD83D\uDE00b\nc", 4))
        assertEquals(1 to 0, TextSync.lineCol("a\uD83D\uDE00b\nc", 5))
    }
}

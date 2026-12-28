package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A picture inside a table cell is drawn, in its own cell, on the line of the row it sits in.
 *
 * IT USED TO VANISH. A cell is built from [MdFlatten.pieces], and a piece is text with style flags, so `![alt](p.png)`
 * in a cell had nowhere to go: the cell arrived with an empty piece list and the pane drew a blank column. A picture
 * that does not appear is worse than one that cannot be scrolled to, so each cell's pictures travel with the row and
 * the pane draws them under the cell's text.
 */
class MdTableCellImageTest {

    private val doc = "/docs/README.md"

    @Test fun aPictureInABodyCellIsInThatCellOnTheRowsLine() {
        val rows = MdFlatten.display(Markdown.parse("| a | b |\n|---|---|\n| ![pic](p.png) | text |\n"), doc)
            .filterIsInstance<MdItem.TableRow>()
        assertEquals(2, rows.size)
        assertTrue("the header holds no pictures", rows[0].cellImages.isEmpty())
        assertEquals("the picture is in cell 0, and only there", listOf(0), rows[1].cellImages.keys.toList())
        val pic = rows[1].cellImages.getValue(0).single()
        assertEquals("it names the line of the row it is in", 2, pic.line)
        assertEquals("and it was resolved against the document, not left as a target", MdImageTarget.Local("/docs/p.png"), pic.target)
        assertEquals("the alt text is kept for a picture that will not decode", "pic", pic.alt)
        assertEquals("and the cell's own text is still the cell's", listOf("text"), rows[1].cells[1].map { it.text })
    }

    @Test fun aPictureInAHeaderCellNamesTheTablesLine() {
        val rows = MdFlatten.display(Markdown.parse("| ![h](h.png) | b |\n|---|---|\n| 1 | 2 |\n"), doc)
            .filterIsInstance<MdItem.TableRow>()
        assertEquals(listOf(0), rows[0].cellImages.keys.toList())
        assertEquals("the header row's line is the table's", 0, rows[0].cellImages.getValue(0).single().line)
        assertTrue("the body row holds none", rows[1].cellImages.isEmpty())
    }

    @Test fun aCellKeepsItsTextBesideItsPicture() {
        // the second cell holds a picture AND words: both are in that cell, and the first cell is untouched
        val row = MdFlatten.display(Markdown.parse("| a | b |\n|---|---|\n| 1 | ![q](q.png) text |\n"), doc)
            .filterIsInstance<MdItem.TableRow>()[1]
        assertEquals(listOf("1"), row.cells[0].map { it.text })
        assertEquals("the picture is in cell 1", listOf(1), row.cellImages.keys.toList())
        assertEquals("the words beside it are still the cell's text, with the space the picture left", listOf(" text"), row.cells[1].map { it.text })
    }
}

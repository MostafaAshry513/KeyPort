package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The column alignment the author wrote, carried from the parser to the drawn row.
 *
 * A table whose numeric column is right-aligned in the source and left-aligned on screen is the preview lying about the
 * document, so the model has to carry it: the pane cannot invent it later from the text.
 */
class TableAlignTest {

    private val doc = listOf(
        "| name | count |",
        "| :--- | ---: |",
        "| a | 1 |",
        "",
        "| plain | plain2 |",
        "| --- | --- |",
        "| x | 2 |",
    ).joinToString("\n")

    @Test fun eachRowCarriesTheColumnsAlignment() {
        val rows = MdFlatten.display(Markdown.parse(doc)).filterIsInstance<MdItem.TableRow>()
        assertEquals(4, rows.size)   // header + body, twice
        assertEquals(listOf(MdAlign.LEFT, MdAlign.RIGHT), rows[0].align)
        assertEquals(listOf(MdAlign.NONE, MdAlign.NONE), rows[2].align)
    }

    @Test fun aCentreColumnIsCarriedToo() {
        val d = "| a | b | c |\n| :-: | :-- | --: |\n| 1 | 2 | 3 |"
        val rows = MdFlatten.display(Markdown.parse(d)).filterIsInstance<MdItem.TableRow>()
        assertEquals(listOf(MdAlign.CENTER, MdAlign.LEFT, MdAlign.RIGHT), rows[0].align)
    }
}

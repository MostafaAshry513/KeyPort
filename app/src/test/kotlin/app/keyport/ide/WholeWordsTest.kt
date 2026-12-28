package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SELECT WHOLE WORDS - the selection grows outward to word boundaries, a selection already on them is unchanged, and
 * a word is letters/digits/marks/underscore, the same rule `MultiOps.wordAt` uses.
 */
class WholeWordsTest {
    private val doc = "alpha beta_gamma delta"

    @Test fun aSelectionInsideOneWordGrowsToThatWord() {
        assertEquals(0 to 5, WholeWords.range(doc, 2, 3))
        assertEquals("an underscore is part of the word", 6 to 16, WholeWords.range(doc, 10, 12))
    }

    @Test fun aSelectionAcrossTwoWordsGrowsBothEnds() {
        assertEquals(0 to 16, WholeWords.range(doc, 2, 12))
        assertEquals(6 to 22, WholeWords.range(doc, 10, 20))
    }

    @Test fun aSelectionAlreadyOnWordBoundariesIsUnchanged() {
        assertEquals(0 to 5, WholeWords.range(doc, 0, 5))
        assertEquals(17 to 22, WholeWords.range(doc, 17, 22))
    }

    @Test fun punctuationAndSpacesAreNotWords() {
        assertEquals("a selection in the space between words does not move", 5 to 6, WholeWords.range(doc, 5, 6))
        assertTrue(WholeWords.isWord('_'))
        assertTrue(!WholeWords.isWord(' '))
        assertTrue(!WholeWords.isWord('-'))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select Whole Words\", \"\") { selectWholeWords() }"))
        assertTrue(act.contains("\"edit.selectWords\" to { selectWholeWords() }"))
        val helper = Regex("private fun selectWholeWords\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"edit.selectWords\", \"Select part of a word first\"); return }"))
        assertTrue(helper.contains("WholeWords.range(ed.text.toString(), c.left, c.right)"))
        assertTrue(helper.contains("\"Already whole words\""))
    }
}

package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: REVERSE THE ORDER OF THE SELECTED WORDS - the words turn around, the separators stay in their slots, a word keeps
 * its own punctuation, and nothing to reverse (fewer than two words, or a list that reads the same backwards) is refused.
 */
class ReverseWordsTest {
    @Test fun theWordsTurnAround() {
        assertEquals("c b a", ReverseWords.reverse("a b c"))
        assertEquals("d c b a", ReverseWords.reverse("a b c d"))
    }

    @Test fun theCommasStayInTheirSlots() {
        assertEquals("c, b, a", ReverseWords.reverse("a, b, c"))
        assertEquals("c; b; a", ReverseWords.reverse("a; b; c"))
        assertEquals("c | b | a", ReverseWords.reverse("a | b | a".replace("a | b | a", "a | b | c")))
    }

    @Test fun thePrefixAndSuffixStayAtTheEnds() {
        assertEquals("  c b a  ", ReverseWords.reverse("  a b c  "))
        assertEquals("\tc b a", ReverseWords.reverse("\ta b c"))
    }

    @Test fun aWordKeepsItsOwnPunctuation() {
        assertEquals("\"c\" \"b\" \"a\"", ReverseWords.reverse("\"a\" \"b\" \"c\""))
        assertEquals("[c] [b] [a]", ReverseWords.reverse("[a] [b] [c]"))
    }

    @Test fun aMultiLineSelectionReversesAcrossItsLines() {
        assertEquals("c\nb\na", ReverseWords.reverse("a\nb\nc"))
    }

    @Test fun nothingToReverseIsRefused() {
        assertNull("one word has no order to reverse", ReverseWords.reverse("word"))
        assertNull(ReverseWords.reverse(""))
        assertNull(ReverseWords.reverse("   "))
        assertNull("a palindrome reads the same backwards", ReverseWords.reverse("a b a"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Reverse the Order of the Selected Words\", \"\") { reverseSelectedWords() }"))
        assertTrue(act.contains("\"edit.reverseWords\" to { reverseSelectedWords() }"))
        val helper = Regex("private fun reverseSelectedWords\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ReverseWords.reverse("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to reverse is said out loud", helper.contains("Nothing to reverse"))
    }
}

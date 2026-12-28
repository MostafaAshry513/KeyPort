package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN FILES FOR THE WORD AT THE CARET - the selection route without the selection: the word the caret is in
 * or touches becomes the project query, the scope and name filter are cleared, and a caret over whitespace is refused.
 */
class SearchForWordTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Files for the Word at the Caret\", \"\") { searchInFilesForWord() }"))
        assertTrue(act.contains("\"search.forWord\" to { searchInFilesForWord() }"))
    }

    @Test fun theHandlerUsesTheWordUnderTheCaretAndClearsBothFilters() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun searchInFilesForWord\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the word comes from MultiOps.wordAt, the rule Copy Word uses", helper.contains("MultiOps.wordAt(text, ed.cursor.left)"))
        assertTrue(helper.contains("val q = text.substring(at.first, at.second).trim()"))
        assertTrue("a caret over whitespace is refused", helper.contains("if (at == null) { say(\"search.forWord\", \"No word at the caret\"); return }"))
        assertTrue("the folder scope is cleared", helper.contains("searchScope = null"))
        assertTrue("and so is the name filter", helper.contains("searchNameFilter = null"))
        assertTrue(helper.contains("openPalette(PalMode.SEARCH)"))
        assertTrue(helper.contains("runSearch()"))
    }

    @Test fun theWordRuleIsTheSharedOne() {
        // the boundary rule this command inherits: a caret at a word start answers that word, not the one before it
        val text = "alpha beta"
        val at = MultiOps.wordAt(text, 6)!!
        assertTrue("the word to the right at a word start", text.substring(at.first, at.second) == "beta")
        assertTrue("a caret on the space right after a word answers that word (the rule Copy Word uses)",
            text.substring(MultiOps.wordAt(text, 5)!!.first, MultiOps.wordAt(text, 5)!!.second) == "alpha")
        assertTrue("a run of spaces has no word", MultiOps.wordAt("a  b", 2) == null)
    }
}

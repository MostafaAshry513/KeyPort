package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: REPLACE ALL IN SELECTION - the find bar's query and replacement applied only inside the selected text, with
 * the same flags and `$1` expansion the project replace uses, in one undo. The pure half is `ProjectReplace`; this
 * pins the scope rule and the wiring.
 */
class ReplaceInSelectionTest {
    private val opts = SearchOpts()

    @Test fun onlyTheTextHandedInIsReplaced() {
        val r = ProjectReplace.replaceAll("foo bar foo", ProjectReplace.compile("foo", opts), "X", opts)!!
        assertEquals("X bar X", r.first)
        assertEquals(2, r.second)
    }

    @Test fun theFlagsAreTheFindBars() {
        val case = ProjectReplace.compile("Foo", SearchOpts(caseSensitive = true))
        val hit = ProjectReplace.replaceAll("foo Foo", case, "X", SearchOpts(caseSensitive = true))!!
        assertEquals("case-sensitive leaves the lower-case word alone", "foo X", hit.first)
        assertEquals(1, hit.second)
        val word = ProjectReplace.compile("foo", SearchOpts(wholeWord = true))
        assertNull("whole word does not match inside foobar", ProjectReplace.replaceAll("foobar", word, "X", SearchOpts(wholeWord = true)))
        val re = ProjectReplace.compile("f(o+)", SearchOpts(regex = true))
        assertEquals("the whole match is replaced and $1 expands", "[oo]", ProjectReplace.replaceAll("foo", re, "[$1]", SearchOpts(regex = true))!!.first)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Replace All in Selection\", \"\") { replaceAllInSelection() }"))
        assertTrue(act.contains("\"find.replaceInSelection\" to { replaceAllInSelection() }"))
    }

    @Test fun theHandlerScopesToTheSelectionAndRefusesWhatItCannotDo() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun replaceAllInSelection\\(\\) \\{([\\s\\S]{0,2200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"find.replaceInSelection\", \"Select the text to replace in first\"); return }"))
        assertTrue(helper.contains("val scope = ed.text.substring(c.left, c.right)"))
        assertTrue(helper.contains("ProjectReplace.compile(findText, o)"))
        assertTrue(helper.contains("ProjectReplace.replaceAll(scope, re, replText, o)"))
        assertTrue(helper.contains("t.replace(c.left, c.right, r.first)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No match in the selection\""))
        assertTrue(helper.contains("\"Nothing to replace with: set the replacement first\""))
    }
}

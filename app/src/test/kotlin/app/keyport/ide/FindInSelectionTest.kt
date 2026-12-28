package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND IN SELECTION - one find inside a selected range, with Enter alone walking to the next match and wrapping.
 *
 * The pure helper scans only [start,end), starts at [from] and wraps to the start of that range, returning absolute
 * offsets plus FindIndex's index/count/truncation. The command captures the selection as scope on a new query, applies
 * the shared FindPattern flags, selects each hit and reports "n/N in selection"; the wiring is read from the source.
 */
class FindInSelectionTest {
    @Test fun findsInsideTheRangeAndWrapsAtItsEnd() {
        val text = "xx foo yy foo zz"
        val first = FindInSelection.next(text, 3, 13, "foo", false, false, 3)!!
        assertEquals(3, first.start)
        assertEquals(6, first.end)
        assertEquals(0, first.index)
        assertEquals(2, first.count)
        val second = FindInSelection.next(text, 3, 13, "foo", false, false, 6)!!
        assertEquals(10, second.start)
        assertEquals(13, second.end)
        assertEquals(1, second.index)
        val wrapped = FindInSelection.next(text, 3, 13, "foo", false, false, 13)!!
        assertEquals(3, wrapped.start)
        assertEquals(0, wrapped.index)
    }

    @Test fun caseRegexAndOutsideRangeMatchesFollowTheFlags() {
        assertEquals(10, FindInSelection.next("xx FOO yy foo zz", 3, 13, "foo", false, true, 6)!!.start)
        assertNull(FindInSelection.next("xx foo yy foo zz", 0, 2, "foo", false, false, 0))
        assertEquals(3, FindInSelection.next("xx foo yy foo zz", 3, 13, "foo", false, false, 3)!!.start)
        // A match outside the range (the zz at 14) is never returned.
        assertNull(FindInSelection.next("xx foo yy foo zz", 14, 16, "foo", false, false, 14))
    }

    @Test fun invalidRangeOrEmptyQueryIsRefused() {
        assertNull(FindInSelection.next("abc", 2, 2, "a", false, false, 2))
        assertNull(FindInSelection.next("abc", -1, 2, "a", false, false, 0))
        assertNull(FindInSelection.next("abc", 0, 9, "a", false, false, 0))
        assertNull(FindInSelection.next("abc", 0, 3, "", false, false, 0))
    }

    @Test fun thePaletteRowAndHandlerWiringExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find in Selection...\", \"\") { findInSelection() }"))
        assertTrue(act.contains("\"find.inSelection\" to { findInSelection() }"))
        val helper = Regex("private fun findInSelection\\(\\) \\{([\\s\\S]{0,2200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("needs a selection for a new query", helper.contains("if (!hadSelection) { say(\"find.inSelection\", \"Select the text to search inside first\"); return@promptInput }"))
        assertTrue("remembers query and absolute scope", helper.contains("findSelQuery = query; findSelStart = start; findSelEnd = end") && helper.contains("findSelEdits = edits"))
        assertTrue("a changed buffer refuses a stale scope", helper.contains("if (findSelEdits != edits) { say(\"find.inSelection\", \"The buffer changed; select the range and enter the query again\"); return@promptInput }"))
        assertTrue("uses the shared pattern flags", helper.contains("FindPattern.build(query, useRegex, wholeWord)"))
        assertTrue("searches only the selected range and wraps", helper.contains("FindInSelection.next(t.toString(), start, end, p.pattern, p.regex, !caseSens, from)"))
        assertTrue("Enter alone steps from the end of the last match", helper.contains("val from = if (q.isBlank()) maxOf(ed.cursor.right, start) else start"))
        assertTrue("selects the hit and reports the count", helper.contains("ed.setSelectionRegion(a.line, a.column, b.line, b.column)") && helper.contains("in selection"))
    }

    @Test fun previousWalksBackwardInsideTheRangeAndWrapsToTheLastMatch() {
        val text = "xx foo yy foo zz"
        val last = FindInSelection.prev(text, 3, 13, "foo", false, false, 13)!!
        assertEquals(10, last.start)
        assertEquals(13, last.end)
        assertEquals(1, last.index)
        assertEquals(2, last.count)
        val first = FindInSelection.prev(text, 3, 13, "foo", false, false, 10)!!
        assertEquals(3, first.start)
        assertEquals(0, first.index)
        val wrapped = FindInSelection.prev(text, 3, 13, "foo", false, false, 3)!!
        assertEquals(10, wrapped.start)
        assertEquals(1, wrapped.index)
        assertNull(FindInSelection.prev(text, 3, 13, "nope", false, false, 13))
        assertNull(FindInSelection.prev(text, 2, 2, "foo", false, false, 2))
    }

    @Test fun thePreviousSelectionRowAndHandlerAreWired() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find Previous in Selection...\", \"\") { findInSelectionPrev() }"))
        assertTrue(act.contains("\"find.inSelectionPrev\" to { findInSelectionPrev() }"))
        val helper = Regex("private fun findInSelectionPrev\\(\\) \\{([\\s\\S]{0,2400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (findSelEdits != edits) { say(\"find.inSelectionPrev\", \"The buffer changed; select the range and enter the query again\"); return@promptInput }"))
        assertTrue(helper.contains("val from = if (q.isBlank()) minOf(ed.cursor.left, ed.cursor.right) else end"))
        assertTrue(helper.contains("FindInSelection.prev(t.toString(), start, end, p.pattern, p.regex, !caseSens, from)"))
        assertTrue(helper.contains("say(\"find.inSelectionPrev\", \"\${hit.index + 1}/\${hit.count}\" + (if (hit.truncated) \"+\" else \"\") + \" in selection\")"))
    }

}

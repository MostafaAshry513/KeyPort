package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: FIND FROM CLIPBOARD - open the find bar with the copied text as its query, instead of the current
 * selection or hand typing.
 *
 * Newlines are folded to spaces for the single-line field; an empty clipboard is refused with a message; the handler
 * opens FIND in find mode, sets the query and runs the search with the jump to the first match. The clipboard read
 * itself is the focused-app device leg in BLOCKED.md.
 */
class FindFromClipboardTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Find from Clipboard\", \"\") { findFromClipboard() }"))
        assertTrue(act.contains("\"find.fromClipboard\" to { findFromClipboard() }"))
    }

    @Test fun theHandlerReadsFoldsRefusesEmptyAndRunsTheSearch() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun findFromClipboard\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("reads the clipboard and folds newlines", helper.contains("val clip = clipboardText().replace('\\n', ' ').replace('\\r', ' ').trim()"))
        assertTrue("empty clipboard is refused", helper.contains("say(\"find.clipboard\", \"The clipboard is empty\")"))
        assertTrue("find mode, find field", helper.contains("replMode = false") && helper.contains("inReplField = false"))
        assertTrue("sets the query", helper.contains("findText = clip") && helper.contains("findFresh = false"))
        assertTrue("focuses the find bar", helper.contains("focus = Focus.FIND"))
        assertTrue("runs the search with the jump", helper.contains("runSearch(jump = true)"))
    }
}

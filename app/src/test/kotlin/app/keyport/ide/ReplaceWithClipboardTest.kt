package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * SEARCH: REPLACE WITH CLIPBOARD - open the replace bar with the clipboard text as the replacement, find field
 * active for the query; newlines fold to spaces like the bar's own paste, an empty clipboard is refused.
 */
class ReplaceWithClipboardTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Search: Replace with Clipboard\", \"\") { replaceWithClipboard() }"))
        assertTrue(act.contains("\"find.replaceFromClipboard\" to { replaceWithClipboard() }"))
    }

    @Test fun theHandlerFoldsRefusesEmptyAndPreloadsTheReplacementField() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun replaceWithClipboard\\(\\) \\{([\\s\\S]{0,500}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("reads and folds the clipboard", helper.contains("val clip = clipboardText().replace('\\r', ' ').replace('\\n', ' ').trim()"))
        assertTrue("empty clipboard is refused", helper.contains("say(\"find.replaceClipboard\", \"The clipboard is empty\")"))
        assertTrue("opens the replace bar", helper.contains("openFind(true)"))
        assertTrue("sets the replacement", helper.contains("replText = clip"))
        assertTrue("clears replacement selection", helper.contains("replSel = false"))
    }
}

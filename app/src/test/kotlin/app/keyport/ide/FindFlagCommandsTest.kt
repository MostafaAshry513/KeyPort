package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FIND: TOGGLE CASE / REGEX / WHOLE WORD FROM THE PALETTE - the find bar's flags are text-only in its row and were
 * toggled only by Alt+C/R/W, which a phone keyboard has no keys for.
 *
 * Each palette command flips the same shared flag the bar's Alt branch flips, reruns the live search only while the
 * find bar is focused, and reports the new state; the fields persist for the next find and for find-in-files.
 */
class FindFlagCommandsTest {
    @Test fun theThreePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        for ((label, handler, id) in listOf(
            Triple("Find: Toggle Case Sensitivity", "toggleFindCase", "find.caseSensitive"),
            Triple("Find: Toggle Regex", "toggleFindRegex", "find.regex"),
            Triple("Find: Toggle Whole Word", "toggleFindWholeWord", "find.wholeWord"),
        )) {
            assertTrue("palette row $label", act.contains("Cmd(\"$label\", \"\") { $handler() }"))
            assertTrue("bindable id $id", act.contains("\"$id\" to { $handler() }"))
        }
    }

    @Test fun theHandlersFlipTheSharedFlagsAndReportTheNewState() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("private fun toggleFindCase() { caseSens = !caseSens; findFlagChanged(\"Case sensitive\", caseSens) }"))
        assertTrue(act.contains("private fun toggleFindRegex() { useRegex = !useRegex; findFlagChanged(\"Regex\", useRegex) }"))
        assertTrue(act.contains("private fun toggleFindWholeWord() { wholeWord = !wholeWord; findFlagChanged(\"Whole word\", wholeWord) }"))
        val helper = Regex("private fun findFlagChanged\\(name: String, on: Boolean\\) \\{([\\s\\S]{0,300}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("reruns the live search when the find bar has focus", helper.contains("if (focus == Focus.FIND) runSearch(false)"))
        assertTrue("names the flag and its new state", helper.contains("toast(\"\$name: \" + if (on) \"on\" else \"off\")"))
    }

    @Test fun theFindBarFlagsAreTheSameFieldsTheAltKeysToggle() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("if (alt && k == KeyEvent.KEYCODE_C) { caseSens = !caseSens; runSearch(false); return true }"))
        assertTrue(act.contains("if (alt && k == KeyEvent.KEYCODE_R) { useRegex = !useRegex; runSearch(false); return true }"))
        assertTrue(act.contains("if (alt && k == KeyEvent.KEYCODE_W) { wholeWord = !wholeWord; runSearch(false); return true }"))
    }
}

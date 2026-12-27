package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FIND: EDIT REPLACEMENT TEXT - the replace field was reachable only by Tab in the find bar, a key a phone lacks.
 *
 * The palette command opens the replace bar and puts the active field in the replacement (`inReplField = true`), so
 * typing goes to replText; paired with the existing Find: Replace All (preview), replacement is usable without Ctrl
 * or Tab. The query stays when there is no selection (FindField.open ignores a null/empty selection).
 */
class FindReplacementFieldTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Find: Edit Replacement Text\", \"\") { editFindReplacement() }"))
        assertTrue(act.contains("\"find.editReplacement\" to { editFindReplacement() }"))
    }

    @Test fun theHandlerOpensReplaceAndActivatesTheReplacementField() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun editFindReplacement\\(\\) \\{([\\s\\S]{0,400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("opens the replace bar", helper.contains("openFind(true)"))
        assertTrue("typing goes to the replacement", helper.contains("inReplField = true"))
        assertTrue("does not keep a stale replacement selection", helper.contains("replSel = false"))
    }

    @Test fun theBarAndImeAlreadyRouteTypingToTheActiveField() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("typing in the bar goes to replText when inReplField", act.contains("Focus.FIND -> if (inReplField) { replText = (if (replSel) \"\" else replText) + t; replSel = false } else { findApply(findField().also { f -> t.forEach { f.type(it) } }); runSearch(true) }"))
        val findField = File("src/main/kotlin/app/keyport/ide/PureLogic.kt").readText()
        assertTrue("a null/empty selection keeps the current query", findField.contains("if (!selection.isNullOrEmpty() && !selection.contains('\\n')) text = selection"))
    }
}

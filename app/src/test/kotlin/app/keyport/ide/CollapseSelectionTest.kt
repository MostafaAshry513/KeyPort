package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: COLLAPSE THE SELECTION TO ITS START / END - the block stays the same block, the caret lands at one end of it, and
 * a bare caret says there is nothing to collapse.
 */
class CollapseSelectionTest {
    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Collapse the Selection to Its Start\", \"\") { collapseSelection(true) }"))
        assertTrue(act.contains("Cmd(\"Edit: Collapse the Selection to Its End\", \"\") { collapseSelection(false) }"))
        assertTrue(act.contains("\"edit.collapseToStart\" to { collapseSelection(true) }"))
        assertTrue(act.contains("\"edit.collapseToEnd\" to { collapseSelection(false) }"))
    }

    @Test fun theHandlerUsesTheSelectionEdgesAndRefusesABareCaret() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun collapseSelection\\(toStart: Boolean\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(id, \"Nothing is selected\"); return }"))
        assertTrue("the start is the selection's left edge and the end its right one", helper.contains("val at = if (toStart) c.left else c.right"))
        assertTrue(helper.contains("ed.setSelectionRegion(p.line, p.column, p.line, p.column)"))
        assertTrue(helper.contains("\"Caret at the start of the selection\""))
        assertTrue(helper.contains("\"Caret at the end of the selection\""))
    }
}

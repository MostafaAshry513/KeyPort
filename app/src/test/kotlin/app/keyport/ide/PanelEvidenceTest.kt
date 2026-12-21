package app.keyport.ide

import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File

/**
 * THE PANEL'S SELECTION IS EVIDENCE, AND EVIDENCE THAT CAN BE DELETED SILENTLY IS NOT EVIDENCE.
 *
 * No dump in this app carries a selected="true" node - the frames prove it: in run 50753154332 no pixel of the selection
 * colour appears in the panel while the title says the panel has focus. So the two commit rows, PANEL-COMMIT-ROW and
 * PALETTE-COMMIT-ROW, read the app's own log line to say which row a key acted on:
 *
 *   panel key code=66 ctrl=false sel=0->1 of 3 'Commit staged...' -> act
 *
 * If that line is dropped the rows lose their witness and go quiet instead of red, which is the failure mode this whole
 * suite exists to remove. It is pinned here because a failing build is louder than a row that cannot measure.
 */
class PanelEvidenceTest {
    private val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()

    @Test fun thePerKeyLineStillCarriesTheSelectionAndTheRow() {
        assertTrue("the per-key panel line is gone", src.contains("panel key code="))
        assertTrue("the line no longer says where the selection came from and went", src.contains("sel=\$before->\$panelSel of \$n"))
        assertTrue("the line no longer names the row it acted on", src.contains("panelLabels.getOrNull(panelSel)"))
        assertTrue("the line no longer says what the key did", src.contains("-> \$did"))
    }

    @Test fun theRowSetIsStillLogged() {
        assertTrue("the row-set line is gone", src.contains("panel rows=\$panelCount sel=\$panelSel"))
    }

    @Test fun everyExitFromThePanelKeyHandlerLogs() {
        val body = src.substringAfter("private fun panelKey(event: KeyEvent) {")
            .substringBefore("private fun panelSay(note: String) { panelNote = note }")
        val lines = body.lines()
        var checked = 0
        for ((i, line) in lines.withIndex()) {
            if (!Regex("\\breturn\\b").containsMatchIn(line)) continue
            checked++
            val window = lines.subList(maxOf(0, i - 3), i + 1)
            if (window.none { it.contains("log(") }) {
                fail("a panel key path returns without logging which row it acted on: ${line.trim()}")
            }
        }
        assertTrue("no return was found in panelKey, so this test measured nothing", checked > 0)
    }
}

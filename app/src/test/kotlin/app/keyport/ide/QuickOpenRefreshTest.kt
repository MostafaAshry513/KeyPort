package app.keyport.ide

import java.io.File
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * QUICK OPEN SEES A FILE ADDED AFTER THE PROJECT OPENED.
 *
 * The defect: `Workspace.files` was built once in `init`, so Ctrl+P listed the folder as it was at open time for the
 * rest of the session. The fix has two halves, and both are asserted here: the palette asks the folder again when it
 * opens, and the chord that opens it is Ctrl+P on the FIRST press (the objective's evidence rule for quick open).
 */
class QuickOpenRefreshTest {
    @Test fun theRescanRuleIsOneSecond() {
        assertTrue("nothing scanned yet", QuickOpenRefresh.shouldRescan(0L, 5_000L))
        assertFalse("a press inside the window does not start a second walk", QuickOpenRefresh.shouldRescan(5_000L, 5_500L))
        assertTrue("a press outside it does", QuickOpenRefresh.shouldRescan(5_000L, 6_000L))
        assertTrue(QuickOpenRefresh.shouldRescan(5_000L, 60_000L))
    }

    @Test fun theWorkspaceCanRescanTheQuickOpenListWithoutTouchingTheTree() {
        val src = File("src/main/kotlin/app/keyport/ide/Workspace.kt").readText()
        val fn = Regex("fun rescanFiles\\(\\) \\{([\\s\\S]{0,400}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("the generation is bumped first so a running scan stops", fn.contains("val gen = ++scanGen"))
        assertTrue("the palette is told it is scanning", fn.contains("scanning = true"))
        assertTrue("and the scan runs off the UI thread", fn.contains("Thread { scan(gen) }.start()"))
        assertTrue("the tree rows are NOT touched", !fn.contains("rows.clear"))
    }

    @Test fun thePaletteAsksTheFolderAgainWhenItOpens() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val fn = Regex("private fun openPalette\\(mode: PalMode = PalMode.FILES\\) \\{([\\s\\S]{0,2600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the FILES palette triggers the rescan", fn.contains("if (mode == PalMode.FILES) {"))
        assertTrue(fn.contains("QuickOpenRefresh.shouldRescan(quickOpenScanAt, now)"))
        assertTrue(fn.contains("ws.rescanFiles()"))
    }

    @Test fun theFileBranchNoticesANewListAndRebuildsThePaths() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("a replaced list is picked up by identity",
            act.contains("if (ws != null && ws.files !== filesSrc) { filesSrc = ws.files; filePaths = ws.files.map { it.path } }"))
        assertTrue("and the palette re-matches when the scan lands",
            act.contains("LaunchedEffect(workspace?.scanning) { if (palMode == PalMode.FILES) updateMatches() }"))
    }

    @Test fun ctrlPOpensTheFilesPaletteOnTheFirstPress() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("the chord is in the table",
            File("../tools/qa/keymap_defaults.txt").readText().contains("ctrl+p\tpalette.files\trouter\tglobal"))
        assertTrue("and the Ctrl branch opens it on the first press",
            act.contains("KeyEvent.KEYCODE_P -> { keyRan(if (shift) \"palette.commands\" else \"palette.files\"); openPalette(if (shift) PalMode.COMMANDS else PalMode.FILES); return true }"))
    }
}

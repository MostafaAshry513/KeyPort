package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * COLLAPSE ALL FOLDERS FROM THE PALETTE - fold every expanded folder in the local or server tree in one command.
 *
 * The loop runs from the last row upward because collapse removes the rows below a folder; a row already removed as a
 * descendant is skipped. No tree or nothing expanded is reported. The visible tree change is a device leg in
 * BLOCKED.md; this pins the rows/ids, the bottom-up loop and the refusals.
 */
class CollapseAllFoldersTest {
    @Test fun bothPaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Collapse All Folders\", \"\") { collapseExplorerAll() }"))
        assertTrue(act.contains("Cmd(\"Remote: Collapse All Server Folders\", \"\") { collapseServerTreeAll() }"))
        assertTrue(act.contains("\"file.explorerCollapseAll\" to { collapseExplorerAll() }"))
        assertTrue(act.contains("\"remote.treeCollapseAll\" to { collapseServerTreeAll() }"))
    }

    @Test fun theLocalHelperFoldsBottomUpAndReportsWhatItDid() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun collapseExplorerAll\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no folder is refused with a message", helper.contains("say(\"file.explorerCollapseAll\", \"No folder is open\")"))
        assertTrue("walks rows from the last one upward", helper.contains("for (i in ws.rows.size - 1 downTo 0)"))
        assertTrue("a removed descendant is skipped", helper.contains("val row = ws.rows.getOrNull(i) ?: continue"))
        assertTrue("collapses only expanded folders through the tree's own collapse", helper.contains("if (row.expanded) { ws.collapse(i); n++ }"))
        assertTrue("reports nothing expanded / the count", helper.contains("No folder is expanded") && helper.contains("Collapsed \$n folder(s)"))
    }

    @Test fun theServerHelperFoldsBottomUpAndReportsWhatItDid() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun collapseServerTreeAll\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no server tree is refused with a message", helper.contains("say(\"remote.treeCollapseAll\", \"No server folder is shown in the sidebar\")"))
        assertTrue("walks rows from the last one upward", helper.contains("for (i in rt.rows.size - 1 downTo 0)"))
        assertTrue("a removed descendant is skipped", helper.contains("val row = rt.rows.getOrNull(i) ?: continue"))
        assertTrue("collapses only expanded folders through the tree's own collapse", helper.contains("if (row.expanded) { rt.collapse(i); n++ }"))
        assertTrue("reports nothing expanded / the count", helper.contains("No folder is expanded") && helper.contains("Collapsed \$n folder(s)"))
    }
}

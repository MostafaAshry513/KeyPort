package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EXPLORER FILE COMMANDS FROM THE PALETTE - the tree's n / Shift+N / F2 / Del reached without a hardware keyboard.
 *
 * The SAF work is not reimplemented: each palette row calls the existing treeNew/treeRename/treeDelete with the
 * selected row index, so prompts, name validation, refresh and open-tab updates stay one implementation. The actual
 * create/rename/delete through a content resolver is a device leg in BLOCKED.md; this pins the wiring and refusals.
 */
class ExplorerFileCommandsTest {
    @Test fun everyExplorerRowAndBindableIdReachesTheCommand() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        for ((label, id) in listOf(
            "File: New File in Explorer" to "file.explorerNewFile",
            "File: New Folder in Explorer" to "file.explorerNewFolder",
            "File: Rename Selected in Explorer" to "file.explorerRename",
            "File: Delete Selected in Explorer" to "file.explorerDelete",
        )) {
            assertTrue("palette row $label", act.contains("Cmd(\"$label\", \"\") { explorerCommand(\"$id\") }"))
            assertTrue("bindable id $id", act.contains("\"$id\" to { explorerCommand(\"$id\") }"))
        }
    }

    @Test fun theHelperDelegatesToTheTreesOwnCommandsAndRefusesOutLoud() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun explorerCommand\\(cmd: String\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no workspace is refused with a message", helper.contains("say(cmd, \"No folder is open\")"))
        assertTrue("reads the selected row", helper.contains("val i = ws.selected"))
        assertTrue("an empty strip is refused with a message", helper.contains("say(cmd, \"No item is selected in the explorer\")"))
        assertTrue("new file", helper.contains("treeNew(ws, i, false)"))
        assertTrue("new folder", helper.contains("treeNew(ws, i, true)"))
        assertTrue("rename", helper.contains("treeRename(ws, i)"))
        assertTrue("delete", helper.contains("treeDelete(ws, i)"))
    }
}

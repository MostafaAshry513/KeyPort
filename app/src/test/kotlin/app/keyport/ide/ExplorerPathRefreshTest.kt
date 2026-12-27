package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EXPLORER / SERVER TREE COPY PATH AND REFRESH FROM THE PALETTE - the tree's c and r keys without a keyboard.
 *
 * Copy puts the selected row's own path (entry.path locally, row.path on the server) on the clipboard and names it;
 * refresh re-lists the open folder/tree. No folder, no server tree, or no selected row is refused with a message.
 * The real SAF/SFTP listing is a device leg in BLOCKED.md.
 */
class ExplorerPathRefreshTest {
    @Test fun everyCopyAndRefreshRowAndBindableIdExists() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        for ((label, handler, id) in listOf(
            Triple("File: Copy Explorer Path", "explorerCopySelectedPath", "file.explorerCopyPath"),
            Triple("File: Refresh Explorer", "refreshExplorer", "file.explorerRefresh"),
            Triple("Remote: Copy Server Tree Path", "remoteCopySelectedPath", "remote.treeCopyPath"),
            Triple("Remote: Refresh Server Tree", "refreshServerTree", "remote.treeRefresh"),
        )) {
            assertTrue("palette row $label", act.contains("Cmd(\"$label\", \"\") { $handler() }"))
            assertTrue("bindable id $id", act.contains("\"$id\" to { $handler() }"))
        }
    }

    @Test fun localCopyAndRefreshReadTheSelectedRowAndRefuseOutLoud() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val copy = Regex("private fun explorerCopySelectedPath\\(\\) \\{([\\s\\S]{0,600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(copy.contains("say(\"file.explorerCopyPath\", \"No folder is open\")"))
        assertTrue(copy.contains("ws.rows.getOrNull(ws.selected)"))
        assertTrue(copy.contains("say(\"file.explorerCopyPath\", \"No item is selected in the explorer\")"))
        assertTrue(copy.contains("setClipboard(row.entry.path)"))
        assertTrue(copy.contains("say(\"file.explorerCopyPath\", \"Copied "))
        val refresh = Regex("private fun refreshExplorer\\(\\) \\{([\\s\\S]{0,400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(refresh.contains("say(\"file.explorerRefresh\", \"No folder is open\")"))
        assertTrue(refresh.contains("ws.refresh()"))
    }

    @Test fun remoteCopyAndRefreshReadTheSelectedRowAndRefuseOutLoud() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val copy = Regex("private fun remoteCopySelectedPath\\(\\) \\{([\\s\\S]{0,600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(copy.contains("say(\"remote.treeCopyPath\", \"No server folder is shown in the sidebar\")"))
        assertTrue(copy.contains("rt.rows.getOrNull(rt.selected)"))
        assertTrue(copy.contains("say(\"remote.treeCopyPath\", \"No item is selected in the server tree\")"))
        assertTrue(copy.contains("setClipboard(row.path)"))
        assertTrue(copy.contains("say(\"remote.treeCopyPath\", \"Copied "))
        val refresh = Regex("private fun refreshServerTree\\(\\) \\{([\\s\\S]{0,400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(refresh.contains("say(\"remote.treeRefresh\", \"No server folder is shown in the sidebar\")"))
        assertTrue(refresh.contains("rt.refresh()"))
    }
}

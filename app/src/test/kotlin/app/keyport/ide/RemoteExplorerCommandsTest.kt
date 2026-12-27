package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * REMOTE SERVER TREE FILE COMMANDS FROM THE PALETTE - the remote tree's n / Shift+N / F2 / Del without a hardware
 * keyboard. Each row delegates to the existing SFTP body now shared with the key handler, so prompts, validation,
 * refresh and open-tab re-pointing stay one implementation. The actual SFTP calls are a device leg in BLOCKED.md.
 */
class RemoteExplorerCommandsTest {
    @Test fun everyRemoteTreeRowAndBindableIdExists() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        for ((label, id) in listOf(
            "Remote: New File in Server Tree" to "remote.treeNewFile",
            "Remote: New Folder in Server Tree" to "remote.treeNewFolder",
            "Remote: Rename Selected in Server Tree" to "remote.treeRename",
            "Remote: Delete Selected in Server Tree" to "remote.treeDelete",
        )) {
            assertTrue("palette row $label", act.contains("Cmd(\"$label\", \"\") { remoteExplorerCommand(\"$id\") }"))
            assertTrue("bindable id $id", act.contains("\"$id\" to { remoteExplorerCommand(\"$id\") }"))
        }
    }

    @Test fun theHelperRefusesOutLoudAndDelegatesToTheSharedRemoteBodies() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun remoteExplorerCommand\\(cmd: String\\) \\{([\\s\\S]{0,800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no server tree is refused with a message", helper.contains("say(cmd, \"No server folder is shown in the sidebar\")"))
        assertTrue("reads the selected remote row", helper.contains("val i = rt.selected"))
        assertTrue("an empty remote strip is refused with a message", helper.contains("say(cmd, \"No item is selected in the server tree\")"))
        assertTrue(helper.contains("remoteTreeNew(rt, i, false)"))
        assertTrue(helper.contains("remoteTreeNew(rt, i, true)"))
        assertTrue(helper.contains("remoteTreeRename(rt, i)"))
        assertTrue(helper.contains("remoteTreeDelete(rt, i)"))
    }

    @Test fun theKeyboardAndPaletteShareTheSameSftpBodies() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val key = Regex("private fun remoteTreeKey\\(event: KeyEvent\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("n still reaches the shared new-file body", key.contains("KeyEvent.KEYCODE_N -> remoteTreeNew(rt, i, event.isShiftPressed)"))
        assertTrue("F2 still reaches the shared rename body", key.contains("KeyEvent.KEYCODE_F2 -> remoteTreeRename(rt, i)"))
        assertTrue("Del still reaches the shared delete body", key.contains("KeyEvent.KEYCODE_FORWARD_DEL, KeyEvent.KEYCODE_DEL -> remoteTreeDelete(rt, i)"))
        assertTrue(act.contains("remoteFs.mkdir(\"\$dir/\$n\")") && act.contains("remoteFs.create(\"\$dir/\$n\")"))
        assertTrue("rename re-points open remote tabs", act.contains("d.remote = to; d.name = n"))
        assertTrue("delete asks for the y confirmation", act.contains("? type y\") { a ->") && act.contains("remoteFs.remove(r.path, r.isDir)"))
    }
}

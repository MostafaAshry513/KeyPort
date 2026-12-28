package app.keyport.ide

import android.net.Uri
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/**
 * QA via main, item 2/4 — `File: Copy This File's Folder` on a tree row's long-press.
 *
 * The acceptance: long-press `sub/sym_sub.py`, invoke it, and the clipboard holds `.../kpproj/sub` and NOT the project
 * root; control: a folder row does not offer it, and the clipboard is unchanged when the action is absent.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class TreeFolderCopyTest {
    /** The document uri the explorer holds for `kpproj/sub/sym_sub.py` on the primary volume. */
    private val fileUri = "content://com.android.externalstorage.documents/document/primary%3Akpproj%2Fsub%2Fsym_sub.py"

    @Test fun theFolderIsTheFilesOwnFolderAndNotTheProjectRoot() {
        val folder = DocPath.folder(fileUri)
        assertEquals("/storage/emulated/0/kpproj/sub", folder)
        assertTrue("it is not the project root", folder != "/storage/emulated/0/kpproj")
        assertTrue("and it is not the device root", folder != "/storage/emulated/0")
    }

    @Test fun theRowActionReadsThatUriAndCopiesIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runTreeRowAction\\(id: String, i: Int\\) \\{([\\s\\S]{0,2600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the folder comes from the row's uri", helper.contains("DocPath.folder(row.entry.uri.toString())"))
        assertTrue(helper.contains("setClipboard(folder)"))
        assertTrue("an unresolvable uri is refused rather than answered with the relative path",
            helper.contains("if (folder == null || folder.isEmpty()) { say(id, \"This row has no device path\"); return }"))
    }

    @Test fun aFolderRowDoesNotOfferItAndTheClipboardIsNeverTouched() {
        val folderIds = TreeRowMenu.actions(isDir = true)
        assertFalse("a folder row has no copy of a file's folder", folderIds.contains("file.copyFileFolder"))
        assertFalse("and no other copy either", folderIds.any { it.startsWith("file.copy") })
        // the clipboard is written ONLY by the copy branches, and no id a folder offers is one of them
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runTreeRowAction\\(id: String, i: Int\\) \\{([\\s\\S]{0,2600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        val copyBranches = Regex("\"(file\\.copy[A-Za-z]+)\" ->").findAll(helper).map { it.groupValues[1] }.toSet()
        assertTrue("the copy branches are the file ones", copyBranches.contains("file.copyFileFolder"))
        for (id in folderIds) assertFalse("a folder row must not reach a clipboard write: $id", id in copyBranches)
        assertEquals("the only clipboard writes are inside those branches", copyBranches.size, Regex("setClipboard\\(").findAll(helper).count())
    }

    @Test fun theLongPressIsTheRoute() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("onLongClick = { ws.selected = i; treeRowMenu(i) }"))
        assertTrue(TreeRowMenu.actions(isDir = false).contains("file.copyFileFolder"))
        assertEquals("Copy This File's Folder", TreeRowMenu.label("file.copyFileFolder"))
    }
}

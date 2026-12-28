package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FILE TREE: the long-press menu on a row - a FILE offers "Copy This File's Folder" (plus its path and name), a FOLDER
 * must NOT, and the copies read the row that was pressed rather than the active tab.
 */
class TreeRowMenuTest {
    @Test fun aFileRowOffersCopyThisFilesFolder() {
        assertTrue(TreeRowMenu.actions(isDir = false).contains("file.copyFileFolder"))
        assertEquals("Copy This File's Folder", TreeRowMenu.label("file.copyFileFolder"))
    }

    @Test fun aFolderRowDoesNotOfferIt() {
        assertFalse("a folder's folder is not the thing the reader pressed", TreeRowMenu.actions(isDir = true).contains("file.copyFileFolder"))
        assertTrue("but the explorer operations are there", TreeRowMenu.actions(isDir = true).contains("file.explorerRename"))
        assertFalse("and a folder does not get the file copies", TreeRowMenu.actions(isDir = true).contains("file.copyFileName"))
    }

    @Test fun theLongPressIsTheRouteAndItActsOnThePressedRow() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("the row is clickable AND long-pressable", act.contains("onLongClick = { ws.selected = i; treeRowMenu(i) }"))
        val helper = Regex("private fun treeRowMenu\\(i: Int\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the press selects the row first", helper.contains("ws.selected = i"))
        assertTrue("the actions come from the row's kind", helper.contains("TreeRowMenu.actions(row.entry.isDir)"))
        assertTrue("and the menu is the existing list", helper.contains("showList("))
    }

    @Test fun theCopyReadsTheRowsOwnUriAndNotTheActiveTab() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runTreeRowAction\\(id: String, i: Int\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the folder comes from the row's uri", helper.contains("DocPath.folder(row.entry.uri.toString())"))
        assertTrue("an unresolvable uri is refused, not answered with the relative path",
            helper.contains("if (folder == null || folder.isEmpty()) { say(id, \"This row has no device path\"); return }"))
        assertTrue("the relative path is never copied", !helper.contains("setClipboard(row.entry.path"))
        assertTrue(helper.contains("setClipboard(folder)"))
        assertTrue("the explorer commands still run on the selection", helper.contains("explorerCommand(id)"))
    }
}

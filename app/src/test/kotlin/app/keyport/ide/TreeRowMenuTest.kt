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

    @Test fun aFileRowAlsoOffersRenameAndDelete() {
        val file = TreeRowMenu.actions(isDir = false)
        assertTrue("a reader long-pressing a file to rename it must find it", file.contains("file.explorerRename"))
        assertTrue(file.contains("file.explorerDelete"))
        assertEquals("Rename", TreeRowMenu.label("file.explorerRename"))
        assertEquals("Delete", TreeRowMenu.label("file.explorerDelete"))
        assertTrue("and a folder still does not get the file copies",
            !TreeRowMenu.actions(isDir = true).contains("file.copyFileFolder"))
    }

    @Test fun aFileRowOffersTheStemAndAFolderDoesNot() {
        assertTrue(TreeRowMenu.actions(isDir = false).contains("file.copyFileStem"))
        assertEquals("Copy This File's Name Without Extension", TreeRowMenu.label("file.copyFileStem"))
        assertFalse("a folder has no file name to strip", TreeRowMenu.actions(isDir = true).contains("file.copyFileStem"))
    }

    @Test fun theStemIsTheRowsOwnNameWithTheLastExtensionDropped() {
        // the acceptance for the request: sym_a.py -> sym_a, pat_b.md -> pat_b, and no extension means unchanged
        assertEquals("sym_a", DocPath.fileStem("sym_a.py"))
        assertEquals("pat_b", DocPath.fileStem("pat_b.md"))
        assertEquals("README", DocPath.fileStem("README"))
        assertEquals("archive.tar", DocPath.fileStem("archive.tar.gz"))
    }

    @Test fun theRowActionCopiesTheRowsStem() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runTreeRowAction\\(id: String, i: Int\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the stem comes from the row's own name", helper.contains("val stem = DocPath.fileStem(row.entry.name)"))
        assertTrue(helper.contains("setClipboard(stem)"))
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
        val helper = Regex("private fun runTreeRowAction\\(id: String, i: Int\\) \\{([\\s\\S]{0,2600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the folder comes from the row's uri", helper.contains("DocPath.folder(row.entry.uri.toString())"))
        assertTrue("an unresolvable uri is refused, not answered with the relative path",
            helper.contains("if (folder == null || folder.isEmpty()) { say(id, \"This row has no device path\"); return }"))
        assertTrue("the relative path is never copied", !helper.contains("setClipboard(row.entry.path"))
        assertTrue(helper.contains("setClipboard(folder)"))
        assertTrue("the explorer commands still run on the selection", helper.contains("explorerCommand(id)"))
    }
}

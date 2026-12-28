package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * FILE: COPY THIS FILE'S FOLDER / NAME WITHOUT EXTENSION - the open tab's own folder (not the explorer's selection) and
 * its stem, with the dot rules a reader means.
 */
class FileFolderAndStemTest {
    @Test fun theStemDropsOnlyTheLastExtension() {
        assertEquals("notes", DocPath.fileStem("notes.md"))
        assertEquals("archive.tar", DocPath.fileStem("archive.tar.gz"))
        assertEquals("a name with no dot is its own stem", "Makefile", DocPath.fileStem("Makefile"))
        assertEquals("a dot-name keeps its name", ".gitignore", DocPath.fileStem(".gitignore"))
        assertEquals("the folder is not part of the stem", "notes", DocPath.fileStem("/sdcard/notes.md"))
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"File: Copy This File's Folder\", \"\") { copyThisFileFolder() }"))
        assertTrue(act.contains("Cmd(\"File: Copy This File's Name Without Extension\", \"\") { copyThisFileStem() }"))
        assertTrue(act.contains("\"file.copyFileFolder\" to { copyThisFileFolder() }"))
        assertTrue(act.contains("\"file.copyFileStem\" to { copyThisFileStem() }"))
        val folder = Regex("private fun copyThisFileFolder\\(\\) \\{([\\s\\S]{0,500}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(folder.contains("DocPath.folder(doc.uri?.toString())"))
        assertTrue(folder.contains("setClipboard(folder)"))
        val stem = Regex("private fun copyThisFileStem\\(\\) \\{([\\s\\S]{0,500}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(stem.contains("DocPath.fileStem(doc.name)"))
        assertTrue(stem.contains("setClipboard(stem)"))
        assertTrue(stem.contains("\"This tab has no name\""))
    }
}

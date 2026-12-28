package app.keyport.ide

import android.net.Uri
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/**
 * QUICK OPEN IS FED BY THE TREE'S OWN LISTING, APPEND-ONLY.
 *
 * The defect: the quick-open list was rebuilt by a walk of its own, so a file that arrived after the project opened
 * showed in the tree (which re-lists) and stayed invisible to Ctrl+P. The fix is one source: `loadRoot()` and
 * `refresh()` append what they listed into `files`, and nothing walks the project again. These tests pin the merge rule
 * and the wiring that makes it the only source.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class FileIndexTest {
    private fun file(docId: String, path: String) =
        Entry(Uri.parse("content://com.android.externalstorage.documents/document/primary%3A$path"), docId, path.substringAfterLast('/'), false, path)

    private fun dir(docId: String, path: String) =
        Entry(Uri.parse("content://com.android.externalstorage.documents/tree/primary%3A$path"), docId, path.substringAfterLast('/'), true, path)

    @Test fun aFileTheTreeJustListedIsAppended() {
        val existing = listOf(file("1", "a.py"))
        val merged = FileIndex.merge(existing, listOf(file("2", "zz_new.py")))
        assertEquals(listOf("a.py", "zz_new.py"), merged.map { it.path })
    }

    @Test fun anEntryAlreadyPresentIsNotAddedTwice() {
        val existing = listOf(file("1", "a.py"))
        val merged = FileIndex.merge(existing, listOf(file("1", "a.py"), file("2", "b.py")))
        assertEquals(listOf("a.py", "b.py"), merged.map { it.path })
    }

    @Test fun aDirectoryIsNotAFile() {
        val merged = FileIndex.merge(emptyList(), listOf(dir("d1", "sub"), file("1", "a.py")))
        assertEquals(listOf("a.py"), merged.map { it.path })
    }

    @Test fun nothingNewKeepsTheSameListSoThePaletteSeesNoChange() {
        val existing = listOf(file("1", "a.py"))
        assertSame("identity is how the palette tells a real change from a no-op", existing, FileIndex.merge(existing, emptyList()))
        assertSame(existing, FileIndex.merge(existing, listOf(file("1", "a.py"), dir("d", "sub"))))
    }

    @Test fun theListStopsAtTheCap() {
        val full = (1..FileIndex.CAP).map { file("$it", "f$it.py") }
        val merged = FileIndex.merge(full, listOf(file("new", "zz.py")))
        assertEquals(FileIndex.CAP, merged.size)
        assertTrue("the cap is not exceeded", merged.none { it.path == "zz.py" })
    }

    @Test fun theTreeListingsAppendAndNothingWalksTheProjectAgain() {
        val src = File("src/main/kotlin/app/keyport/ide/Workspace.kt").readText()
        for (name in listOf("loadRoot", "refresh")) {
            val fn = Regex("fun $name\\(\\) \\{([\\s\\S]{0,2000}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
            assertTrue("$name appends what it listed", fn.contains("appendToFiles("))
            assertTrue("$name does NOT start a second walk", !fn.contains("scan("))
        }
        val open = Regex("fun openProject\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("the open-time walk is the only scan", open.contains("scan(gen)"))
        assertEquals("scan( is called from exactly one place", 1, Regex("\\bscan\\(gen\\)").findAll(src).count())
    }

    @Test fun thePaletteDoesNotScanAndTheOpenPathUsesTheOneWalk() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("the palette no longer asks for a rescan", !act.contains("rescanFiles()"))
        assertTrue("opening a project is the one walk", act.contains("ws.openProject()"))
        assertTrue(act.contains("next.openProject()"))
        assertTrue("a replaced list still re-runs the match",
            act.contains("LaunchedEffect(workspace?.files) { if (palMode == PalMode.FILES) updateMatches() }"))
    }
}

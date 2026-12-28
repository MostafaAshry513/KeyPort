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
 * QA via main, item 3/4 — `File: Copy This File's Name Without Extension` on the same long-press menu.
 *
 * The acceptance: `sym_a.py` copies `sym_a`, `pat_b.md` copies `pat_b`; control: a file with no extension copies its name
 * unchanged, and a file whose name is only an extension (`.gitignore`) does not produce an empty string.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class TreeStemCopyTest {
    /** The row the explorer holds for a file in the project; the stem is taken from `entry.name`, as the action does. */
    private fun row(name: String) =
        Entry(Uri.parse("content://com.android.externalstorage.documents/document/primary%3Akpproj%2F$name"), "id", name, false, "kpproj/$name")

    @Test fun theTwoNamedCasesCopyTheirStem() {
        assertEquals("sym_a", DocPath.fileStem(row("sym_a.py").name))
        assertEquals("pat_b", DocPath.fileStem(row("pat_b.md").name))
    }

    @Test fun aFileWithNoExtensionCopiesItsNameUnchanged() {
        assertEquals("README", DocPath.fileStem(row("README").name))
        assertEquals("Makefile", DocPath.fileStem(row("Makefile").name))
    }

    @Test fun aNameThatIsOnlyAnExtensionDoesNotProduceAnEmptyString() {
        val stem = DocPath.fileStem(row(".gitignore").name)
        assertEquals(".gitignore", stem)
        assertTrue("never empty", stem.isNotEmpty())
        assertEquals(".env", DocPath.fileStem(row(".env").name))
    }

    @Test fun theRowActionCopiesThatStemAndTheFolderMenuHasNoSuchRow() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runTreeRowAction\\(id: String, i: Int\\) \\{([\\s\\S]{0,2600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the stem comes from the row's own name", helper.contains("val stem = DocPath.fileStem(row.entry.name)"))
        assertTrue(helper.contains("setClipboard(stem)"))
        assertTrue("an empty stem is refused rather than copied", helper.contains("if (stem.isEmpty()) { say(id, \"This row has no name\"); return }"))
        assertTrue(TreeRowMenu.actions(isDir = false).contains("file.copyFileStem"))
        assertFalse("a folder row has no file name to strip", TreeRowMenu.actions(isDir = true).contains("file.copyFileStem"))
        assertEquals("Copy This File's Name Without Extension", TreeRowMenu.label("file.copyFileStem"))
    }
}

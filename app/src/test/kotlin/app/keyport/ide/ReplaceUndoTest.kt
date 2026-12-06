package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The undo of a replace-in-files: the only copy of the text as it was before the replace, so a defect here costs the
 * user the file rather than a re-run. The snapshot is written file by file BEFORE each target is overwritten, and the
 * manifest pairs entry N with N.old and N.new - pairing by position means anything that shifts a manifest line (a
 * blank line, a line dropped mid-write) hands back another file's bytes as the undo of this one.
 */
class ReplaceUndoTest {
    private val root = Files.createTempDirectory("replundo").toFile()
    private val dir = File(root, "undo")

    @After fun clean() { root.deleteRecursively() }

    private fun entry(n: Int, remote: Boolean = false) = ReplaceUndo.Entry(
        remote, "/src/file$n.py", "file$n.py",
        "old $n".toByteArray(), "new $n".toByteArray()
    )

    @Test fun snapshotRoundTripsThroughDisk() {
        ReplaceUndo(dir).save(listOf(entry(0), entry(1, remote = true)))
        val back = ReplaceUndo(dir).load()
        assertEquals(2, back.size)
        assertEquals("/src/file0.py", back[0].src)
        assertEquals("old 0", String(back[0].old))
        assertEquals("new 1", String(back[1].new))
        assertFalse(back[0].remote)
        assertTrue(back[1].remote)
    }

    @Test fun aBlankLineInTheManifestDoesNotShiftThePairing() {
        ReplaceUndo(dir).save(listOf(entry(0), entry(1), entry(2)))
        File(dir, "manifest.tsv").writeText(
            File(dir, "manifest.tsv").readText().lines().let { l ->
                l[0] + "\n" + l[1] + "\n\n" + l[2] + "\n"
            }
        )
        val back = ReplaceUndo(dir).load()
        assertEquals(3, back.size)
        assertEquals("old 0", String(back[0].old))
        assertEquals("old 1", String(back[1].old))
        assertEquals("old 2", String(back[2].old))
    }

    @Test fun aWriteThatChangedNothingKeepsThePreviousSnapshot() {
        ReplaceUndo(dir).save(listOf(entry(0)))
        ReplaceUndo(dir).begin()
        ReplaceUndo(dir).append(entry(1))
        ReplaceUndo(dir).commit(0)
        val back = ReplaceUndo(dir).load()
        assertEquals(1, back.size)
        assertEquals("old 0", String(back[0].old))
    }

    @Test fun aWriteThatChangedSomethingReplacesIt() {
        ReplaceUndo(dir).save(listOf(entry(0)))
        ReplaceUndo(dir).save(listOf(entry(1)))
        val back = ReplaceUndo(dir).load()
        assertEquals(1, back.size)
        assertEquals("/src/file1.py", back[0].src)
    }

    @Test fun nothingSavedMeansNothingToUndo() {
        assertFalse(ReplaceUndo(dir).exists())
        assertEquals(0, ReplaceUndo(dir).load().size)
    }

    @Test fun clearRemovesBothTheSnapshotAndAHalfWrittenOne() {
        val u = ReplaceUndo(dir)
        u.save(listOf(entry(0)))
        assertTrue(u.exists())
        u.clear()
        assertFalse(u.exists())
        assertEquals(0, u.load().size)
        assertFalse(File(root, "undo.tmp").exists())
    }

    @Test fun aMissingPairFileIsSkippedRatherThanHandedBackWrong() {
        ReplaceUndo(dir).save(listOf(entry(0), entry(1)))
        File(dir, "0.new").delete()
        val back = ReplaceUndo(dir).load()
        assertEquals(1, back.size)
        assertEquals("/src/file1.py", back[0].src)
        assertEquals("old 1", String(back[0].old))
    }
}

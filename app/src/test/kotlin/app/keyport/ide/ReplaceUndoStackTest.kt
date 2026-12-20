package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The undo store held one snapshot and the next replace deleted it (commit deleted the folder the snapshot lived in),
 * so a user who replaced across the folder twice could undo the second and never the first. The stack is held to that
 * here: every level undoable in turn, each level's own bytes kept, the per-level guard intact, and the caps reported
 * instead of a replace failing because its undo did not fit.
 */
class ReplaceUndoStackTest {
    private fun dir(): File = Files.createTempDirectory("replace-undo").toFile()

    private fun entry(src: String, old: String, new: String) =
        ReplaceUndo.Entry(false, src, src, old.toByteArray(), new.toByteArray())

    @Test fun aSecondReplaceKeepsTheFirstUndo() {
        val u = ReplaceUndo(dir())
        u.save(listOf(entry("a.py", "one", "two")))
        u.save(listOf(entry("a.py", "two", "three")))
        assertEquals("three", String(u.load().single().new))
        u.drop()
        assertEquals("two", String(u.load().single().new))
        u.drop()
        assertFalse(u.exists())
    }

    @Test fun everyLevelComesBackInReverseOrder() {
        val u = ReplaceUndo(dir())
        u.save(listOf(entry("a.py", "s0", "s1")))
        u.save(listOf(entry("a.py", "s1", "s2")))
        u.save(listOf(entry("a.py", "s2", "s3")))
        val seen = ArrayList<String>()
        while (u.exists()) { seen.add(String(u.load().single().new)); u.drop() }
        assertEquals(listOf("s3", "s2", "s1"), seen)
    }

    @Test fun anOlderLevelCarriesOnlyItsOwnFiles() {
        val u = ReplaceUndo(dir())
        u.save(listOf(entry("a.py", "a0", "a1"), entry("b.py", "b0", "b1")))
        u.save(listOf(entry("c.py", "c0", "c1")))
        // The newer replace wrote c.py only: undoing it checks c.py against c1 and says nothing about a.py or b.py.
        assertEquals(listOf("c.py"), u.load().map { it.src })
        u.drop()
        assertEquals(listOf("a.py", "b.py"), u.load().map { it.src })
    }

    @Test fun aReplaceThatWroteNothingKeepsTheUndoItFound() {
        val u = ReplaceUndo(dir())
        u.save(listOf(entry("a.py", "one", "two")))
        u.begin()
        u.append(entry("a.py", "two", "three"))
        u.commit(0)
        assertEquals("two", String(u.load().single().new))
    }

    @Test fun theOldestLevelFallsOffAfterTheCap() {
        val u = ReplaceUndo(dir(), maxLevels = 3)
        for (i in 0 until 5) u.save(listOf(entry("a.py", "s$i", "s${i + 1}")))
        val seen = ArrayList<String>()
        while (u.exists()) { seen.add(String(u.load().single().new)); u.drop() }
        assertEquals(listOf("s5", "s4", "s3"), seen)
    }

    @Test fun aSnapshotOverTheFileCapRecordsWhatItCanAndSaysSo() {
        val u = ReplaceUndo(dir(), maxFiles = 4)
        u.begin()
        for (i in 0 until 7) u.append(entry("f$i.py", "x", "y"))
        u.commit(7)
        assertEquals(4, u.load().size)
        assertTrue(u.notes.any { it.contains("undo covers 4 of 7 files") })
    }

    @Test fun aSnapshotOverTheByteCapIsTruncatedRatherThanFailing() {
        val u = ReplaceUndo(dir(), maxBytes = 200)
        val big = "z".repeat(40)                       // 80 bytes an entry: two fit under 200, the third does not
        u.begin()
        u.append(entry("a.py", big, big))
        u.append(entry("b.py", big, big))
        u.append(entry("c.py", big, big))
        u.commit(3)
        assertEquals(2, u.load().size)
        assertTrue(u.notes.any { it.contains("undo covers 2 of 3 files") })
    }

    @Test fun theFolderStaysUnderTheTotalCapAndSaysWhatItDropped() {
        val u = ReplaceUndo(dir(), maxBytes = 200, totalBytes = 150)
        val big = "z".repeat(40)
        u.save(listOf(entry("a.py", big, big)))
        u.save(listOf(entry("b.py", big, big)))
        u.save(listOf(entry("c.py", big, big)))
        assertEquals("c.py", u.load().single().src)
        u.drop()
        assertFalse("only the newest level survives the total cap", u.exists())
        assertTrue(u.notes.any { it.contains("size cap") })
    }
}

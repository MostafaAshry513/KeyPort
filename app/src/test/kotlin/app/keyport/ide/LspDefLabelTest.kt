package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * How a file an answer points at is named, in the log line and in the sentence on screen.
 *
 * THE DEFECT THIS PINS. Both used the target's basename, so in a tree with two app.py files - or the dozen __init__.py a
 * Python package tree has - two different answers read the same, and neither the log nor the status line said which file
 * the definition was in. The device rows still own whether pylsp answers at all and whether the sentence reaches the
 * screen; this owns the name in it.
 */
class LspDefLabelTest {

    /** The ordinary case, and the one every existing row's `file=` assertion depends on: one file of that name. */
    @Test
    fun aUniqueNameIsTheBareFileName() {
        val uris = listOf("file:///sdcard/Documents/kpproj/app.py", "file:///sdcard/Documents/kpproj/lib.py")
        assertEquals("lib.py", LspFeatures.refLabel(uris[1], uris))
        assertEquals("app.py", LspFeatures.refLabel(uris[0], uris))
    }

    /** Two files of the same name, in different directories: the answer has to say which. */
    @Test
    fun twoFilesWithOneNameAreNamedByTheirDirectory() {
        val uris = listOf(
            "file:///sdcard/Documents/kpproj/pkg1/util.py",
            "file:///sdcard/Documents/kpproj/pkg2/util.py",
        )
        assertEquals("pkg1/util.py", LspFeatures.refLabel(uris[0], uris))
        assertEquals("pkg2/util.py", LspFeatures.refLabel(uris[1], uris))
    }

    /** Three, where two still collide at two segments: only those two grow, the third keeps its short name. */
    @Test
    fun onlyTheCollidingNamesGrow() {
        val uris = listOf(
            "file:///sdcard/p1/deep/__init__.py",
            "file:///sdcard/p2/deep/__init__.py",
            "file:///sdcard/p3/other/__init__.py",
        )
        assertEquals("p1/deep/__init__.py", LspFeatures.refLabel(uris[0], uris))
        assertEquals("p2/deep/__init__.py", LspFeatures.refLabel(uris[1], uris))
        assertEquals("other/__init__.py", LspFeatures.refLabel(uris[2], uris))
    }

    /** One location is its own population, so it needs no directory to be unambiguous. */
    @Test
    fun aSingleAnswerKeepsTheBareFileName() {
        val uris = listOf("file:///sdcard/Documents/kpproj/app.py")
        assertEquals("app.py", LspFeatures.refLabel(uris[0], uris))
    }

    /** The same uri twice is not a collision a shorter name can settle, so the whole path is said rather than a guess. */
    @Test
    fun theSameFileTwiceIsNamedInFull() {
        val u = "file:///sdcard/Documents/kpproj/app.py"
        assertEquals("sdcard/Documents/kpproj/app.py", LspFeatures.refLabel(u, listOf(u, u)))
    }

    /** The uri scheme is not a path segment: the full-path fallback does not read "file:/sdcard/...". */
    @Test
    fun theSchemeIsNotPartOfTheName() {
        val u = "file:///sdcard/app.py"
        assertEquals("sdcard/app.py", LspFeatures.refLabel(u, listOf(u, u)))
    }
}

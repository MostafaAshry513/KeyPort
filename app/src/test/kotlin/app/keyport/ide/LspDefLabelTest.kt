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

    /**
     * The same file at two positions is ONE file. A server answers a definition with the same uri twice when it points at
     * two places in it, and that must not make its own name look shared - which is what would have happened if the
     * population were locations rather than distinct files.
     */
    @Test
    fun theSameFileTwiceIsStillTheBareFileName() {
        val u = "file:///sdcard/Documents/kpproj/app.py"
        assertEquals("app.py", LspFeatures.refLabel(u, listOf(u, u)))
    }

    /** The uri scheme is not a path segment, so a name built from the path never reads "file:/sdcard/...". */
    @Test
    fun theSchemeIsNotPartOfTheName() {
        val a = "file:///sdcard/a/app.py"
        val b = "file:///sdcard/b/app.py"
        assertEquals("a/app.py", LspFeatures.refLabel(a, listOf(a, b)))
        assertEquals("b/app.py", LspFeatures.refLabel(b, listOf(a, b)))
    }
}

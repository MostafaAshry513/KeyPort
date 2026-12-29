package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The remote LSP root remembered by folder, and the two cases that made it wrong when it lived on the document.
 */
class RemoteRootsTest {
    @Test fun twoFilesInOneFolderShareOneAnswer() {
        var calls = 0
        val roots = RemoteRoots()
        val compute: (String) -> String = { d -> calls++; d.substringBeforeLast('/', "/") }
        val a = roots.of("py", "/srv/proj/src", compute)
        val b = roots.of("py", "/srv/proj/src", compute)
        assertEquals("/srv/proj", a)
        assertEquals(a, b)
        assertEquals("one round trip for one folder", 1, calls)
    }

    /** THE DEFECT: a renamed file is in a different folder, so it must not keep the old root. */
    @Test fun aRenamedFileGetsItsNewFoldersRoot() {
        var calls = 0
        val roots = RemoteRoots()
        val compute: (String) -> String = { d -> calls++; d.substringBeforeLast('/', "/") }
        roots.of("py", "/srv/old", compute)
        val moved = roots.of("py", "/srv/new", compute)
        assertEquals("/srv", moved)
        assertEquals("the new folder was computed, not answered from the old one", 2, calls)
    }

    @Test fun differentLanguagesInOneFolderAreDifferentKeys() {
        val roots = RemoteRoots()
        val a = roots.of("py", "/srv/p", { "/srv" })
        val b = roots.of("ts", "/srv/p", { "/srv/p" })
        assertEquals("/srv", a)
        assertEquals("/srv/p", b)
        assertEquals(2, roots.size())
    }

    /** peek is what a UI thread uses: it answers only what is already known, and never runs the command. */
    @Test fun peekNeverComputes() {
        var calls = 0
        val roots = RemoteRoots()
        assertNull("nothing known yet", roots.peek("py", "/srv/p"))
        assertEquals(0, calls)
        roots.of("py", "/srv/p", { calls++; "/srv" })
        assertEquals("/srv", roots.peek("py", "/srv/p"))
        assertEquals("peek did not add a round trip", 1, calls)
    }

    // ---- the question a tab close asks: does anything still belong to this client ----

    @Test fun aDocumentInAKnownFolderBelongsToItsKey() {
        val roots = RemoteRoots()
        roots.of("py", "/srv/p/src", { "/srv/p" })
        assertEquals("py|/srv/p", roots.keyFor("py", "/srv/p/src/a.py"))
    }

    /** A folder nobody has resolved answers null - the same answer as "not mine", and never a round trip. */
    @Test fun aDocumentInAnUnknownFolderBelongsToNothing() {
        val roots = RemoteRoots()
        assertNull(roots.keyFor("py", "/srv/p/src/a.py"))
        assertNull("no path, no key", roots.keyFor("py", null))
    }

    @Test fun aFileDirectlyUnderTheRootFolderUsesThatFolder() {
        val roots = RemoteRoots()
        roots.of("py", "/srv/p", { "/srv/p" })
        assertEquals("py|/srv/p", roots.keyFor("py", "/srv/p/a.py"))
    }
}

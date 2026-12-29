package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The server listing's three answers, and the control that an absent status is not read as a failure.
 */
class RemoteListTest {
    @Test fun aGoodListingIsThePathsWithoutTheMarker() {
        val l = RemoteList.parse("/srv/p/a.kt\n/srv/p/b.kt\nKPRC=0\n")
        assertEquals(listOf("/srv/p/a.kt", "/srv/p/b.kt"), l.files)
        assertTrue(l.ok)
        assertEquals("", l.note)
    }

    /** THE CASE THE PALETTE GOT WRONG: find refused, and "0 files" was printed over a folder nobody had read. */
    @Test fun aRefusedFindIsARefusalAndNotAnEmptyFolder() {
        val l = RemoteList.parse("KPRC=1\n")
        assertFalse(l.ok)
        assertTrue("names the status: ${l.refusal}", l.refusal.contains("exited 1"))
        assertEquals(emptyList<String>(), l.files)
    }

    @Test fun theCapIsSaidOutLoud() {
        val body = (1..RemoteList.CAP).joinToString("\n") { "/srv/p/f$it" } + "\nKPRC=0\n"
        val l = RemoteList.parse(body)
        assertEquals(RemoteList.CAP, l.files.size)
        assertTrue("says the list stopped: ${l.note}", l.note.contains("first ${RemoteList.CAP}"))
    }

    /** The control: no marker is not a failure - an older server, or output that carried no status, still lists. */
    @Test fun noStatusIsNotAFailure() {
        val l = RemoteList.parse("/srv/p/a.kt\n")
        assertEquals(listOf("/srv/p/a.kt"), l.files)
        assertTrue(l.ok)
    }

    @Test fun blankLinesAreNotPaths() {
        val l = RemoteList.parse("\n/srv/p/a.kt\n\n\nKPRC=0\n")
        assertEquals(listOf("/srv/p/a.kt"), l.files)
    }

    @Test fun theCommandCarriesTheStatusAndTheCap() {
        val c = RemoteList.command("'/srv/p'")
        assertTrue(c, c.contains("find '/srv/p'"))
        assertTrue(c, c.contains("KPRC=\$rc"))
        assertTrue(c, c.contains("head ${RemoteList.CAP}"))
    }
}

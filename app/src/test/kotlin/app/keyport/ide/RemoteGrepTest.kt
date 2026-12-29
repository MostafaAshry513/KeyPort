package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The server search's three answers, and the control that "no match" is not a failure.
 *
 * grep exits 1 when it selected nothing and 2 when it could not run, so a parser that treats a non-zero status as an error
 * would turn every empty search into a red sentence - and a parser that treats everything as empty is what the palette did
 * before. Both directions are pinned here.
 */
class RemoteGrepTest {
    @Test fun matchesAreParsedIntoHits() {
        val l = RemoteGrep.parse("/srv/p/a.kt:12:  val x = 1\n/srv/p/b.kt:3:fun f() {}\nKPRC=0\n")
        assertEquals(2, l.hits.size)
        assertEquals(RemoteGrep.Hit("/srv/p/a.kt", 12, "  val x = 1"), l.hits[0])
        assertEquals(RemoteGrep.Hit("/srv/p/b.kt", 3, "fun f() {}"), l.hits[1])
        assertTrue(l.ok)
        assertEquals("", l.note)
    }

    /** THE CONTROL: exit 1 is grep's "no lines selected" - an answer, not a refusal. */
    @Test fun anEmptySearchIsAnAnswerNotAFailure() {
        val l = RemoteGrep.parse("KPRC=1\n")
        assertEquals(emptyList<RemoteGrep.Hit>(), l.hits)
        assertTrue("exit 1 must not refuse: ${l.refusal}", l.ok)
    }

    @Test fun aGrepThatCouldNotRunIsARefusal() {
        val l = RemoteGrep.parse("KPRC=2\n")
        assertFalse(l.ok)
        assertTrue("names the status: ${l.refusal}", l.refusal.contains("exited 2"))
        assertEquals(emptyList<RemoteGrep.Hit>(), l.hits)
    }

    @Test fun theCapIsSaidOutLoud() {
        val body = (1..RemoteGrep.CAP).joinToString("\n") { "/srv/p/f$it:1:x" } + "\nKPRC=0\n"
        val l = RemoteGrep.parse(body)
        assertEquals(RemoteGrep.CAP, l.hits.size)
        assertTrue("says it stopped: ${l.note}", l.note.contains("first ${RemoteGrep.CAP}"))
    }

    /** A line that is not a hit is named, not dropped in silence. */
    @Test fun aLineThatIsNotAMatchIsNamed() {
        val l = RemoteGrep.parse("Binary file /srv/p/x.bin matches\n/srv/p/a.kt:1:x\nKPRC=0\n")
        assertEquals(1, l.hits.size)
        assertTrue("names what it could not read: ${l.note}", l.note.contains("Binary file /srv/p/x.bin matches"))
    }

    /**
     * THE THREE ANSWERS ARE THREE DIFFERENT SENTENCES.
     *
     * Found-nothing, never-ran and failed are three states, and the defect this pins is that two of them printed the same
     * words: an empty body with no status fell through to "No results", so a search that never ran was indistinguishable
     * from a search that found nothing. A test per state would pass on a build where all three say "No results", so the
     * assertion here is that the sentences DIFFER - which is the property, not a wording.
     */
    @Test fun theThreeAnswersAreThreeSentences() {
        val foundNothing = RemoteGrep.parse("KPRC=1\n")
        val neverRan = RemoteGrep.parse("")
        val failed = RemoteGrep.parse("KPRC=2\n")
        val sentences = listOf(
            if (foundNothing.ok) "No results" else foundNothing.refusal,
            if (neverRan.ok) "No results" else neverRan.refusal,
            if (failed.ok) "No results" else failed.refusal,
        )
        assertEquals("the three states must not share a sentence: $sentences", 3, sentences.toSet().size)
        assertTrue("names the absence: ${neverRan.refusal}", neverRan.refusal.contains("did not answer"))
        assertTrue("names the status: ${failed.refusal}", failed.refusal.contains("exited 2"))
        assertTrue("no hits claimed: ${neverRan.hits}", neverRan.hits.isEmpty())
    }

    /** No marker at all is not a refusal: an older server, or output with no status, still lists what came back. */
    @Test fun noStatusIsNotARefusal() {
        val l = RemoteGrep.parse("/srv/p/a.kt:1:x\n")
        assertEquals(1, l.hits.size)
        assertTrue(l.ok)
    }

    @Test fun theCommandCarriesTheStatusAndTheCap() {
        val c = RemoteGrep.command("'/srv/p'", "'needle'", "-F", caseSensitive = false)
        assertTrue(c, c.contains("grep -rIn -F -i "))
        assertTrue(c, c.contains("-- 'needle' '/srv/p'"))
        assertTrue(c, c.contains("head ${RemoteGrep.CAP}"))
        assertTrue(c, c.contains("KPRC=\$rc"))
    }
}

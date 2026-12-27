package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * THE SEARCH, ON A MODEL THAT IS NOT ON SCREEN.
 *
 * The fixture is the shape that goes wrong: two matches in one paragraph, a match inside a code block, a match in a
 * table cell, and a match in an item the pane would never have composed at the same time as the first. A test that only
 * searched what a LazyColumn had drawn would pass on a search that never looked past the fold.
 */
class MdFindTest {

    private fun p(vararg parts: String) = MdItem.Para(parts.map { MdPiece(it) })
    private fun code(s: String) = MdItem.Code(s, opensBlock = true, closesBlock = true)

    private val doc = listOf(
        p("alpha beta alpha"),
        MdItem.Rule(),
        p("nothing here"),
        code("val alpha = 1"),
        MdItem.TableRow(listOf(listOf(MdPiece("alpha")), listOf(MdPiece("2"))), header = false),
        MdItem.Image(MdImageTarget.Local("/x.png"), "an alpha picture"),
        p("ALPHA in capitals"),
    )

    @Test fun everyOccurrenceIsAHitIncludingSeveralInOneItem() {
        val hits = MdFind.findAll(doc, "alpha")
        assertEquals("1+1+1+1+1+1", "6", hits.size.toString())
        assertEquals("the first paragraph contributes two", listOf(0, 11), hits.filter { it.item == 0 }.map { it.start })
        assertEquals("each hit ends where the word ends", 5, hits[0].end - hits[0].start)
    }

    @Test fun codeTablesAndAltTextAreSearchedToo() {
        val hits = MdFind.findAll(doc, "alpha")
        assertEquals("the code block", 1, hits.count { it.item == 3 })
        assertEquals("the table cell", 1, hits.count { it.item == 4 })
        assertEquals("the image alt", 1, hits.count { it.item == 5 })
    }

    @Test fun theSearchIsCaseInsensitiveInBothDirections() {
        assertEquals(6, MdFind.findAll(doc, "alpha").size)
        assertEquals(6, MdFind.findAll(doc, "ALPHA").size)
        assertEquals(6, MdFind.findAll(doc, "AlPhA").size)
    }

    @Test fun anEmptyQueryMatchesNothingRatherThanEverything() {
        assertEquals(emptyList<MdFind.Hit>(), MdFind.findAll(doc, ""))
        assertEquals(emptyList<MdFind.Hit>(), MdFind.findAll(doc, "   "))
        assertEquals(emptyList<MdFind.Hit>(), MdFind.findAll(doc, "zzz"))
    }

    @Test fun nextWalksForwardAndWrapsToTheTop() {
        val hits = MdFind.findAll(doc, "alpha")
        assertEquals(hits[0], MdFind.next(hits, null))
        assertEquals(hits[1], MdFind.next(hits, hits[0]))
        assertEquals("the last one wraps to the first", hits[0], MdFind.next(hits, hits.last()))
    }

    @Test fun previousWalksBackAndWrapsToTheEnd() {
        val hits = MdFind.findAll(doc, "alpha")
        assertEquals("nothing current starts at the last", hits.last(), MdFind.previous(hits, null))
        assertEquals(hits[0], MdFind.previous(hits, hits[1]))
        assertEquals("the first wraps to the last", hits.last(), MdFind.previous(hits, hits[0]))
    }

    @Test fun aCurrentHitThatIsNotInTheListStillMoves() {
        // The document changed under the search (an edit, a re-parse): the old hit is not one of the new ones.
        val hits = MdFind.findAll(doc, "alpha")
        val stale = MdFind.Hit(99, 0, 5)
        assertEquals(hits[0], MdFind.next(hits, stale))
        assertEquals(hits.last(), MdFind.previous(hits, stale))
    }

    @Test fun theStatusSaysWhichMatchOfHowMany() {
        val hits = MdFind.findAll(doc, "alpha")
        assertEquals("6 matches", MdFind.status(hits, null))
        assertEquals("1 of 6", MdFind.status(hits, hits[0]))
        assertEquals("6 of 6", MdFind.status(hits, hits.last()))
        assertEquals("no matches", MdFind.status(emptyList(), null))
    }

    @Test fun nothingToMoveToIsNullAndNotAnIndex() {
        assertNull(MdFind.next(emptyList(), null))
        assertNull(MdFind.previous(emptyList(), null))
    }
}

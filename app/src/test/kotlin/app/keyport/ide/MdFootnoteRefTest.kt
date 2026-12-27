package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A FOOTNOTE REFERENCE FINDS ITS NOTE.
 *
 * `see[^a]` is parsed as a link to `#fn-1`, and the pane treated every fragment as a heading anchor - so tapping a
 * reference answered "no heading in this document matches #fn-1" and left the reader to hunt for a note the document
 * itself had printed.
 *
 * Two things were missing, and both are named rather than worked around: nothing said the notes list is the parser's
 * own (MdBlock.ListBlock.footnotes), and a note has no line because it is printed where it is read - so the reference
 * cannot find it by line and finds it by number instead.
 */
class MdFootnoteRefTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    @Test fun aReferenceFindsTheNoteItNames() {
        val items = items("see[^a]\n\n[^a]: the note\n")
        val at = MdAnchors.find(items, "#fn-1")
        assertTrue("the reference resolved to nothing: $items", at >= 0)
        assertEquals("it lands on the note itself", 1, items[at].footnote)
        assertEquals("and the note has no line of its own", -1, items[at].line)
    }

    @Test fun aReferenceToANoteTheDocumentDoesNotHaveIsStillNothing() {
        val items = items("see[^a]\n\n[^a]: the note\n")
        assertEquals("a second note does not exist", -1, MdAnchors.find(items, "#fn-2"))
        assertEquals("and neither does a note with no number", -1, MdAnchors.find(items, "#fn-x"))
    }

    @Test fun aHeadingAnchorStillResolves() {
        val items = items("# First part\n\ntext\n")
        assertEquals(0, MdAnchors.find(items, "#first-part"))
    }

    @Test fun aFragmentThatNamesNoHeadingIsStillMinusOne() {
        assertEquals(-1, MdAnchors.find(items("# First part\n"), "#no-such-part"))
    }

    @Test fun theNotesListIsNotDrawnAsAListTheAuthorWrote() {
        // the flag is what lets the pane know these rows are notes: without it they are an ordinary ordered list
        val blocks = Markdown.parse("see[^a]\n\n[^a]: the note\n")
        val notes = blocks.filterIsInstance<MdBlock.ListBlock>().single()
        assertTrue("the appended list is not marked as notes", notes.footnotes)
        assertEquals(1, notes.items.size)
    }

    @Test fun anOrdinaryOrderedListIsNotMarkedAsNotes() {
        val list = Markdown.parse("1. one\n2. two\n").filterIsInstance<MdBlock.ListBlock>().single()
        assertTrue("an author's list was marked as notes", !list.footnotes)
        assertEquals("and none of its items claims a note number", -1, MdFlatten.display(listOf(list), null)[0].footnote)
    }
}

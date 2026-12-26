package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Renaming a heading: the text, the links that named it, and the rename it refuses because it would break somebody else's
 * links.
 */
class MdHeadingRenameTest {

    @Test fun theHeadingChangesAndTheLinksToItFollow() {
        val src = "# T\n\n<!-- toc -->\n- [First part](#first-part)\n<!-- /toc -->\n\n## First part\n\nsee [the first part](#first-part)\n"
        val line = src.split('\n').indexOf("## First part")
        val r = MdHeadingRename.rename(src, line, "Getting started")
        assertTrue(r.changed)
        assertTrue("the heading: ${r.text}", r.text.contains("## Getting started"))
        // THE FRAGMENT IS REWRITTEN AND THE LINK TEXT IS NOT: the text is the author's prose ("the first part"), and a
        // rename that rewrote it would be editing sentences nobody asked it to edit. The contents list's own text is
        // refreshed by running Insert Table of Contents again.
        assertTrue("the contents link keeps its text and gains the new fragment: ${r.text}", r.text.contains("- [First part](#getting-started)"))
        assertTrue("the body link: ${r.text}", r.text.contains("[the first part](#getting-started)"))
        assertEquals(2, r.linksRewritten)
    }

    @Test fun aRenameWithNoLinksStillRenamesTheHeading() {
        val r = MdHeadingRename.rename("# T\n\n## Old\n\nbody\n", 2, "New")
        assertTrue(r.text.contains("## New"))
        assertEquals(0, r.linksRewritten)
        assertEquals("renamed", r.reason)
    }

    @Test fun aRenameThatWouldRenumberAnotherHeadingIsRefused() {
        // Renaming the FIRST "Notes" to "Other" gives [Other, Other], whose anchors are #other and #other-1: the heading
        // that was already called Other moves to #other-1, and every link to it breaks - links this function would never
        // have touched, because they never named the heading being renamed.
        val src = "## Notes\n\ntext\n\n## Other\n\nsee [other](#other)\n"
        val line = src.split('\n').indexOf("## Notes")
        val r = MdHeadingRename.rename(src, line, "Other")
        assertFalse(r.changed)
        assertEquals(src, r.text)
        assertTrue("the reason names the count: ${r.reason}", r.reason.contains("renumber 1 other heading"))
    }

    @Test fun aLineThatIsNotAHeadingIsRefused() {
        val r = MdHeadingRename.rename("# T\n\njust a paragraph\n", 2, "X")
        assertFalse(r.changed)
        assertTrue(r.reason.contains("not an ATX heading"))
    }

    @Test fun theSameTextIsNotAChange() {
        val src = "## Same\n"
        val r = MdHeadingRename.rename(src, 0, "Same")
        assertFalse(r.changed)
        assertEquals("the heading already reads that", r.reason)
    }

    @Test fun anEmptyNameIsRefused() {
        val r = MdHeadingRename.rename("## A\n", 0, "   ")
        assertFalse(r.changed)
        assertTrue(r.reason.contains("empty"))
    }

    @Test fun theHashesOfTheLevelAreKept() {
        val r = MdHeadingRename.rename("### Deep\n", 0, "Deeper")
        assertTrue("the level is the author's: ${r.text}", r.text.startsWith("### Deeper"))
    }

    @Test fun aLineOutsideTheDocumentIsRefused() {
        val r = MdHeadingRename.rename("# T\n", 9, "X")
        assertFalse(r.changed)
        assertTrue(r.reason.contains("not on a line"))
    }
}

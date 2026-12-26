package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The table of contents: its links, its anchors, where the block goes, and the three states it refuses in.
 *
 * THE ANCHOR CASES ARE THE POINT. A contents list whose anchors are computed a second way looks right in the source and is
 * a list of dead links in the preview, so the anchors here are asserted against MdAnchors itself and one case repeats a
 * heading so the disambiguation is exercised rather than assumed.
 */
class MdTocTest {

    @Test fun twoHeadingsGetAListWithThePreviewsAnchors() {
        val src = "# Title\n\n## First part\n\ntext\n\n## Second part\n"
        val r = MdToc.build(src)
        assertTrue(r.changed)
        assertTrue(r.text.contains("- [Title](#title)\n  - [First part](#first-part)\n  - [Second part](#second-part)\n"))
        assertEquals(3, r.entries)
    }

    @Test fun theBlockGoesAfterTheTitleRatherThanAtTheVeryTop() {
        val src = "# Title\n\nbody\n"
        val r = MdToc.build("# Title\n\n## A\n\n## B\n")
        assertTrue("the title stays first: ${r.text}", r.text.startsWith("# Title\n\n<!-- toc -->"))
        // a document that opens with ## has no title to sit under, so the block goes to the top
        assertTrue(MdToc.build("## A\n\n## B\n").text.startsWith("<!-- toc -->"))
    }

    @Test fun aRepeatedHeadingIsDisambiguatedTheWayThePreviewNumbersIt() {
        val src = "## Notes\n\ntext\n\n## Notes\n\nmore\n"
        val r = MdToc.build(src)
        assertTrue("both notes are linked, the second with the -1 suffix: ${r.text}", r.text.contains("- [Notes](#notes)\n- [Notes](#notes-1)\n"))
    }

    @Test fun theAnchorsAreThePreviewsOwnFunctionNotASecondRule() {
        val texts = listOf("Notes", "Notes", "Authentication & Authorization", "🔨 Utilities")
        assertEquals(listOf("notes", "notes-1", "authentication--authorization", "-utilities"), MdAnchors.anchors(texts))
        // and for a single heading it is exactly slug(), which is what the preview resolves against
        for (t in texts) assertEquals(MdAnchors.slug(t), MdAnchors.anchors(listOf(t)).single())
    }

    @Test fun nestingIsTwoSpacesPerLevelBelowTheShallowestHeading() {
        val r = MdToc.build("## A\n\n### B\n\n#### C\n")
        assertTrue(r.text.contains("- [A](#a)\n  - [B](#b)\n    - [C](#c)\n"))
    }

    @Test fun aSecondRunUpdatesTheBlockInsteadOfAddingASecondOne() {
        val once = MdToc.build("# T\n\n## A\n\n## B\n").text
        val again = MdToc.build(once + "\n## C\n")
        assertEquals("one opening marker only: ${again.text}", 1, Regex(Regex.escape("<!-- toc -->")).findAll(again.text).count())
        assertTrue("the new heading is in it: ${again.text}", again.text.contains("- [C](#c)"))
        assertEquals("already up to date", MdToc.build(again.text).reason)
    }

    @Test fun oneHeadingIsNotAContentsList() {
        val r = MdToc.build("# Only\n\nbody\n")
        assertFalse(r.changed)
        assertTrue(r.reason.contains("at least two"))
    }

    @Test fun anUnbalancedMarkerIsRefusedRatherThanEatingTheDocument() {
        val src = "<!-- toc -->\n- [A](#a)\n\n## A\n\n## B\n"
        val r = MdToc.build(src)
        assertFalse(r.changed)
        assertEquals(src, r.text)
        assertTrue(r.reason.contains("one table-of-contents marker"))
    }

    @Test fun bracketsInAHeadingAreEscapedInTheLinkText() {
        val r = MdToc.build("## a [b] c\n\n## d\n")
        assertTrue("the text cannot end the link early: ${r.text}", r.text.contains("- [a \\[b\\] c](#a-b-c)"))
    }

    @Test fun aSetextTitleIsWhereTheBlockGoes() {
        val r = MdToc.build("Title\n=====\n\n## A\n\n## B\n")
        assertTrue("after the setext title: ${r.text}", r.text.startsWith("Title\n=====\n\n<!-- toc -->"))
    }
}

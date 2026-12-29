package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The links an exported file cannot keep.
 *
 * Driven through [MdHtml.document] so the tags under test are the ones the exporter really writes. The pass checks and
 * does not rewrite, so every assertion here is about what the reader is TOLD and about the HTML coming back untouched.
 */
class MdExportLinksTest {

    @Test fun aLinkThatResolvesProducesNoNote() {
        val html = MdHtml.document("[other](notes.md)\n").html
        val r = MdExportLinks.check(html) { ref -> ref == "notes.md" }
        assertEquals(1, r.checked)
        assertTrue(r.broken.isEmpty())
        assertTrue(r.notes.isEmpty())
        assertEquals("the HTML must come back untouched", html, r.html)
    }

    @Test fun aLinkThatDoesNotResolveIsNamedInTheNote() {
        val html = MdHtml.document("see [the other file](notes.md)\n").html
        val r = MdExportLinks.check(html) { false }
        assertEquals(listOf("notes.md"), r.broken)
        assertEquals(1, r.notes.size)
        assertTrue(r.notes[0].contains("notes.md"))
        assertTrue("the singular must be singular, not \"1 links\"", r.notes[0].contains("1 link points at"))
    }

    @Test fun referencesThatStandAloneAreNeverAsked() {
        val html = MdHtml.document(
            "[a](https://example.com/x) [b](#section) [c](mailto:x@example.com) [d](tel:+201234)\n"
        ).html
        var asked = 0
        val r = MdExportLinks.check(html) { asked++; true }
        assertEquals(0, asked)
        assertEquals(0, r.checked)
        assertTrue(r.notes.isEmpty())
    }

    @Test fun anImageSourceIsNotALink() {
        val html = MdHtml.document("![a](assets/a.png)\n\n[b](notes.md)\n").html
        val asked = ArrayList<String>()
        MdExportLinks.check(html) { ref -> asked.add(ref); true }
        assertEquals(listOf("notes.md"), asked)
    }

    @Test fun anEscapedReferenceIsAskedAboutAsTheDocumentWroteIt() {
        val html = MdHtml.document("[x](a&b.md)\n").html
        var seen: String? = null
        MdExportLinks.check(html) { ref -> seen = ref; true }
        assertEquals("a&b.md", seen)
    }

    @Test fun theNoteNamesFiveAndCountsTheRest() {
        val doc = (1..7).joinToString("\n") { "[l$it](f$it.md)" } + "\n"
        val html = MdHtml.document(doc).html
        val r = MdExportLinks.check(html) { false }
        assertEquals(7, r.broken.size)
        assertEquals(1, r.notes.size)
        assertTrue(r.notes[0].contains("7 links"))
        assertTrue(r.notes[0].contains("f1.md"))
        assertTrue(r.notes[0].contains("and 2 more"))
        assertFalse(r.notes[0].contains("f7.md"))
    }

    @Test fun theWholeFileIsStillByteForByteTheExporter() {
        val html = MdHtml.document("# Doc\n\n[a](a.md) and [b](b.md)\n").html
        val r = MdExportLinks.check(html) { it == "a.md" }
        assertEquals(html, r.html)
        assertEquals(listOf("b.md"), r.broken)
    }
    @Test fun aFragmentWithNoTargetInTheFileIsDangling() {
        // The footnote defect, as a check rather than as a test of one document: the reference is written and the anchor
        // never is, so the link looks perfect and lands on nothing.
        val html = MdHtml.document("see [the notes](#the-notes)\n").html
        val r = MdExportLinks.check(html) { true }
        assertEquals(listOf("#the-notes"), r.dangling)
        assertEquals(1, r.danglingNotes.size)
        assertTrue(r.danglingNotes[0].contains("#the-notes"))
        assertTrue("a fragment is not a missing file", r.notes.isEmpty())
    }

    @Test fun aFootnoteReferenceResolvesInsideTheFile() {
        val html = MdHtml.document("text[^1]\n\n[^1]: the note\n").html
        val r = MdExportLinks.check(html) { true }
        assertTrue("the export writes the anchor the reference names", r.dangling.isEmpty())
        assertTrue(r.danglingNotes.isEmpty())
    }

}

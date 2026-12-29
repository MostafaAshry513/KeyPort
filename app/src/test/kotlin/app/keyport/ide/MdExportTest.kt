package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The export's two decisions before anything is written: the file's name, and whether the relative targets make its
 * location a question - plus the sentence the reader gets when they answer no.
 */
class MdExportTest {

    @Test fun theHtmlTakesTheMarkdownsNameAndTheHtmlExtension() {
        assertEquals("notes.html", MdExport.htmlName("notes.md"))
        assertEquals("a.b.html", MdExport.htmlName("a.b.md"))
        assertEquals("README.html", MdExport.htmlName("README"))
        assertEquals("document.html", MdExport.htmlName(""))
        assertEquals("document.html", MdExport.htmlName(".md"))
    }

    @Test fun nothingRelativeMeansNoQuestionAndNoWarning() {
        assertNull(MdExport.besideQuestion(0, "notes.md"))
        assertEquals("", MdExport.elsewhereNote(0))
    }

    @Test fun oneRelativeTargetIsNamedInTheSingular() {
        val q = MdExport.besideQuestion(1, "notes.md")
        assertEquals("This document has 1 relative image or link. Save the HTML beside notes.md so they still resolve?", q)
        assertTrue(MdExport.elsewhereNote(1).contains("1 relative image or link"))
    }

    @Test fun severalRelativeTargetsAreCounted() {
        val q = MdExport.besideQuestion(3, "README.md") ?: ""
        assertTrue("the count is in the question: $q", q.contains("3 relative images or links"))
        assertTrue("the document it would sit beside is named: $q", q.contains("README.md"))
        assertTrue("a no is answered in the same words the question used", MdExport.elsewhereNote(3).contains("3 relative images or links"))
    }

    @Test fun theQuestionAndTheWarningCannotDriftApart() {
        // both are non-empty exactly together, which is the property the file exists to keep: a question whose answer
        // loses its warning would leave the reader believing the export carried what it did not.
        for (n in 0..4) {
            assertEquals("n=$n", MdExport.besideQuestion(n, "x.md") != null, MdExport.elsewhereNote(n).isNotEmpty())
        }
    }
    @Test fun noSizeQuestionBelowTheThreshold() {
        // Twenty screenshots at 50 KB each are 1.3 MB, which no client refuses: no question, because a question there
        // would train the reader to dismiss the one that matters.
        assertNull(MdExport.sizeQuestion(1367271, 20, "notes.md"))
    }

    @Test fun aSizeQuestionNamesTheImagesTheSizeAndTheFile() {
        val q = MdExport.sizeQuestion(6828631, 20, "notes.md")
        assertTrue(q != null)
        assertTrue(q!!.contains("20 images"))
        assertTrue(q.contains("6.5 MB"))
        assertTrue(q.contains("notes.md"))
        assertTrue(q.contains("refuse"))
    }

    @Test fun oneImageIsSingular() {
        val q = MdExport.sizeQuestion(6000000, 1, "a.md")
        assertTrue("the singular must be singular, not \"1 images\"", q!!.contains("Embedding 1 image "))
    }

}

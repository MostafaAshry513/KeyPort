package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The images inside an exported HTML file.
 *
 * Driven through [MdHtml.document] rather than through hand-written HTML wherever it can be, because the value here is
 * that the two halves fit: the exporter writes the tag and this pass rewrites it, and a test that supplies its own tag
 * proves the rewrite without proving the pair.
 *
 * THE FAILURE IS A CASE, NOT AN AFTERTHOUGHT: a document with one readable image and one that cannot be read must come
 * out with the first embedded and the second VISIBLE in the file. An export that drops it silently is the broken file
 * that looks fine, which is the whole reason this pass exists.
 */
class MdExportImagesTest {

    private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a)

    @Test fun aReadableImageGoesIntoTheFile() {
        val html = MdHtml.document("# Doc\n\n![logo](assets/logo.png)\n").html
        val r = MdExportImages.embed(html) { ref -> if (ref == "assets/logo.png") png else null }
        assertTrue(r.html.contains("src=\"data:image/png;base64,"))
        assertFalse("the path must not survive as a fetchable src", r.html.contains("src=\"assets/logo.png\""))
        assertEquals(1, r.embedded)
        assertTrue(r.missing.isEmpty())
        // The file grew by the image, and the reader is told so rather than discovering it when they attach it.
        assertEquals(1, r.notes.size)
        assertTrue(r.notes[0].contains("embedded 1 image, the file is now "))
    }

    @Test fun anImageThatCannotBeReadIsVisibleInTheFileAndNamedInTheNotes() {
        val html = MdHtml.document("# Doc\n\n![a](assets/here.png)\n\n![b](assets/gone.png)\n").html
        val r = MdExportImages.embed(html) { ref -> if (ref == "assets/here.png") png else null }
        assertEquals(1, r.embedded)
        assertEquals(listOf("assets/gone.png"), r.missing)
        assertTrue("the missing image must be visible, not dropped", r.html.contains("image not embedded: assets/gone.png"))
        assertTrue(r.html.contains("could not be read"))
        assertEquals(2, r.notes.size)
        assertTrue(r.notes[0].contains("embedded 1 image"))
        assertTrue(r.notes[1].contains("assets/gone.png"))
    }

    @Test fun anImageWithNoAltTextStillSaysItIsMissing() {
        // The dangerous case: nothing in the document describes the picture, so a dropped image leaves no trace at all.
        val html = MdHtml.document("![](assets/gone.png)\n").html
        val r = MdExportImages.embed(html) { null }
        assertEquals(listOf("assets/gone.png"), r.missing)
        assertTrue(r.html.contains("image not embedded: assets/gone.png"))
    }

    @Test fun absoluteDataAndFragmentReferencesAreLeftAlone() {
        val html = MdHtml.document(
            "![a](https://example.com/a.png)\n\n![b](data:image/gif;base64,R0lGOD)\n"
        ).html
        var asked = 0
        val r = MdExportImages.embed(html) { asked++; null }
        assertEquals("nothing to resolve, so nothing to ask", 0, asked)
        assertEquals(0, r.embedded)
        assertTrue(r.missing.isEmpty())
        assertTrue(r.html.contains("src=\"https://example.com/a.png\""))
        assertTrue(r.html.contains("src=\"data:image/gif;base64,R0lGOD\""))
    }

    @Test fun anImageTypeTheExportCannotEmbedIsReportedRatherThanMangled() {
        val html = MdHtml.document("![x](assets/notes.txt)\n").html
        val r = MdExportImages.embed(html) { ByteArray(4) }
        assertEquals(listOf("assets/notes.txt"), r.missing)
        assertTrue(r.html.contains("is not an image type this export can embed"))
        assertEquals(0, r.embedded)
    }

    @Test fun zeroBytesIsAMissingImageNotAnEmptyOne() {
        val html = MdHtml.document("![x](assets/empty.png)\n").html
        val r = MdExportImages.embed(html) { ByteArray(0) }
        assertEquals(listOf("assets/empty.png"), r.missing)
        assertTrue(r.html.contains("could not be read"))
    }

    @Test fun altAndTitleSurviveTheRewrite() {
        val html = MdHtml.document("![the logo](assets/logo.png \"a title\")\n").html
        val r = MdExportImages.embed(html) { png }
        assertTrue(r.html.contains("alt=\"the logo\""))
        assertTrue(r.html.contains("title=\"a title\""))
    }

    @Test fun aReferenceWithEscapedCharactersIsReadAsTheDocumentWroteIt() {
        val html = MdHtml.document("![x](assets/a&b.png)\n").html
        var seen: String? = null
        MdExportImages.embed(html) { ref -> seen = ref; png }
        assertEquals("assets/a&b.png", seen)
    }

    @Test fun base64MatchesTheKnownVectors() {
        assertEquals("", MdExportImages.base64(ByteArray(0)))
        assertEquals("Zg==", MdExportImages.base64("f".toByteArray()))
        assertEquals("Zm8=", MdExportImages.base64("fo".toByteArray()))
        assertEquals("Zm9v", MdExportImages.base64("foo".toByteArray()))
        assertEquals("Zm9vYg==", MdExportImages.base64("foob".toByteArray()))
        assertEquals("Zm9vYmE=", MdExportImages.base64("fooba".toByteArray()))
        assertEquals("Zm9vYmFy", MdExportImages.base64("foobar".toByteArray()))
    }

    @Test fun theWholeFileStillHasNoExternalFetchWhenEveryImageIsEmbedded() {
        val html = MdHtml.document("# Doc\n\n![a](a.png)\n\n![b](b.jpg)\n").html
        val r = MdExportImages.embed(html) { png }
        assertEquals(2, r.embedded)
        assertFalse(r.html.contains("src=\"a.png\""))
        assertFalse(r.html.contains("src=\"b.jpg\""))
    }
    @Test fun aFileTooBigToSendSaysSo() {
        // Measured shape: twenty images at 250 KB each come to 6.5 MB, which several mail clients refuse.
        val src = buildString { for (i in 1..20) append("![p" + i + "](img/p" + i + ".jpg)\n\n") }
        val html = MdHtml.document(src).html
        val r = MdExportImages.embed(html) { ByteArray(250 * 1024) }
        assertEquals(20, r.embedded)
        assertEquals(2, r.notes.size)
        assertTrue(r.notes[1].contains("may be refused as a mail attachment"))
    }

    @Test fun aFileSmallEnoughToSendDoesNotNag() {
        // Twenty 50 KB screenshots are 1.3 MB, which no client refuses: a warning there would be noise.
        val src = buildString { for (i in 1..20) append("![p" + i + "](img/p" + i + ".png)\n\n") }
        val html = MdHtml.document(src).html
        val r = MdExportImages.embed(html) { ByteArray(50 * 1024) }
        assertEquals(1, r.notes.size)
        assertFalse(r.notes[0].contains("may be refused"))
    }

}

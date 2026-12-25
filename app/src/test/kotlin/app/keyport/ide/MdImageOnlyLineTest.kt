package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * An image is drawn as its own item, so a paragraph that holds nothing but an image must not also be drawn as an
 * (empty) paragraph above it: the reader sees that as a stray gap. The pane is a lazy list, so an empty item is a
 * real row of padding, not a no-op.
 */
class MdImageOnlyLineTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    @Test
    fun anImageOnItsOwnLineIsOneItem() {
        val got = items("![alt text](pic.png)\n")
        assertEquals("one item, the image itself", listOf("Image"), got.map { it::class.simpleName })
        assertEquals("alt text", MdFind.plain(got.single()))
    }

    @Test
    fun twoImagesOnOneLineAreTwoItems() {
        val got = items("![a](one.png) ![b](two.png)\n")
        assertEquals(listOf("Image", "Image"), got.map { it::class.simpleName })
    }

    @Test
    fun textBesideAnImageKeepsItsParagraph() {
        val got = items("see ![alt](pic.png) here\n")
        assertEquals(listOf("Para", "Image"), got.map { it::class.simpleName })
        assertEquals("see  here", MdFind.plain(got.first()))
    }

    @Test
    fun anEmptyParagraphWithNoImageIsStillDrawn() {
        // the guard is about images only: a paragraph with real text is drawn exactly as before
        val got = items("plain words\n")
        assertEquals(listOf("Para"), got.map { it::class.simpleName })
    }
}

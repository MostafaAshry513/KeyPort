package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A markdown image becomes its own display item with a resolved target, instead of the literal text
 * "[image: alt]" that the pane used to draw where the picture should be.
 */
class MdImageItemTest {

    private fun items(src: String, docPath: String? = "/sdcard/proj/docs/README.md") =
        MdFlatten.display(Markdown.parse(src), docPath)

    private fun images(src: String, docPath: String? = "/sdcard/proj/docs/README.md") =
        items(src, docPath).filterIsInstance<MdItem.Image>()

    @Test fun anImageIsItsOwnItemWithAResolvedTarget() {
        val im = images("![shot](shot.png)")
        assertEquals(1, im.size)
        assertEquals(MdImageTarget.Local("/sdcard/proj/docs/shot.png"), im[0].target)
        assertEquals("shot", im[0].alt)
    }

    @Test fun theParagraphNoLongerCarriesThePlaceholderText() {
        val all = items("before ![shot](shot.png) after")
        val text = all.filterIsInstance<MdItem.Para>().flatMap { it.pieces }.joinToString("") { it.text }
        assertTrue("the paragraph text: $text", !text.contains("[image"))
        assertEquals("before  after", text)
    }

    @Test fun aRemoteImageIsRemoteAndAnUntitledDocumentSaysWhyItCannotResolve() {
        val r = images("![x](https://x.io/a.png)")
        assertEquals(MdImageTarget.Remote("https://x.io/a.png"), r[0].target)
        val u = images("![x](shot.png)", docPath = null)
        assertTrue("an untitled buffer cannot resolve a relative target: ${u[0].target}", u[0].target is MdImageTarget.Unsupported)
        // an absolute target still resolves with no document at all
        val a = images("![x](/sdcard/pics/a.png)", docPath = null)
        assertEquals(MdImageTarget.Local("/sdcard/pics/a.png"), a[0].target)
    }

    @Test fun anImageNestedInsideBoldOrALinkIsStillEmitted() {
        assertEquals(1, images("**[![x](a.png)](https://x.io)**").size)
        assertEquals(1, images("[![x](a.png)](https://x.io)").size)
    }

    @Test fun twoImagesInOneParagraphAreTwoItems() {
        assertEquals(2, images("![a](a.png) and ![b](b.png)").size)
    }

    @Test fun aDocumentWithNoImagesGetsNone() {
        assertEquals(0, images("# heading\n\ntext [link](https://x.io)").size)
    }
}

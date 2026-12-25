package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** A block whose only content is a picture draws the picture, not an empty row above it. */
class MdImageOnlyBlockTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)
    private fun kinds(src: String) = items(src).map { it::class.simpleName }

    @Test fun aHeadingThatIsOnlyAPictureDoesNotDrawAnEmptyHeading() {
        assertEquals(listOf("Image"), kinds("## ![logo](l.png)\n"))
    }

    @Test fun aParagraphThatIsOnlyAPictureDoesNotDrawAnEmptyParagraph() {
        assertEquals(listOf("Image"), kinds("![alt](p.png)\n"))
    }

    @Test fun aBulletThatIsOnlyAPictureDoesNotDrawAnEmptyBullet() {
        assertEquals(listOf("Image"), kinds("- ![alt](p.png)\n"))
    }

    @Test fun aTaskItemThatIsOnlyAPictureDoesNotDrawAnEmptyCheckbox() {
        assertEquals(listOf("Image"), kinds("- [ ] ![alt](p.png)\n"))
    }

    @Test fun wordsBesideAPictureKeepTheirRow() {
        assertEquals(listOf("Heading", "Image"), kinds("## Title ![logo](l.png)\n"))
        assertEquals(listOf("Para", "Image"), kinds("see ![alt](p.png) here\n"))
        assertEquals(listOf("Bullet", "Image"), kinds("- see ![alt](p.png) here\n"))
    }

    @Test fun aPictureInsideATaskItemIsDrawnToo() {
        // the same missing call: the checkbox row took the text and the item's picture was dropped entirely
        assertEquals(listOf("Checkbox", "Image"), kinds("- [x] done ![alt](p.png)\n"))
    }

    @Test fun ordinaryBlocksAreUnchanged() {
        assertEquals(listOf("Heading"), kinds("## Title\n"))
        assertEquals(listOf("Para"), kinds("plain words\n"))
        assertEquals(listOf("Bullet"), kinds("- item\n"))
        assertEquals(listOf("Checkbox"), kinds("- [x] done\n"))
    }
}

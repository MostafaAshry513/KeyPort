package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** Percent-escaped targets: the decoder, and the two resolutions that use it. */
class MdPercentPathTest {

    private val doc = "/storage/emulated/0/Documents/proj/README.md"

    @Test fun theDecoder() {
        assertEquals("my file.md", MdImages.decodePercent("my%20file.md"))
        assertEquals("100% done.md", MdImages.decodePercent("100% done.md"))
        assertEquals("a/b.md", MdImages.decodePercent("a%2Fb.md"))
        assertEquals("../x", MdImages.decodePercent("%2e%2e%2fx"))
        assertEquals("\u0627.md", MdImages.decodePercent("%D8%A7.md"))
        assertEquals("a+b.md", MdImages.decodePercent("a+b.md"))
        assertEquals("%", MdImages.decodePercent("%"))
        assertEquals("%4", MdImages.decodePercent("%4"))
        assertEquals("%zz.md", MdImages.decodePercent("%zz.md"))
        assertEquals("plain.md", MdImages.decodePercent("plain.md"))
    }

    @Test fun anImageWithASpaceInItsNameResolvesToTheRealPath() {
        val t = MdImages.resolve(doc, "img/my%20shot.png")
        assertEquals(MdImageTarget.Local("/storage/emulated/0/Documents/proj/img/my shot.png"), t)
    }

    @Test fun aLinkWithASpaceInItsNameResolvesToTheRealPath() {
        val t = MdLinks.resolve(doc, "my%20notes.md")
        assertEquals(MdLinkTarget.File("/storage/emulated/0/Documents/proj/my notes.md"), t)
    }

    @Test fun anEscapedClimbIsStillRefused() {
        val t = MdLinks.resolve(doc, "%2e%2e%2fnotes.md")
        assertEquals(MdLinkTarget.Unsupported("the link leaves this document's folder (/storage/emulated/0/Documents/notes.md)"), t)
    }

    @Test fun aRemoteTargetIsUntouched() {
        assertEquals(MdLinkTarget.Browser("https://x.io/a%20b"), MdLinks.resolve(doc, "https://x.io/a%20b"))
        assertEquals(MdImageTarget.Remote("https://x.io/a%20b.png"), MdImages.resolve(doc, "https://x.io/a%20b.png"))
    }
}

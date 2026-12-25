package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/** In-document anchors: the slug rule and finding the heading a fragment names. */
class MdAnchorsTest {

    private fun items(src: String) = MdFlatten.display(Markdown.parse(src), null)

    @Test fun theSlugRule() {
        assertEquals("hello-world", MdAnchors.slug("Hello, World!"))
        assertEquals("api-v12", MdAnchors.slug("API v1.2"))
        assertEquals("section-2", MdAnchors.slug("  Section 2  "))
        assertEquals("snake_case-name", MdAnchors.slug("snake_case name"))
        // GitHub's rule, checked against a heading shape that is everywhere in real READMEs
        assertEquals("authentication--authorization", MdAnchors.slug("Authentication & Authorization"))
        assertEquals("api--v12", MdAnchors.slug("API  v1.2"))
        assertEquals("", MdAnchors.slug("!!!"))
    }

    @Test fun aFragmentFindsItsHeading() {
        val it = items("# One\n\ntext\n\n## Section Two\n\nmore\n\n## Section 3\n")
        assertEquals(0, MdAnchors.find(it, "#one"))
        assertEquals(2, MdAnchors.find(it, "section-two"))
        assertEquals(4, MdAnchors.find(it, "#section-3"))
    }

    @Test fun caseAndPunctuationAreTheReaders() {
        val it = items("## Hello, World!\n")
        assertEquals(0, MdAnchors.find(it, "#hello-world"))
        assertEquals(0, MdAnchors.find(it, "#Hello-World"))
    }

    @Test fun anEmojiHeadingKeepsTheLeadingHyphenGitHubEmits() {
        // read off GitHub's own rendered page for microsoft/PowerToys: the h2 for "## 🔨 Utilities" carries
        // id="user-content--utilities", so the slug is "-utilities" with a leading hyphen
        assertEquals("-utilities", MdAnchors.slug("\uD83D\uDD28 Utilities"))
        val it = items("## \uD83D\uDD28 Utilities\n\n## \uD83D\uDE80 Features\n")
        assertEquals(0, MdAnchors.find(it, "#-utilities"))
        assertEquals(1, MdAnchors.find(it, "#-features"))
        // the trimmed spelling is not the anchor GitHub emits, so it must not resolve
        assertEquals(-1, MdAnchors.find(it, "#utilities"))
    }

    @Test fun aHeadingWithPunctuationBetweenSpacesKeepsBothHyphens() {
        val it = items("## Authentication & Authorization\n\ntext\n\n## Cloud Storage & File Sharing\n")
        assertEquals(0, MdAnchors.find(it, "#authentication--authorization"))
        assertEquals(2, MdAnchors.find(it, "#cloud-storage--file-sharing"))
        // the collapsed spelling is NOT what GitHub emits, so it must not match either
        assertEquals(-1, MdAnchors.find(it, "#authentication-authorization"))
    }

    @Test fun aRepeatedHeadingGetsANumberLikeGitHub() {
        val it = items("## Notes\n\ntext\n\n## Notes\n\nmore\n\n## Notes\n")
        assertEquals(0, MdAnchors.find(it, "#notes"))
        assertEquals(2, MdAnchors.find(it, "#notes-1"))
        assertEquals(4, MdAnchors.find(it, "#notes-2"))
    }

    @Test fun aNumberedFragmentThatWasNeverEmittedFindsNothing() {
        val it = items("## Notes\n")
        assertEquals(-1, MdAnchors.find(it, "#notes-1"))
    }

    @Test fun anUnknownFragmentFindsNothing() {
        val it = items("# One\n")
        assertEquals(-1, MdAnchors.find(it, "#nope"))
        assertEquals(-1, MdAnchors.find(it, "#"))
    }

    @Test fun aParagraphIsNotAnAnchorTarget() {
        val it = items("# One\n\nsection two\n")
        assertEquals(-1, MdAnchors.find(it, "#section-two"))
    }
}

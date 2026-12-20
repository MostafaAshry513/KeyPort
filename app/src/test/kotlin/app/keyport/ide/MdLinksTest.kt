package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * What a tap on a markdown link does. The rules are the resolver's, not the pane's, so they are tested here
 * with no device: a browser url, a sibling document in the same tree (through the SAME resolver the image path
 * uses), a fragment that stays in the document, and a target that cannot be opened saying why.
 */
class MdLinksTest {

    private val treeDoc = "content://com.android.externalstorage.documents/tree/primary%3ADocuments%2Fkpproj/document/primary%3ADocuments%2Fkpproj%2Fnotes.md"
    private val tree = "content://com.android.externalstorage.documents/tree/primary%3ADocuments%2Fkpproj/document/"

    @Test fun aWebLinkOpensInTheBrowser() {
        assertEquals(MdLinkTarget.Browser("https://x.io/a"), MdLinks.resolve("/sdcard/p/notes.md", "https://x.io/a"))
        assertEquals(MdLinkTarget.Browser("http://x.io/a"), MdLinks.resolve(null, "http://x.io/a"))
        assertEquals(MdLinkTarget.Browser("mailto:a@b.c"), MdLinks.resolve(null, "mailto:a@b.c"))
    }

    @Test fun aSiblingLinkInATreeIsADocumentLikeAnImageIs() {
        // the same rule the image resolver follows, because it IS the image resolver
        assertEquals(MdLinkTarget.Document(tree + "primary%3ADocuments%2Fkpproj%2Fother.md"),
            MdLinks.resolve(treeDoc, "other.md"))
        assertEquals(MdLinkTarget.Document(tree + "primary%3ADocuments%2Fkpproj%2Fsub%2Fother.md"),
            MdLinks.resolve(treeDoc, "sub/other.md"))
    }

    @Test fun aRelativeLinkOnAFilesystemIsAFile() {
        assertEquals(MdLinkTarget.File("/sdcard/p/other.md"), MdLinks.resolve("/sdcard/p/notes.md", "other.md"))
        assertEquals(MdLinkTarget.File("/sdcard/p/sub/other.md"), MdLinks.resolve("/sdcard/p/notes.md", "sub/other.md"))
    }

    @Test fun anAnchorStaysInTheDocumentAndABareHashDoesNot() {
        assertEquals(MdLinkTarget.Anchor("section-2"), MdLinks.resolve("/sdcard/p/notes.md", "#section-2"))
        assertTrue(MdLinks.resolve("/sdcard/p/notes.md", "#") is MdLinkTarget.Unsupported)
    }

    @Test fun aLinkThatCannotBeOpenedSaysWhy() {
        assertTrue(MdLinks.resolve("/sdcard/p/notes.md", "") is MdLinkTarget.Unsupported)
        assertTrue("ftp is not opened", MdLinks.resolve("/sdcard/p/notes.md", "ftp://x.io/a") is MdLinkTarget.Unsupported)
        // leaving the document's folder is named, as it is for images
        val out = MdLinks.resolve("/sdcard/p/notes.md", "../../etc/passwd")
        assertTrue("got $out", out is MdLinkTarget.Unsupported)
        assertTrue((out as MdLinkTarget.Unsupported).why.contains("leaves"))
    }

    @Test fun aFullContentUriIsOpenedAsItStands() {
        assertEquals(MdLinkTarget.Document("content://media/external/images/media/42"),
            MdLinks.resolve(treeDoc, "content://media/external/images/media/42"))
    }
}

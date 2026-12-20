package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The markdown image resolver. What matters here is that a relative target is relative to the DOCUMENT and
 * not to wherever the app happens to be, that climbing out of the document's folder is its own answer, and
 * that a target the preview cannot load says why instead of being drawn as a broken image.
 */
class MdImagesTest {

    @Test fun aRelativeTargetIsRelativeToTheDocument() {
        assertEquals(MdImageTarget.Local("/sdcard/proj/docs/shot.png"),
            MdImages.resolve("/sdcard/proj/docs/README.md", "shot.png"))
        assertEquals(MdImageTarget.Local("/sdcard/proj/docs/img/shot.png"),
            MdImages.resolve("/sdcard/proj/docs/README.md", "img/shot.png"))
        // . and .. inside the document's own folder are resolved, not refused
        assertEquals(MdImageTarget.Local("/sdcard/proj/docs/shot.png"),
            MdImages.resolve("/sdcard/proj/docs/README.md", "./img/../shot.png"))
    }

    @Test fun anAbsolutePathIsTakenAsItStands() {
        assertEquals(MdImageTarget.Local("/sdcard/pics/a.png"), MdImages.resolve("/sdcard/proj/README.md", "/sdcard/pics/a.png"))
        assertEquals(MdImageTarget.Local("/sdcard/pics/a.png"), MdImages.resolve(null, "/sdcard/pics/a.png"))
    }

    @Test fun climbingOutOfTheDocumentFolderIsItsOwnAnswer() {
        assertEquals(MdImageTarget.OutsideDocument("/sdcard/proj/secret.png"),
            MdImages.resolve("/sdcard/proj/docs/README.md", "../secret.png"))
    }

    @Test fun aUrlIsRemoteAndOtherSchemesSayWhy() {
        assertEquals(MdImageTarget.Remote("https://x.io/a.png"), MdImages.resolve("/sdcard/a.md", "https://x.io/a.png"))
        assertEquals(MdImageTarget.Remote("http://x.io/a.png"), MdImages.resolve("/sdcard/a.md", "http://x.io/a.png"))
        val data = MdImages.resolve("/sdcard/a.md", "data:image/png;base64,AAAA")
        assertTrue2(data is MdImageTarget.Unsupported)
        val file = MdImages.resolve("/sdcard/a.md", "ftp://x.io/a.png")
        assertTrue2(file is MdImageTarget.Unsupported)
    }

    @Test fun theEmptyAndBaselssCasesAreNamedRatherThanGuessed() {
        assertTrue2(MdImages.resolve("/sdcard/a.md", "") is MdImageTarget.Unsupported)
        assertTrue2(MdImages.resolve("/sdcard/a.md", "   ") is MdImageTarget.Unsupported)
        // an untitled buffer has no folder, so a relative target cannot be resolved and says so
        assertTrue2(MdImages.resolve(null, "shot.png") is MdImageTarget.Unsupported)
        assertTrue2(MdImages.resolve("README.md", "shot.png") is MdImageTarget.Unsupported)
        // a fragment-only target names no file
        assertTrue2(MdImages.resolve("/sdcard/a.md", "#anchor") is MdImageTarget.Unsupported)
    }

    @Test fun aFragmentOrQueryIsNotPartOfAFilePath() {
        assertEquals(MdImageTarget.Local("/sdcard/proj/docs/shot.png"),
            MdImages.resolve("/sdcard/proj/docs/README.md", "shot.png#frag"))
        assertEquals(MdImageTarget.Local("/sdcard/proj/docs/shot.png"),
            MdImages.resolve("/sdcard/proj/docs/README.md", "shot.png?v=2"))
    }

    @Test fun normaliseKeepsTheRootAndDropsWhatClimbsAboveIt() {
        assertEquals("/a/b", MdImages.normalise("/a/./b"))
        assertEquals("/a", MdImages.normalise("/a/b/.."))
        assertEquals("/", MdImages.normalise("/../.."))
        assertEquals("a/b", MdImages.normalise("a//b/"))
    }

    // ---- a document opened through a Storage Access Framework tree ----
    // The uri below is the one run 50602791739 printed on screen, where the resolver appended the document
    // uri to the tree uri and produced a path with primary:Documents/kpproj twice in it.
    private val treeDoc = "content://com.android.externalstorage.documents/tree/primary%3ADocuments%2Fkpproj/document/primary%3ADocuments%2Fkpproj%2Fnotes.md"
    private val tree = "content://com.android.externalstorage.documents/tree/primary%3ADocuments%2Fkpproj/document/"

    @Test fun aSiblingInATreeIsADocumentIdNotAPath() {
        assertEquals(MdImageTarget.Content(tree + "primary%3ADocuments%2Fkpproj%2Fshot.png"),
            MdImages.resolve(treeDoc, "shot.png"))
        // a subfolder is a path operation on the id, not a string append
        assertEquals(MdImageTarget.Content(tree + "primary%3ADocuments%2Fkpproj%2Fimages%2Fshot.png"),
            MdImages.resolve(treeDoc, "images/shot.png"))
        // and .. climbs inside the id
        assertEquals(MdImageTarget.Content(tree + "primary%3ADocuments%2Fshot.png"),
            MdImages.resolve(treeDoc, "../shot.png"))
        // climbing above the id's root is still its own answer
        assertTrue2(MdImages.resolve(treeDoc, "../../../../x.png") is MdImageTarget.OutsideDocument)
    }

    @Test fun aFullContentUriIsUsedAsItStands() {
        val full = "content://media/external/images/media/42"
        assertEquals(MdImageTarget.Content(full), MdImages.resolve(treeDoc, full))
        assertEquals(MdImageTarget.Content(full), MdImages.resolve("/sdcard/a.md", full))
    }

    @Test fun theDocumentUriKeepsItsScheme() {
        // Uri.path drops scheme and authority - that is how the tree document became "/tree/primary:..."
        assertEquals(treeDoc, MdImages.documentPath(treeDoc))
        assertEquals("/sdcard/proj/notes.md", MdImages.documentPath("file:///sdcard/proj/notes.md"))
        assertEquals("/sdcard/proj/notes.md", MdImages.documentPath("/sdcard/proj/notes.md"))
        assertEquals(null, MdImages.documentPath(null))
    }

    @Test fun aDocumentUriWithNoDocumentPartSaysSo() {
        assertTrue2(MdImages.resolve("content://x/tree/primary%3Aa", "shot.png") is MdImageTarget.Unsupported)
    }

    private fun assertTrue2(cond: Boolean) = org.junit.Assert.assertTrue(cond)
}

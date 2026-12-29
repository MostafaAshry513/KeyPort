package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The file name the Problems palette prints when more than one file has problems.
 *
 * THE CASES ARE THE URI SHAPES THIS APP ACTUALLY HOLDS: an external-storage document id, an opaque provider id, a plain
 * file uri, and the volume root. The controls are the two that a "last segment" rule gets wrong - a provider that packs a
 * path into its document id, and a uri with no segment at all.
 */
class UriNameTest {
    @Test fun anExternalStorageDocumentIdGivesTheFileName() {
        assertEquals("x.kt", UriName.of("content://com.android.externalstorage.documents/document/primary:Documents/KpFlow/src/x.kt"))
    }

    @Test fun anOpaqueProviderIdStillGivesItsLastPart() {
        assertEquals("1234", UriName.of("content://com.example.provider/document/1234"))
    }

    @Test fun aPlainFileUriGivesTheFileName() {
        assertEquals("notes.md", UriName.of("file:///storage/emulated/0/Documents/notes.md"))
    }

    /** CONTROL: the packed path is unpacked, not returned whole. */
    @Test fun thePackedPathIsNotTheName() {
        assertEquals("x.kt", UriName.of("content://a/document/primary:Documents/x.kt"))
        org.junit.Assert.assertNotEquals("primary:Documents/x.kt", UriName.of("content://a/document/primary:Documents/x.kt"))
    }

    /** CONTROL: a uri that ends in a separator has no last segment, so the label falls back rather than going empty. */
    @Test fun aUriWithNoLastSegmentFallsBackToItself() {
        assertEquals("content://p/document/", UriName.of("content://p/document/"))
    }

    /** And a host with no path is named by the host: it is the last segment, which is the rule and not a fallback. */
    @Test fun aHostWithNoPathIsNamedByTheHost() {
        assertEquals("a", UriName.of("content://a"))
    }
}

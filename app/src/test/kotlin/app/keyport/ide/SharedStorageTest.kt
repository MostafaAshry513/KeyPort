package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The Python completer needs the folder a file is in, and a SAF document URI is the only place that fact lives. jedi
 * answers `import mym` from the file's directory or from the environment's sys.path, and it was being handed the tab's
 * name - "sp.py" - which has no directory at all.
 *
 * The negative cases are half the claim: a document from a provider that is not shared storage, and a relative path that
 * climbs out of the volume, must answer null rather than a guess - a wrong project root resolves imports against a tree
 * that is not on screen.
 */
class SharedStorageTest {
    private val doc = "content://com.android.externalstorage.documents/document/primary%3ADownload%2Fsp.py"
    private val tree = "content://com.android.externalstorage.documents/tree/primary%3Akpproj"

    @Test fun aDocumentOnPrimaryStorageHasItsRealPath() {
        assertEquals("/storage/emulated/0/Download/sp.py", SharedStorage.pathOf(doc))
        assertEquals("primary is /storage/emulated/0, the mapping projectFsPath already uses",
            "/storage/emulated/0/kpproj", SharedStorage.pathOf(tree))
    }

    @Test fun theFolderIsWhatTheCompleterNeeds() {
        assertEquals("/storage/emulated/0/Download", SharedStorage.folderOf(doc))
        assertEquals("/storage/emulated/0", SharedStorage.folderOf("content://com.android.externalstorage.documents/document/primary%3Asp.py"))
    }

    @Test fun theHomeVolumeIsMappedAndAnythingElseIsRefused() {
        assertEquals("/storage/emulated/0/Documents/notes.txt",
            SharedStorage.pathOf("content://com.android.externalstorage.documents/document/home%3Anotes.txt"))
        assertNull("another provider is not shared storage", SharedStorage.pathOf("content://com.google.android.apps.docs.storage/document/abc"))
        assertNull(SharedStorage.pathOf(null))
        assertNull(SharedStorage.pathOf("/sdcard/Download/sp.py"))
    }

    @Test fun theJediRootIsTheWorkspaceThenTheFilesFolderThenNothing() {
        val doc = "content://com.android.externalstorage.documents/document/primary%3ADownload%2Fproj%2Fsp.py"
        assertEquals("/sdcard/proj", SharedStorage.rootFor("/sdcard/proj", doc))
        assertEquals("/storage/emulated/0/Download/proj", SharedStorage.rootFor(null, doc))
        assertNull("no workspace and no shared-storage document: no root, and jedi is asked as it was before",
            SharedStorage.rootFor(null, "content://com.google.android.apps.docs.storage/document/abc"))
        assertNull(SharedStorage.rootFor(null, null))
    }

    @Test fun theJediPathIsTheRealOneOrTheNameItWasGiven() {
        val doc = "content://com.android.externalstorage.documents/document/primary%3ADownload%2Fproj%2Fsub%2Fsp.py"
        assertEquals("/storage/emulated/0/Download/proj/sub/sp.py", SharedStorage.pathFor(doc, "sp.py"))
        assertEquals("sp.py", SharedStorage.pathFor("content://com.google.android.apps.docs.storage/document/abc", "sp.py"))
        assertEquals("sp.py", SharedStorage.pathFor(null, "sp.py"))
    }

    @Test fun aPathThatClimbsOutOfTheVolumeIsRefused() {
        assertNull(SharedStorage.pathOf("content://com.android.externalstorage.documents/document/primary%3A..%2F..%2Fdata%2Fsecret"))
    }
}

package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The charset a tab saves with has to survive a kill. It did not: hot-exit stored the line endings but not the
 * charset, so a restored tab came back as UTF-8 and a windows-1252 file on the server was uploaded as UTF-8 with a
 * plain "Uploaded" - a silent rewrite on the remote path.
 *
 * The assertions are on HotStore.restoredEncoding, which is the whole restore decision (charset plus line ending),
 * so what is proven here is what the Doc gets after a restart: the persisted charset, not UTF-8. What is NOT
 * proven here is the Activity line that calls it - that needs a Robolectric Activity and a real hot-exit store, so
 * the device row that force-stops and relaunches is the proof of the wiring, and this file is not a substitute.
 *
 * The four-field cases are the compatibility promise: every meta written before this change has no charset and
 * must restore exactly as it did then, with no migration.
 */
class HotMetaEncTest {

    @Test
    fun metaKeepsTheCharset() {
        val m = mapOf("a" to HotStore.Meta(11L, 22L, "/srv/x.py", "windows-1252"))
        val back = HotStore.metaDecode(HotStore.metaEncode(m))
        assertEquals("windows-1252", back["a"]?.enc)
        assertEquals("/srv/x.py", back["a"]?.remote)
        assertEquals(11L, back["a"]?.diskMtime)
        assertEquals(22L, back["a"]?.remoteMtime)
    }

    @Test
    fun aRestoredRemoteTabSavesWithThePersistedCharset() {
        val back = HotStore.metaDecode(HotStore.metaEncode(mapOf("a" to HotStore.Meta(11L, 22L, "/srv/x.py", "windows-1252"))))
        val enc = HotStore.restoredEncoding(back["a"], LineEnding.CRLF)
        assertEquals("windows-1252", enc?.charset)
        assertEquals(LineEnding.CRLF, enc?.lineEnding)
    }

    @Test
    fun oldMetaWithoutACharsetRestoresAsBefore() {
        val back = HotStore.metaDecode("a\t11\t22\t/srv/x.py")
        assertNull(back["a"]?.enc)
        assertEquals("/srv/x.py", back["a"]?.remote)
        assertEquals("UTF-8", HotStore.restoredCharset(back["a"]))
        // an old meta that did record line endings still restores with them, and still as UTF-8
        assertEquals("UTF-8", HotStore.restoredEncoding(back["a"], LineEnding.CRLF)?.charset)
    }

    @Test
    fun aTabWithNothingStoredKeepsNoEncoding() {
        // Neither a charset nor line endings: the tab keeps no encoding at all, which is what it did before this
        // change. EncodingInfo.UTF-8 here would be a behaviour change disguised as a fix.
        assertNull(HotStore.restoredEncoding(null, null))
        assertNull(HotStore.restoredEncoding(HotStore.Meta(1L, 2L, null, null), null))
    }

    @Test
    fun aLocalTabKeepsItsCharsetWithoutARemotePath() {
        val back = HotStore.metaDecode(HotStore.metaEncode(mapOf("b" to HotStore.Meta(5L, 0L, null, "UTF-16LE"))))
        assertNull(back["b"]?.remote)
        assertEquals("UTF-16LE", back["b"]?.enc)
        assertEquals("UTF-16LE", HotStore.restoredEncoding(back["b"], LineEnding.LF)?.charset)
    }
}

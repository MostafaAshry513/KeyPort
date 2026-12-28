package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The read the git panes use, and the control that it used the right one.
 *
 * A folder granted through the system picker is the ordinary way a phone user hands over a folder, and it has a uri and no
 * path - so the read that only knew paths refused a file the app was allowed to read. These cases are the decision, with
 * the control that a successful uri read never touches the path arm and a path read never touches the uri arm: a read
 * that tries both and reports whichever worked would hide a broken grant behind a permission it did not need.
 */
class LocalReadTest {
    private val noPath: (String) -> ByteArray? = { error("the path arm must not run") }
    private val noUri: (String) -> ByteArray? = { error("the uri arm must not run") }
    private fun bytes(s: String): ByteArray? = s.toByteArray(Charsets.UTF_8)

    @Test fun aUriWinsOverAPath() {
        assertEquals(LocalRead.Source.URI, LocalRead.choose("content://tree/a.kt", "/sdcard/a.kt"))
        assertEquals("by uri", LocalRead.read("content://tree/a.kt", "/sdcard/a.kt", { bytes("by uri") }, noPath))
    }

    @Test fun aPathIsUsedWhenThereIsNoUri() {
        assertEquals(LocalRead.Source.PATH, LocalRead.choose(null, "/sdcard/a.kt"))
        assertEquals("by path", LocalRead.read(null, "/sdcard/a.kt", noUri, { bytes("by path") }))
        assertEquals(LocalRead.Source.PATH, LocalRead.choose("", "/sdcard/a.kt"))
    }

    /** A tab with neither handle is not a file: the caller says so, and this sentence is what it says. */
    @Test fun neitherHandleIsItsOwnSentence() {
        assertEquals(LocalRead.Source.NONE, LocalRead.choose(null, null))
        assertEquals(LocalRead.Source.NONE, LocalRead.choose("", ""))
        val said = try { LocalRead.read(null, null, noUri, noPath); "" } catch (e: IllegalStateException) { e.message ?: "" }
        assertTrue("names the tab, not a read: $said", said.contains("not a file inside the folder on this device"))
    }

    @Test fun aFailedUriReadNamesTheProviderAndTheReason() {
        val said = try {
            LocalRead.read("content://tree/a.kt", null, { error("grant revoked") }, noPath); ""
        } catch (e: IllegalStateException) { e.message ?: "" }
        assertTrue("names the uri: $said", said.contains("content://tree/a.kt"))
        assertTrue("names the provider: $said", said.contains("document provider"))
        assertTrue("and the reason: $said", said.contains("grant revoked"))
        assertFalse("and not the device: $said", said.contains("on this device"))
    }

    @Test fun aFailedPathReadNamesTheDevice() {
        val said = try { LocalRead.read(null, "/sdcard/a.kt", noUri, { error("permission denied") }); "" } catch (e: IllegalStateException) { e.message ?: "" }
        assertTrue("names the path: $said", said.contains("/sdcard/a.kt"))
        assertTrue("and the device: $said", said.contains("on this device"))
    }

    /** The bytes are decoded here, once: a UTF-8 file with a non-ASCII character comes back as that character. */
    @Test fun theBytesAreDecodedAsUtf8() {
        assertEquals("سطر\n", LocalRead.read("content://tree/a.kt", null, { "سطر\n".toByteArray(Charsets.UTF_8) }, noPath))
    }

    /** A provider that hands back nothing is a failed read, not an empty file. */
    @Test fun aProviderThatReturnsNothingIsAFailure() {
        val said = try { LocalRead.read("content://tree/a.kt", null, { null }, noPath); "" } catch (e: IllegalStateException) { e.message ?: "" }
        assertTrue("says the provider gave nothing: $said", said.contains("no data"))
    }
}

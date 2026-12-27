package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.InputStream

/**
 * A REMOTE PICTURE IN A README IS THE COMMON CASE, and the preview answered it with a line of text. Fetching it
 * is the fix; these are the parts of that fix a machine without a screen can hold: the sample arithmetic, the
 * cap that refuses instead of allocating, and the cache that keeps the heap bounded.
 *
 * Every case here sits on the state the code changes. A cap asserted against a picture that fits proves nothing,
 * so the refusal case feeds one byte over the cap and the stream counts what was read to show the read stopped.
 */
class MdRemoteImagesTest {

    @Test fun aPictureThatFitsIsNotSampledAndALargerOneIsHalved() {
        assertEquals("a 800x600 picture fits 1024", 1, MdRemoteImages.sampleFor(800, 600))
        assertEquals("exactly the bound is not sampled", 1, MdRemoteImages.sampleFor(1024, 1024))
        assertEquals("4096 wide is quartered", 4, MdRemoteImages.sampleFor(4096, 1024))
        assertEquals("one pixel over the bound is halved", 2, MdRemoteImages.sampleFor(1025, 10))
        assertEquals("8192 is an eighth", 8, MdRemoteImages.sampleFor(8192, 8192))
        assertEquals("the long edge decides, not the area", 8, MdRemoteImages.sampleFor(100, 5000))
    }

    @Test fun boundsThatAreNotAPictureAskForNoSampling() {
        // BitmapFactory reports 0x0 for bytes that are not an image, and -1 for a failed bounds read. A sample of
        // 0 or a loop that halves on a non-positive edge is a crash in the one path that is already an error.
        assertEquals(1, MdRemoteImages.sampleFor(0, 0))
        assertEquals(1, MdRemoteImages.sampleFor(-1, 100))
        assertEquals(1, MdRemoteImages.sampleFor(100, 0))
    }

    @Test fun aPictureOverTheCapIsRefusedAndTheReadStopsThere() {
        val cap = 64 * 1024
        var read = 0
        val endless = object : InputStream() {
            override fun read(): Int { read++; return 7 }
            override fun read(b: ByteArray, off: Int, len: Int): Int { read += len; return len }
        }
        val got = MdRemoteImages.read({ endless }, cap)
        assertTrue("a picture over the cap is refused, not returned", got is RemoteImageBytes.Refused)
        assertEquals(
            "the refusal names the cap",
            "the picture is larger than ${cap / (1024 * 1024)} MB",
            (got as RemoteImageBytes.Refused).why,
        )
        // THE CAP IS CHECKED WHILE READING: one chunk over the cap and the loop stops. Draining the stream first
        // would allocate the very buffer the cap exists to avoid.
        assertTrue("read stopped near the cap, read $read bytes", read <= cap + 2 * 8 * 1024)
    }

    @Test fun aPictureUnderTheCapComesBackByteForByte() {
        val payload = ByteArray(300) { (it % 251).toByte() }
        val got = MdRemoteImages.read({ ByteArrayInputStream(payload) })
        assertTrue(got is RemoteImageBytes.Loaded)
        assertTrue("the bytes are the bytes", (got as RemoteImageBytes.Loaded).bytes.contentEquals(payload))
    }

    @Test fun anEmptyResponseIsRefusedByNameNotDecoded() {
        val got = MdRemoteImages.read({ ByteArrayInputStream(ByteArray(0)) })
        assertTrue(got is RemoteImageBytes.Refused)
        assertEquals("the server sent no bytes", (got as RemoteImageBytes.Refused).why)
    }

    @Test fun aConnectionThatFailsKeepsTheReason() {
        val got = MdRemoteImages.read({ throw java.io.IOException("no route to host") })
        assertTrue(got is RemoteImageBytes.Refused)
        assertEquals("the download failed: no route to host", (got as RemoteImageBytes.Refused).why)
    }

    @Test fun theCacheEvictsByWeightAndNotByCount() {
        // Ten 10-byte entries fit a 25-byte cache only twice over. A count-based cache would hold all ten.
        val cache = RemoteImageCache<String>(25) { it.length }
        cache.put("a", "0123456789")
        cache.put("b", "0123456789")
        cache.put("c", "0123456789")
        assertTrue("held ${cache.heldBytes} bytes", cache.heldBytes <= 25)
        assertEquals("only the newest two survive", 2, cache.size())
        assertEquals(null, cache.get("a"))
        assertEquals("0123456789", cache.get("c"))
    }

    @Test fun anEntryHeavierThanTheCacheIsNotStoredAtAll() {
        val cache = RemoteImageCache<String>(10) { it.length }
        cache.put("a", "0123456789")
        cache.put("huge", "x".repeat(11))
        assertEquals("a picture bigger than the cache does not evict what it cannot replace", "0123456789", cache.get("a"))
        assertEquals(null, cache.get("huge"))
        assertEquals(10, cache.heldBytes)
    }

    @Test fun theCacheKeyCarriesTheSampleSoTwoSizesAreTwoEntries() {
        assertNotEquals(MdRemoteImages.cacheKey("https://e.com/a.png", 1), MdRemoteImages.cacheKey("https://e.com/a.png", 2))
        assertEquals(MdRemoteImages.cacheKey("https://e.com/a.png", 2), MdRemoteImages.cacheKey("https://e.com/a.png", 2))
    }
}

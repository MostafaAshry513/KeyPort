package app.keyport.ide

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LinkSecTest {
    private val key = SecretKeySpec(ByteArray(16) { (it * 7 + 3).toByte() }, "AES")
    private val empty = DataInputStream(ByteArrayInputStream(ByteArray(0)))

    private fun frameBytes(isHost: Boolean, type: Int, payload: ByteArray): ByteArray {
        val bos = ByteArrayOutputStream()
        LinkCrypto.Secure(DataOutputStream(bos), empty, key, isHost).writeFrame(type, payload)
        return bos.toByteArray()
    }

    @Test fun frameZeroUsesDifferentNonceInEachDirection() {
        val payload = "same plaintext".toByteArray()
        val fromHost = frameBytes(true, LinkProtocol.T_KEY, payload)
        val fromClient = frameBytes(false, LinkProtocol.T_KEY, payload)
        // same key, same plaintext, same counter: identical bytes would mean the nonce was reused across directions
        assertFalse(fromHost.contentEquals(fromClient))
    }

    @Test fun hostToClientAndClientToHostRoundTrip() {
        val p1 = "from host".toByteArray()
        val p2 = "from client".toByteArray()
        val h2c = frameBytes(true, LinkProtocol.T_SCREEN, p1)
        val c2h = frameBytes(false, LinkProtocol.T_KEY, p2)
        val client = LinkCrypto.Secure(DataOutputStream(ByteArrayOutputStream()), DataInputStream(ByteArrayInputStream(h2c)), key, false)
        val host = LinkCrypto.Secure(DataOutputStream(ByteArrayOutputStream()), DataInputStream(ByteArrayInputStream(c2h)), key, true)
        val (t1, got1) = client.readFrame()
        val (t2, got2) = host.readFrame()
        assertEquals(LinkProtocol.T_SCREEN, t1); assertArrayEquals(p1, got1)
        assertEquals(LinkProtocol.T_KEY, t2); assertArrayEquals(p2, got2)
    }

    @Test fun aFrameFromTheSameSideDoesNotDecrypt() {
        val h = frameBytes(true, LinkProtocol.T_KEY, "x".toByteArray())
        val otherHost = LinkCrypto.Secure(DataOutputStream(ByteArrayOutputStream()), DataInputStream(ByteArrayInputStream(h)), key, true)
        var failed = false
        try { otherHost.readFrame() } catch (e: Exception) { failed = true }
        assertTrue("a reflected frame must not decrypt", failed)
    }

    @Test fun helloNeverCarriesThePairingCode() {
        val code = "483920"
        val pub = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEexamplepublickeybase64=="
        val hello = LinkProtocol.encodeHello(pub)
        assertFalse(String(hello, Charsets.UTF_8).contains(code))
        val (claimed, gotPub) = LinkProtocol.decodeHello(hello)
        assertEquals("", claimed)
        assertEquals(pub, gotPub)
    }
}

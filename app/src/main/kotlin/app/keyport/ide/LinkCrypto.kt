package app.keyport.ide

import java.io.DataInputStream
import java.io.DataOutputStream
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.spec.ECGenParameterSpec
import java.security.spec.X509EncodedKeySpec
import javax.crypto.Cipher
import javax.crypto.KeyAgreement
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * The link's protected transport. Pairing (the 6-digit code) opens an ephemeral ECDH handshake; the
 * session key is then proven with an HMAC bound to the code, so a relay that does not know the code
 * cannot sit in the middle. Every frame after the handshake is AES-128-GCM, nonce = direction byte +
 * per-direction counter. Nothing travels as plain TCP past the HELLO/HELLO_OK exchange.
 */
object LinkCrypto {
    fun newKeyPair(): KeyPair {
        val g = KeyPairGenerator.getInstance("EC")
        g.initialize(ECGenParameterSpec("secp256r1"))
        return g.generateKeyPair()
    }

    fun pubB64(kp: KeyPair): String =
        android.util.Base64.encodeToString(kp.public.encoded, android.util.Base64.NO_WRAP)

    /** ECDH shared secret hashed into an AES-128 key. */
    fun sessionKey(kp: KeyPair, otherPubB64: String): SecretKey {
        val other = KeyFactory.getInstance("EC").generatePublic(
            X509EncodedKeySpec(android.util.Base64.decode(otherPubB64, android.util.Base64.NO_WRAP)))
        val ka = KeyAgreement.getInstance("ECDH")
        ka.init(kp.private)
        ka.doPhase(other, true)
        val digest = MessageDigest.getInstance("SHA-256").digest(ka.generateSecret())
        return SecretKeySpec(digest.copyOf(16), "AES")
    }

    /** Proof that both sides hold the session key AND the pairing code. */
    fun confirm(key: SecretKey, role: String, code: String, clientPub: String, hostPub: String): ByteArray {
        val mac = javax.crypto.Mac.getInstance("HmacSHA256")
        mac.init(key)
        return mac.doFinal("$role|$code|$clientPub|$hostPub".toByteArray(Charsets.UTF_8))
    }

    /** A frame channel that encrypts everything it sends and decrypts everything it reads. */
    class Secure(private val w: DataOutputStream, private val r: DataInputStream, private val key: SecretKey, private val isHost: Boolean) {
        private var sendNonce = 0L
        private var recvNonce = 0L

        private val sendDir: Byte = if (isHost) 1 else 2   // host->client = 1, client->host = 2
        private val recvDir: Byte = if (isHost) 2 else 1
        private fun nonce(dir: Byte, n: Long): ByteArray {
            val b = ByteArray(12)
            b[0] = dir
            for (i in 0 until 8) b[4 + i] = (n shr (8 * (7 - i))).toByte()
            return b
        }

        @Synchronized
        fun writeFrame(type: Int, payload: ByteArray) {
            val plain = java.io.ByteArrayOutputStream(payload.size + 1).apply {
                write(type); write(payload)
            }.toByteArray()
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(128, nonce(sendDir, sendNonce++)))
            LinkProtocol.writeFrame(w, LinkProtocol.T_SEC, c.doFinal(plain))
        }

        fun readFrame(): Pair<Int, ByteArray> {
            val (t, payload) = LinkProtocol.readFrame(r)
            if (t != LinkProtocol.T_SEC) throw IllegalStateException("plain frame on a secure link")
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, nonce(recvDir, recvNonce++)))
            val plain = c.doFinal(payload)
            if (plain.isEmpty()) throw IllegalStateException("empty secure frame")
            return plain[0].toInt() to plain.copyOfRange(1, plain.size)
        }
    }
}

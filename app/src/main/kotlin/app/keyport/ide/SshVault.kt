package app.keyport.ide

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import com.jcraft.jsch.JSch
import com.jcraft.jsch.KeyPair
import java.io.ByteArrayOutputStream
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** SSH identity. Private key is AES-GCM encrypted with a non-exportable Android Keystore key. */
class SshVault(ctx: Context) {
    private val prefs = ctx.getSharedPreferences("keyport_ssh", Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val g = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        g.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build(),
        )
        return g.generateKey()
    }

    fun hasKey() = prefs.contains("priv")

    fun publicKey(): String? = prefs.getString("pub", null)

    /** Slow (several seconds): call off the main thread. */
    fun generate(): String {
        val kp = KeyPair.genKeyPair(JSch(), KeyPair.RSA, 3072)
        val priv = ByteArrayOutputStream().also { kp.writePrivateKey(it) }.toByteArray()
        val pub = ByteArrayOutputStream().also { kp.writePublicKey(it, "keyport") }.toByteArray()
        kp.dispose()
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        val ct = c.doFinal(priv)
        prefs.edit()
            .putString("priv", Base64.encodeToString(c.iv + ct, Base64.NO_WRAP))
            .putString("pub", String(pub).trim())
            .apply()
        priv.fill(0)
        return String(pub).trim()
    }

    fun privateKeyBytes(): ByteArray? {
        val raw = Base64.decode(prefs.getString("priv", null) ?: return null, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, raw.copyOfRange(0, 12)))
        return c.doFinal(raw, 12, raw.size - 12)
    }

    fun lastTarget(): String? = prefs.getString("target", null)
    fun saveTarget(t: String) = prefs.edit().putString("target", t).apply()
    fun hostKey(hostPort: String): String? = prefs.getString("hk:$hostPort", null)
    fun saveHostKey(hostPort: String, fp: String) = prefs.edit().putString("hk:$hostPort", fp).apply()
    fun forgetHostKey(hostPort: String) = prefs.edit().remove("hk:$hostPort").apply()

    companion object { private const val ALIAS = "keyport_ssh_aes" }
}

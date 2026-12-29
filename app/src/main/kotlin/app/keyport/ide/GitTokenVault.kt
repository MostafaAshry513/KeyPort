package app.keyport.ide

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Git host tokens: AES-GCM under a non-exportable Android Keystore key, one entry per host.
 *
 * THE SAME PATTERN AS [SshVault], deliberately - a second kind of secret is not a reason for a second mechanism. The
 * plaintext exists only while a command runs: [token] decrypts for the caller, and nothing here returns it for display.
 * There is no `all()`, because a list of secrets is a leak waiting for a screen to print it; [hosts] answers with names.
 */
class GitTokenVault(ctx: Context) {
    private val prefs = ctx.getSharedPreferences("keyport_git_tokens", Context.MODE_PRIVATE)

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

    /** The hosts a token is stored for, in the order they were saved. Never the tokens. */
    fun hosts(): List<String> = prefs.all.keys.filter { it.startsWith(PREFIX) }.map { it.removePrefix(PREFIX) }.sorted()

    fun has(host: String): Boolean = prefs.contains(PREFIX + host.trim().lowercase())

    /** Store [token] for [host], replacing what was there. */
    fun save(host: String, token: String) {
        val h = host.trim().lowercase()
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        val ct = c.doFinal(token.trim().toByteArray(Charsets.UTF_8))
        prefs.edit().putString(PREFIX + h, Base64.encodeToString(c.iv + ct, Base64.NO_WRAP)).apply()
    }

    /** The token for [host], decrypted for the caller. It is never rendered, logged, or written to a document. */
    fun token(host: String): String? {
        val raw = prefs.getString(PREFIX + host.trim().lowercase(), null) ?: return null
        val bytes = Base64.decode(raw, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        return String(c.doFinal(bytes, 12, bytes.size - 12), Charsets.UTF_8)
    }

    /** Forget [host]'s token. A secret nobody can remove is a secret that becomes a debt. */
    fun remove(host: String) {
        prefs.edit().remove(PREFIX + host.trim().lowercase()).apply()
    }

    private companion object {
        const val ALIAS = "keyport_git_token"
        const val PREFIX = "tok:"
    }
}

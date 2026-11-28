package app.keyport.ide

import com.jcraft.jsch.HostKey
import com.jcraft.jsch.HostKeyRepository
import com.jcraft.jsch.JSch
import com.jcraft.jsch.UserInfo

/** Trust-on-first-use host key pinning, checked during the handshake (before authentication). */
class HostPin(private val vault: SshVault, private val hostPort: String, private val jsch: JSch,
              private val onPinned: (String) -> Unit = {}) : HostKeyRepository {
    override fun check(host: String?, key: ByteArray?): Int {
        val fp = HostKey(host ?: hostPort, key).getFingerPrint(jsch)
        val known = vault.hostKey(hostPort)
        return when {
            known == null -> { vault.saveHostKey(hostPort, fp); onPinned(fp); HostKeyRepository.OK }
            known == fp -> HostKeyRepository.OK
            else -> HostKeyRepository.CHANGED
        }
    }
    override fun add(hostkey: HostKey?, ui: UserInfo?) {}
    override fun remove(host: String?, type: String?) {}
    override fun remove(host: String?, type: String?, key: ByteArray?) {}
    override fun getKnownHostsRepositoryID(): String = "keyport"
    override fun getHostKey(): Array<HostKey> = emptyArray()
    override fun getHostKey(host: String?, type: String?): Array<HostKey> = emptyArray()
}

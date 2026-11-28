package app.keyport.ide

import com.jcraft.jsch.ChannelSftp
import com.jcraft.jsch.JSch
import com.jcraft.jsch.Session

class RemoteEntry(val name: String, val isDir: Boolean)

/** SFTP over the same key and pinned host key as the terminal. All methods block: call off the main thread. */
class RemoteFs(private val vault: SshVault) {
    private var session: Session? = null
    private var sftp: ChannelSftp? = null
    var cwd: String = ""

    val target: String? get() = vault.lastTarget()

    @Synchronized
    private fun ensure(): ChannelSftp {
        sftp?.let { if (it.isConnected && session?.isConnected == true) return it }
        val t = vault.lastTarget() ?: error("No server yet. Open the terminal (Ctrl+`) and run: ssh user@host")
        val user = t.substringBefore("@")
        val hp = t.substringAfter("@")
        val host = hp.substringBefore(":")
        val port = hp.substringAfter(":", "22").toIntOrNull() ?: 22
        val priv = vault.privateKeyBytes() ?: error("No SSH key. Run 'key' in the terminal.")
        val jsch = JSch()
        jsch.addIdentity("keyport", priv, vault.publicKey()?.toByteArray(), null)
        val s = jsch.getSession(user, host, port)
        s.setConfig("StrictHostKeyChecking", "no")
        s.setConfig("PreferredAuthentications", "publickey")
        s.setServerAliveInterval(20000)
        s.connect(15000)
        val fp = s.hostKey.getFingerPrint(jsch)
        val known = vault.hostKey(t.substringAfter("@"))
        if (known == null) vault.saveHostKey(hp, fp)
        else if (known != fp) { s.disconnect(); error("Host key changed. Run 'forget' in the terminal.") }
        val ch = s.openChannel("sftp") as ChannelSftp
        ch.connect(10000)
        session = s; sftp = ch
        if (cwd.isEmpty()) cwd = ch.pwd()
        return ch
    }

    @Synchronized
    fun list(path: String): List<RemoteEntry> {
        val ch = ensure()
        val out = ArrayList<RemoteEntry>()
        @Suppress("UNCHECKED_CAST")
        for (e in ch.ls(path) as java.util.Vector<ChannelSftp.LsEntry>) {
            if (e.filename == "." || e.filename == "..") continue
            var dir = e.attrs.isDir
            if (e.attrs.isLink) dir = runCatching { ch.stat("$path/${e.filename}".replace("//", "/")).isDir }.getOrDefault(false)
            out.add(RemoteEntry(e.filename, dir))
        }
        return out.sortedWith(compareBy({ !it.isDir }, { it.name.lowercase() }))
    }

    @Synchronized
    fun canon(path: String): String = ensure().realpath(path)

    @Synchronized
    fun read(path: String): String {
        val ch = ensure()
        if (ch.stat(path).size > 2_000_000) error("File larger than 2 MB")
        return ch.get(path).use { it.readBytes() }.toString(Charsets.UTF_8)
    }

    @Synchronized
    fun write(path: String, text: String) {
        ensure().put(text.toByteArray(Charsets.UTF_8).inputStream(), path, ChannelSftp.OVERWRITE)
    }

    @Synchronized
    fun close() {
        runCatching { sftp?.disconnect(); session?.disconnect() }
        sftp = null; session = null
    }
}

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
        runCatching { sftp?.disconnect(); session?.disconnect() }
        sftp = null; session = null
        val t = vault.lastTarget() ?: error("No server yet. Open the terminal (Ctrl+`) and run: ssh user@host")
        val user = t.substringBefore("@")
        val hp = t.substringAfter("@")
        val host = hp.substringBefore(":")
        val port = hp.substringAfter(":", "22").toIntOrNull() ?: 22
        val priv = vault.privateKeyBytes() ?: error("No SSH key. Run 'key' in the terminal.")
        val jsch = JSch()
        jsch.addIdentity("keyport", priv, vault.publicKey()?.toByteArray(), null)
        val s = jsch.getSession(user, host, port)
        jsch.hostKeyRepository = HostPin(vault, hp, jsch)
        s.setConfig("StrictHostKeyChecking", "yes")
        s.setConfig("PreferredAuthentications", "publickey")
        s.setServerAliveInterval(20000)
        android.util.Log.i("KeyPort", "sftp: connecting")
        session = s
        try {
            s.connect(15000)
            val ch = s.openChannel("sftp") as ChannelSftp
            ch.connect(10000)
            sftp = ch
            if (cwd.isEmpty()) cwd = ch.pwd()
            return ch
        } catch (e: Throwable) {
            runCatching { s.disconnect() }
            session = null; sftp = null
            throw e
        }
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

    /** Reads up to the large-file cap; returns bytes and the real size. */
    @Synchronized
    fun readBytes(path: String): Pair<ByteArray, Long> {
        val ch = ensure()
        val size = ch.stat(path).size
        if (size > LargeFileStrategy.LIGHT_MAX_BYTES) return ByteArray(0) to size
        return ch.get(path).use { LargeOpen.readCapped(it) } to size
    }

    /** Streams a remote file to [dest] (used for the large-file viewer). */
    @Synchronized
    fun download(path: String, dest: java.io.File) {
        dest.outputStream().use { ensure().get(path, it) }
    }

    @Synchronized
    fun writeBytes(path: String, bytes: ByteArray) {
        ensure().put(bytes.inputStream(), path, ChannelSftp.OVERWRITE)
    }

    @Synchronized
    fun write(path: String, text: String) {
        ensure().put(text.toByteArray(Charsets.UTF_8).inputStream(), path, ChannelSftp.OVERWRITE)
    }

    @Synchronized
    fun mtime(path: String): Long = ensure().stat(path).mTime.toLong()

    @Synchronized
    fun mkdir(path: String) = ensure().mkdir(path)

    @Synchronized
    fun remove(path: String, isDir: Boolean) { val c = ensure(); if (isDir) c.rmdir(path) else c.rm(path) }

    @Synchronized
    fun rename(from: String, to: String) = ensure().rename(from, to)

    @Synchronized
    fun create(path: String) { ensure().put(ByteArray(0).inputStream(), path, ChannelSftp.OVERWRITE) }

    /** Runs a shell command on the server (separate exec channel on the same session). */
    fun exec(cmd: String): String {
        ensure()
        val s = session ?: error("not connected")
        val ch = s.openChannel("exec") as com.jcraft.jsch.ChannelExec
        ch.setCommand(cmd)
        val input = ch.inputStream
        ch.setErrStream(null)
        ch.connect(10000)
        val out = input.readBytes().toString(Charsets.UTF_8)
        ch.disconnect()
        return out
    }

    @Synchronized
    fun close() {
        runCatching { sftp?.disconnect(); session?.disconnect() }
        sftp = null; session = null
    }
}

package app.keyport.ide

import com.jcraft.jsch.ChannelSftp
import com.jcraft.jsch.JSch
import com.jcraft.jsch.Session

class RemoteEntry(val name: String, val isDir: Boolean)

/** One number that changes when a server file's modification second or its size changes (SFTP mtime has 1 s resolution). Never 0 for a real file. */
object RemoteStamp {
    fun of(mtimeSec: Long, size: Long): Long = mtimeSec * 1_000_003L + Math.floorMod(size, 1_000_003L) + 1L
}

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
        val st = SshTarget.parse(t) ?: error("Saved server address is not valid ($t). Run in the terminal: ssh user@host[:port]")
        val user = st.user
        val hp = st.hostPort
        val host = st.host
        val port = st.port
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
    fun size(path: String): Long = ensure().stat(path).size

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

    /**
     * Reads at most the large-file cap and reports the real size. Unlike [readBytes], an over-cap file still yields
     * its prefix: that prefix is what a truncated editor tab shows, and returning nothing here is what made a large
     * remote source file open as an empty read-only tab with no text in it.
     */
    @Synchronized
    fun readPrefix(path: String): Pair<ByteArray, Long> {
        val ch = ensure()
        val size = ch.stat(path).size
        // A file past the light cap only ever shows its window, so read the window: reading 8 MB to throw 7 of them
        // away is one of the four live copies of the same file this open used to hold at once.
        val cap = if (size > LargeFileStrategy.LIGHT_MAX_BYTES) LargeOpen.VIEW_BYTES.toLong()
                  else LargeFileStrategy.LIGHT_MAX_BYTES + 1
        return ch.get(path).use { LargeOpen.readWindow(it, cap) } to size
    }

    /** Streams a remote file to [dest] (used for the large-file viewer). */
    fun download(path: String, dest: java.io.File) {
        // A long transfer must not hold the lock that list, save and mtime need: use its own channel on the same session.
        val ch = openExtraChannel()
        try { dest.outputStream().use { ch.get(path, it) } } finally { runCatching { ch.disconnect() } }
    }

    @Synchronized
    private fun openExtraChannel(): ChannelSftp {
        ensure()
        val c = session!!.openChannel("sftp") as ChannelSftp
        c.connect(10000)
        return c
    }

    @Synchronized
    fun writeBytes(path0: String, bytes: ByteArray) {
        val c = ensure()
        // A symlink would be replaced by a regular file if we renamed over it: write to what it points at.
        val path = runCatching { c.realpath(path0) }.getOrDefault(path0)
        val mode = runCatching { c.stat(path).permissions }.getOrNull()
        AtomicUpload.write(object : AtomicUpload.Ops {
            override fun canWriteInPlace(e: Exception) = (e as? com.jcraft.jsch.SftpException)?.id == ChannelSftp.SSH_FX_PERMISSION_DENIED
            override fun putDirect(path: String, bytes: ByteArray) { c.put(bytes.inputStream(), path, ChannelSftp.OVERWRITE) }
            override fun put(path: String, bytes: ByteArray) { c.put(bytes.inputStream(), path, ChannelSftp.OVERWRITE); if (mode != null) runCatching { c.chmod(mode and 0xFFF, path) } }
            override fun rename(from: String, to: String) = c.rename(from, to)
            override fun remove(path: String) = c.rm(path)
            override fun exists(path: String) = runCatching { c.stat(path); true }.getOrDefault(false)
        }, path, bytes)
    }

    @Synchronized
    fun write(path: String, text: String) = writeBytes(path, text.toByteArray(Charsets.UTF_8))

    @Synchronized
    fun mtime(path: String): Long { val a = ensure().stat(path); return RemoteStamp.of(a.mTime.toLong(), a.size) }

    @Synchronized
    fun mkdir(path: String) {
        val c = ensure()
        if (runCatching { c.stat(path) }.isSuccess) error("$path already exists")
        c.mkdir(path)
    }

    @Synchronized
    fun remove(path: String, isDir: Boolean) { val c = ensure(); if (isDir) c.rmdir(path) else c.rm(path) }

    @Synchronized
    fun rename(from: String, to: String) = ensure().rename(from, to)

    @Synchronized
    fun create(path: String) {
        val c = ensure()
        // OVERWRITE would truncate an existing file to 0 bytes
        if (runCatching { c.stat(path) }.isSuccess) error("$path already exists")
        c.put(ByteArray(0).inputStream(), path, ChannelSftp.OVERWRITE)
    }

    /** Starts [cmd] on the server and returns its stdin and stdout as a pipe (a language server speaking LSP over stdio). */
    fun openStdio(cmd: String): LspTransport {
        ensure()
        val s = session ?: error("not connected")
        val ch = s.openChannel("exec") as com.jcraft.jsch.ChannelExec
        ch.setCommand(cmd)
        ch.setErrStream(null)
        val inp = ch.inputStream
        val out = ch.outputStream
        ch.connect(10000)
        return object : LspTransport {
            override val input = inp
            override val output = out
            override fun close() { runCatching { ch.disconnect() } }
        }
    }

    /** Runs a shell command on the server (separate exec channel on the same session). */
    fun exec(cmd: String, timeoutMs: Long = 120_000): String {
        ensure()
        val s = session ?: error("not connected")
        val ch = s.openChannel("exec") as com.jcraft.jsch.ChannelExec
        ch.setCommand(cmd)
        val input = ch.inputStream
        ch.setErrStream(null)
        try {
            ch.connect(10000)
            val buf = java.io.ByteArrayOutputStream()
            val chunk = ByteArray(8192)
            val deadline = System.currentTimeMillis() + timeoutMs
            while (true) {
                while (input.available() > 0) { val n = input.read(chunk); if (n < 0) break; buf.write(chunk, 0, n) }
                if (ch.isClosed && input.available() <= 0) break
                if (System.currentTimeMillis() > deadline) error("remote command timed out after ${timeoutMs / 1000}s")
                Thread.sleep(30)
            }
            return buf.toByteArray().toString(Charsets.UTF_8)
        } finally {
            runCatching { ch.disconnect() }
        }
    }

    @Synchronized
    fun close() {
        runCatching { sftp?.disconnect(); session?.disconnect() }
        sftp = null; session = null
    }
}

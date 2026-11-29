package app.keyport.ide

import java.io.InputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket

/** A bidirectional byte pipe to a language server (stdio of a process, a TCP socket, ...). */
interface LspTransport {
    val input: InputStream
    val output: OutputStream
    fun close()
}

/** Ready-made transports and helpers. Pure JVM, no Android imports. */
object LspServers {
    /** Picks a free localhost TCP port. */
    fun freePort(): Int = ServerSocket(0).use { it.localPort }

    /** TCP transport. Retries connecting until [connectTimeoutMs] (the server may still be booting). */
    fun socket(host: String, port: Int, connectTimeoutMs: Long = 15_000): LspTransport {
        val deadline = System.currentTimeMillis() + connectTimeoutMs
        var last: Exception? = null
        while (System.currentTimeMillis() < deadline) {
            try {
                val s = Socket()
                s.tcpNoDelay = true
                s.connect(InetSocketAddress(host, port), 2_000)
                return object : LspTransport {
                    override val input = s.getInputStream()
                    override val output = s.getOutputStream()
                    override fun close() { try { s.close() } catch (_: Exception) {} }
                }
            } catch (e: Exception) {
                last = e
                Thread.sleep(150)
            }
        }
        throw java.io.IOException("Cannot connect to LSP server at $host:$port", last)
    }

    /** stdio transport: spawns [command] (e.g. listOf("pylsp") or listOf("rust-analyzer")). */
    fun process(command: List<String>, workDir: java.io.File? = null): LspTransport {
        val pb = java.lang.ProcessBuilder(command)
        if (workDir != null) pb.directory(workDir)
        val p = pb.start()
        return object : LspTransport {
            override val input = p.inputStream
            override val output = p.outputStream
            override fun close() { p.destroy() }
        }
    }

    /**
     * Factory for an in-app server that listens on localhost (e.g. pylsp via Chaquopy).
     * [launch] is called once with the chosen port, on a background thread, and may block
     * (pylsp's TCP server blocks forever). Example from the owner (Android side):
     *
     *   LspClient(LspServers.localSocketServer { port ->
     *       Python.getInstance().getModule("keyport_pylsp").callAttr("serve", port)
     *   })
     */
    fun localSocketServer(connectTimeoutMs: Long = 30_000, onError: (Throwable) -> Unit = {}, launch: (port: Int) -> Unit): () -> LspTransport = {
        val port = freePort()
        Thread({ try { launch(port) } catch (t: Throwable) { try { onError(t) } catch (_: Throwable) {} } }, "lsp-server-$port").also { it.isDaemon = true }.start()
        socket("127.0.0.1", port, connectTimeoutMs)
    }
}

package app.keyport.ide

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import java.io.DataInputStream
import java.io.DataOutputStream
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Host half of the phone link, always the editor phone: it holds the project, files, storage and the
 * terminal PTY. It opens a room: a service named keyport-<6-digit code> over NSD. Several devices can
 * join the room with the code; each gets the room's access level (terminal-only by default, or the full
 * project) and the host can view them, change a device's access or kick it at any time. Access is
 * enforced here on the host: file frames from a terminal-only device are refused.
 */
class LinkHost(
    private val ctx: Context,
    private val pane: () -> TerminalPane?,
    private val io: ProjectIO,
    private val onState: (String) -> Unit,
) {
    /** Project file operations for fully-trusted devices, implemented by the activity over the open project. */
    interface ProjectIO {
        fun list(path: String): String   // lines "d\tname" / "f\tname", or "!error"
        fun read(path: String): String   // content, or "!error"
        fun write(path: String, content: String): String  // "ok" or "!error"
    }

    class Client(val id: Int, val sock: Socket, val out: DataOutputStream, @Volatile var level: String, @Volatile var name: String)

    @Volatile var code = LinkProtocol.newCode()
        private set
    @Volatile var running = false
        private set
    /** Access level new devices join with; the host picks it when opening the room. */
    @Volatile var roomAccess: String = LinkProtocol.ACCESS_TERMINAL
    val linkedCount: Int get() = clients.size
    private val clients = ConcurrentHashMap<Int, Client>()
    private val nextId = AtomicInteger(1)
    @Volatile private var server: ServerSocket? = null
    private var registration: NsdManager.RegistrationListener? = null
    private var lastSent: LinkProtocol.Screen? = null
    private val send = Executors.newSingleThreadExecutor()
    private val fileIo = Executors.newCachedThreadPool()
    private val ui = Handler(Looper.getMainLooper())

    /** The linked devices for the host UI: id, display name, access level. */
    fun devices(): List<Triple<Int, String, String>> =
        clients.values.sortedBy { it.id }.map { Triple(it.id, it.name, it.level) }

    fun setAccess(id: Int, level: String) {
        clients[id]?.let { it.level = level; say() }
    }

    fun kick(id: Int) {
        clients.remove(id)?.let { c ->
            send.execute { runCatching { LinkProtocol.writeFrame(c.out, LinkProtocol.T_BYE, ByteArray(0)) } }
            runCatching { c.sock.close() }
            say()
        }
    }

    fun start(access: String = roomAccess) {
        if (running) { say(); return }
        roomAccess = access
        running = true
        code = LinkProtocol.newCode()
        Thread({
            try {
                val srv = ServerSocket(LinkProtocol.DEFAULT_PORT)
                server = srv
                advertise(srv.localPort)
                say()
                while (running) {
                    val s = runCatching { srv.accept() }.getOrNull() ?: break
                    onClient(s)
                }
            } catch (_: Throwable) { }
        }, "link-host-accept").start()
        poll()
    }

    private fun say() {
        val n = clients.size
        val access = if (roomAccess == LinkProtocol.ACCESS_FULL) "full access" else "terminal-only"
        val msg = if (n > 0) "Room $code: $n device(s) linked" else "Room code: $code - new devices join $access (waiting)"
        ui.post { onState(msg) }
    }

    private fun onClient(s: Socket) {
        Thread({
            try {
                val r = LinkProtocol.reader(s.getInputStream())
                val (t, payload) = LinkProtocol.readFrame(r)
                val w = LinkProtocol.writer(s.getOutputStream())
                val claimed = if (t == LinkProtocol.T_HELLO) LinkProtocol.decodeHello(payload) else ""
                when {
                    t != LinkProtocol.T_HELLO -> {
                        LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO_FAIL, LinkProtocol.encodeText("pairing code expected")); s.close()
                    }
                    claimed != code -> {
                        LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO_FAIL, LinkProtocol.encodeText("wrong code")); s.close()
                    }
                    else -> {
                        val c = Client(nextId.getAndIncrement(), s, w, roomAccess, "device ${nextId.get() - 1}")
                        clients[c.id] = c
                        lastSent = null
                        LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO_OK, LinkProtocol.encodeHelloOk(c.level, android.os.Build.MODEL ?: "editor phone"))
                        say()
                        readLoop(c, r)
                    }
                }
            } catch (_: Throwable) { runCatching { s.close() } }
        }, "link-host-client").start()
    }

    private fun readLoop(c: Client, r: DataInputStream) {
        try {
            while (running) {
                val (t, payload) = LinkProtocol.readFrame(r)
                when (t) {
                    LinkProtocol.T_KEY -> ui.post { pane()?.linkInput(payload) }
                    LinkProtocol.T_RESIZE -> {
                        val (cc, rr) = LinkProtocol.decodeResize(payload)
                        ui.post { pane()?.linkResize(cc, rr) }
                    }
                    LinkProtocol.T_LIST -> fileOp(c, LinkProtocol.T_LIST_RES, payload) { path -> io.list(path) }
                    LinkProtocol.T_READ -> fileOp(c, LinkProtocol.T_READ_RES, payload) { path -> io.read(path) }
                    LinkProtocol.T_WRITE -> {
                        val (path, body) = LinkProtocol.decodePathBody(payload)
                        fileOp(c, LinkProtocol.T_WRITE_RES, LinkProtocol.encodeText(path)) { p -> io.write(p, body) }
                    }
                    LinkProtocol.T_PING -> send.execute { runCatching { LinkProtocol.writeFrame(c.out, LinkProtocol.T_PONG, ByteArray(0)) } }
                    LinkProtocol.T_BYE -> { dropClient(c); return }
                    else -> { }
                }
            }
        } catch (_: Throwable) { }
        dropClient(c)
    }

    /** File frames are full-access only, enforced here on the host; work runs off the socket thread. */
    private fun fileOp(c: Client, resType: Int, payload: ByteArray, op: (String) -> String) {
        val path = LinkProtocol.decodePathBody(payload).first
        fileIo.execute {
            val body = if (c.level != LinkProtocol.ACCESS_FULL) "!this device is terminal-only"
                else runCatching { op(path) }.getOrElse { "!error: ${it.javaClass.simpleName}" }
            send.execute {
                runCatching { LinkProtocol.writeFrame(c.out, resType, LinkProtocol.encodePathBody(path, body)) }
                    .onFailure { dropClient(c) }
            }
        }
    }

    private fun dropClient(c: Client) {
        if (clients.remove(c.id) == null) return
        runCatching { c.sock.close() }
        lastSent = null
        say()
    }

    /** Push the active terminal screen to every linked device about six times a second, only when it changed. */
    private fun poll() {
        if (!running) return
        ui.postDelayed({
            if (!running) return@postDelayed
            if (clients.isNotEmpty()) {
                val scr = pane()?.linkScreen()
                    ?: LinkProtocol.Screen(80, 24, 0, 0, "KeyPort", listOf("Open a terminal on the editor phone", "and linked phones become its screen."))
                val last = lastSent
                if (last == null || !scr.sameText(last) || scr.cols != last.cols || scr.rows != last.rows) {
                    lastSent = scr
                    val frame = LinkProtocol.encodeScreen(scr)
                    for (c in clients.values) {
                        send.execute { runCatching { LinkProtocol.writeFrame(c.out, LinkProtocol.T_SCREEN, frame) }.onFailure { dropClient(c) } }
                    }
                }
            }
            poll()
        }, 160)
    }

    private fun advertise(port: Int) {
        val nm = ctx.getSystemService(Context.NSD_SERVICE) as? NsdManager ?: return
        val info = NsdServiceInfo().apply {
            serviceName = "keyport-$code"
            serviceType = LinkProtocol.SERVICE_TYPE
            setPort(port)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(nsi: NsdServiceInfo) { }
            override fun onRegistrationFailed(nsi: NsdServiceInfo, err: Int) { ui.post { onState("Pairing advertise failed ($err)") } }
            override fun onServiceUnregistered(nsi: NsdServiceInfo) { }
            override fun onUnregistrationFailed(nsi: NsdServiceInfo, err: Int) { }
        }
        registration = listener
        runCatching { nm.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener) }
    }

    fun stop() {
        running = false
        for (c in clients.values.toList()) {
            send.execute { runCatching { LinkProtocol.writeFrame(c.out, LinkProtocol.T_BYE, ByteArray(0)) } }
            runCatching { c.sock.close() }
        }
        clients.clear()
        runCatching { server?.close() }
        server = null
        registration?.let { runCatching { (ctx.getSystemService(Context.NSD_SERVICE) as? NsdManager)?.unregisterService(it) } }
        registration = null
        ui.post { onState("Room closed") }
    }
}

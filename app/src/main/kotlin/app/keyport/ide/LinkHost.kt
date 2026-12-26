package app.keyport.ide

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import java.io.DataInputStream
import java.net.Inet4Address
import java.net.InetAddress
import java.net.NetworkInterface
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Host half of the phone link, always the editor phone: it holds the project, files, storage and the
 * terminal PTY. It opens a room: a service named keyport-<6-digit code> over NSD on the local Wi-Fi
 * only (never the internet). Several devices can join with the code; each gets the room's access level
 * (terminal-only by default, or the full project) and the host can view them, change a device's access
 * (applies immediately) or kick it (which also rotates the code so the kicked device cannot rejoin).
 * The code expires 10 minutes after the room opens and repeated wrong codes lock new joins for a
 * minute. Every frame after pairing is AES-GCM encrypted with an ephemeral ECDH session key proven
 * against the code.
 *
 * Note: terminal-only is a shared live terminal, not a sandbox - the shell runs on the host and can
 * read the host's project. Only the access level for the file frames is enforced here.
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

    /** Project mode: the host's own window is mirrored to the guest, and the guest's touches and keys are played into it. */
    interface Mirror {
        fun snapshot(maxW: Int): android.graphics.Bitmap?
        fun touch(action: Int, x: Float, y: Float)
        fun key(action: Int, code: Int, meta: Int)
        fun text(s: String)
    }
    @Volatile var mirror: Mirror? = null
    @Volatile private var imageDirty = true
    private var lastImageHash = 0

    class Client(val id: Int, val sock: Socket, @Volatile var secure: LinkCrypto.Secure?, @Volatile var level: String, @Volatile var name: String)

    @Volatile var code = LinkProtocol.newCode()
        private set
    @Volatile var running = false
        private set
    /** Access level new devices join with; the host picks it when opening the room. */
    @Volatile var roomAccess: String = LinkProtocol.ACCESS_TERMINAL
    /** The local addresses the room listens on: loopback (adb forward / self-test) plus every private
     *  LAN address (Wi-Fi, USB tethering). Public/internet interfaces never get a listener. */
    @Volatile var bindAddrs: List<InetAddress> = emptyList()
        private set
    val linkedCount: Int get() = clients.size
    private val clients = ConcurrentHashMap<Int, Client>()
    private val nextId = AtomicInteger(1)
    @Volatile private var servers: List<ServerSocket> = emptyList()
    private var registration: NsdManager.RegistrationListener? = null
    private var lastSent: LinkProtocol.Screen? = null
    private var openedAt = 0L
    @Volatile private var fails = 0
    @Volatile private var lockedUntil = 0L
    private val send = Executors.newSingleThreadExecutor()
    private val fileIo = Executors.newCachedThreadPool()
    private val ui = Handler(Looper.getMainLooper())

    /** The linked devices for the host UI: id, display name, access level. */
    fun devices(): List<Triple<Int, String, String>> =
        clients.values.sortedBy { it.id }.map { Triple(it.id, it.name, it.level) }

    /** Access changes apply immediately: the guest is told (T_LEVEL) and re-routes its screen; file, touch and key frames re-check the level. */
    fun setAccess(id: Int, level: String) {
        clients[id]?.let { c ->
            c.level = level
            lastSent = null; imageDirty = true
            c.secure?.let { sec -> send.execute { runCatching { sec.writeFrame(LinkProtocol.T_LEVEL, LinkProtocol.encodeText(level)) } } }
            say()
        }
    }

    /** Kicking also rotates the room code, so a kicked device cannot come back with the old code. */
    fun kick(id: Int) {
        clients.remove(id)?.let { c ->
            send.execute { runCatching { c.secure?.writeFrame(LinkProtocol.T_BYE, ByteArray(0)) } }
            runCatching { c.sock.close() }
            code = LinkProtocol.newCode()
            servers.firstOrNull()?.let { advertise(it.localPort) }
            say()
        }
    }

    /** Listen addresses: always loopback, plus every private (site-local) LAN address - Wi-Fi, USB
     *  tethering, ethernet. A cellular/public address never gets a listener: no internet pairing. */
    private fun listenAddresses(): List<InetAddress> {
        val ifaces = runCatching { NetworkInterface.getNetworkInterfaces().toList() }.getOrDefault(emptyList())
        val lan = ifaces.filter { runCatching { it.isUp && !it.isLoopback }.getOrDefault(false) }
            .flatMap { it.inetAddresses.toList() }
            .filter { it is Inet4Address && it.isSiteLocalAddress }
        val v4 = runCatching { InetAddress.getByAddress(byteArrayOf(127, 0, 0, 1)) }.getOrNull()
        return (listOfNotNull(InetAddress.getLoopbackAddress(), v4)).distinctBy { it.hostAddress } + lan
    }

    private fun bindOne(a: InetAddress): ServerSocket? {
        repeat(4) { n ->
            try {
                val s = ServerSocket()
                s.reuseAddress = true
                s.bind(java.net.InetSocketAddress(a, LinkProtocol.DEFAULT_PORT), 50)
                android.util.Log.i("KeyPort", "link-bind ok " + a.hostAddress)
                return s
            } catch (e: Throwable) {
                android.util.Log.w("KeyPort", "link-bind FAILED " + a.hostAddress + " try " + n + ": " + e.message)
                try { Thread.sleep(150) } catch (_: InterruptedException) { }
            }
        }
        return null
    }

    fun start(access: String = roomAccess) {
        if (running) { say(); return }
        roomAccess = access
        val addrs = listenAddresses()
        bindAddrs = addrs
        running = true
        code = LinkProtocol.newCode()
        openedAt = android.os.SystemClock.uptimeMillis()
        fails = 0; lockedUntil = 0
        val sockets = addrs.mapNotNull { a -> bindOne(a) }
        if (sockets.none { it.inetAddress.isLoopbackAddress }) android.util.Log.w("KeyPort", "link-bind: no loopback listener")
        if (sockets.isEmpty()) { running = false; ui.post { onState("Could not open the room on this network") }; return }
        servers = sockets
        advertise(sockets.first().localPort)
        say()
        for (srv in sockets) {
            Thread({
                try {
                    while (running) {
                        val s = runCatching { srv.accept() }.getOrNull() ?: break
                        onClient(s)
                    }
                } catch (_: Throwable) { }
            }, "link-host-accept").start()
        }
        poll()
        pollImage()
    }

    private fun say() {
        val n = clients.size
        val access = if (roomAccess == LinkProtocol.ACCESS_FULL) "Project (same screen as host)" else "Terminal"
        val msg = if (n > 0) "Room $code: $n device(s) linked" else "Room code: $code - new devices join $access (waiting)"
        ui.post { onState(msg) }
    }

    private fun fail(s: Socket, w: java.io.DataOutputStream, reason: String) {
        runCatching { LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO_FAIL, LinkProtocol.encodeText(reason)) }
        runCatching { s.close() }
    }

    private fun onClient(s: Socket) {
        Thread({
            val w = LinkProtocol.writer(s.getOutputStream())
            try {
                val r = LinkProtocol.reader(s.getInputStream())
                val (t, payload) = LinkProtocol.readFrame(r)
                val now = android.os.SystemClock.uptimeMillis()
                val (_, clientPub) = if (t == LinkProtocol.T_HELLO) LinkProtocol.decodeHello(payload) else "" to ""
                when {
                    t != LinkProtocol.T_HELLO -> fail(s, w, "pairing code expected")
                    now < lockedUntil -> fail(s, w, "too many attempts - try again in a minute")
                    now - openedAt > 10 * 60 * 1000 -> fail(s, w, "room code expired - ask the host to reopen the room")
                    clientPub.isEmpty() -> fail(s, w, "handshake incomplete")
                    else -> {
                        // Ephemeral ECDH; the HMAC then binds the pairing code into the session key.
                        val kp = LinkCrypto.newKeyPair()
                        val hostPub = LinkCrypto.pubB64(kp)
                        val key = LinkCrypto.sessionKey(kp, clientPub)
                        val c = Client(nextId.getAndIncrement(), s, null, roomAccess, "device ${nextId.get() - 1}")
                        LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO_OK, LinkProtocol.encodeHelloOk(c.level, android.os.Build.MODEL ?: "editor phone", hostPub))
                        s.soTimeout = 5000
                        val (at, authPayload) = LinkProtocol.readFrame(r)
                        val expect = LinkCrypto.confirm(key, "client", code, clientPub, hostPub)
                        if (at != LinkProtocol.T_AUTH || !authPayload.contentEquals(expect)) {
                            val n2 = android.os.SystemClock.uptimeMillis()
                            fails++
                            if (fails >= 5) { fails = 0; lockedUntil = n2 + 60_000 }
                            runCatching { s.close() }
                            return@Thread
                        }
                        LinkProtocol.writeFrame(w, LinkProtocol.T_AUTH, LinkCrypto.confirm(key, "host", code, clientPub, hostPub))
                        s.soTimeout = 0
                        c.secure = LinkCrypto.Secure(w, r, key, true)
                        clients[c.id] = c
                        lastSent = null; imageDirty = true
                        ui.post { pane()?.linkInputReset() }   // a new session starts on a character boundary
                        say()
                        readLoop(c)
                    }
                }
            } catch (e: Throwable) { android.util.Log.w("KeyPort", "link-host onClient ended: " + e.javaClass.simpleName + " " + e.message); runCatching { s.close() } }
        }, "link-host-client").start()
    }

    private fun readLoop(c: Client) {
        val sec = c.secure ?: return
        try {
            while (running) {
                val (t, payload) = sec.readFrame()
                when (t) {
                    LinkProtocol.T_KEY -> ui.post { pane()?.linkInput(payload) }
                    LinkProtocol.T_RESIZE -> {
                        val (cc, rr) = LinkProtocol.decodeResize(payload)
                        ui.post { pane()?.linkResize(cc, rr) }
                    }
                    LinkProtocol.T_TOUCH -> if (c.level == LinkProtocol.ACCESS_FULL) {
                        val (a, x, y) = LinkProtocol.decodeTouch(payload)
                        ui.post { mirror?.touch(a, x, y) }
                    }
                    LinkProtocol.T_KEYEV -> if (c.level == LinkProtocol.ACCESS_FULL) {
                        val (a, k, m) = LinkProtocol.decodeKeyEv(payload)
                        ui.post { mirror?.key(a, k, m) }
                    }
                    LinkProtocol.T_TEXT -> if (c.level == LinkProtocol.ACCESS_FULL) {
                        val t = LinkProtocol.decodeText(payload)
                        ui.post { mirror?.text(t) }
                    }
                    LinkProtocol.T_LIST -> fileOp(c, LinkProtocol.T_LIST_RES, payload) { path -> io.list(path) }
                    LinkProtocol.T_READ -> fileOp(c, LinkProtocol.T_READ_RES, payload) { path -> io.read(path) }
                    LinkProtocol.T_WRITE -> {
                        val (path, body) = LinkProtocol.decodePathBody(payload)
                        fileOp(c, LinkProtocol.T_WRITE_RES, LinkProtocol.encodeText(path)) { p -> io.write(p, body) }
                    }
                    LinkProtocol.T_PING -> send.execute { runCatching { sec.writeFrame(LinkProtocol.T_PONG, ByteArray(0)) } }
                    LinkProtocol.T_BYE -> { dropClient(c); return }
                    else -> { }
                }
            }
        } catch (e: Throwable) { android.util.Log.w("KeyPort", "link-host readLoop ended: " + e.javaClass.simpleName + " " + e.message) }
        dropClient(c)
    }

    /** File frames are full-access only, enforced here on the host on every request; work runs off the socket thread. */
    private fun fileOp(c: Client, resType: Int, payload: ByteArray, op: (String) -> String) {
        val path = LinkProtocol.decodePathBody(payload).first
        fileIo.execute {
            val body = if (c.level != LinkProtocol.ACCESS_FULL) "!this device is terminal-only"
                else runCatching { op(path) }.getOrElse { "!error: ${it.javaClass.simpleName}" }
            val sec = c.secure ?: return@execute
            send.execute {
                runCatching { sec.writeFrame(resType, LinkProtocol.encodePathBody(path, body)) }
                    .onFailure { dropClient(c) }
            }
        }
    }

    private fun dropClient(c: Client) {
        if (clients.remove(c.id) == null) return
        runCatching { c.sock.close() }
        lastSent = null
        // The stream that was mid-character is over: drop its half character before another session can continue it.
        if (clients.isEmpty()) ui.post { pane()?.linkInputReset() }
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
                        if (c.level == LinkProtocol.ACCESS_FULL) continue   // Project guests see the host window instead
                        val sec = c.secure ?: continue
                        send.execute { runCatching { sec.writeFrame(LinkProtocol.T_SCREEN, frame) }.onFailure { dropClient(c) } }
                    }
                }
            }
            poll()
        }, 160)
    }

    /** Project mode: about three times a second, draw the host window, JPEG it off the UI thread, send only when it changed. */
    private val imageFailLogged = HashSet<String>()

    private fun pollImage() {
        if (!running) return
        ui.postDelayed({
            if (!running) return@postDelayed
            val m = mirror
            if (m != null && clients.values.any { it.level == LinkProtocol.ACCESS_FULL }) {
                val bmp = runCatching { m.snapshot(720) }.getOrNull()
                if (bmp != null) fileIo.execute {
                    try {
                        val bo = java.io.ByteArrayOutputStream()
                        bmp.compress(android.graphics.Bitmap.CompressFormat.JPEG, 60, bo)
                        bmp.recycle()
                        val bytes = bo.toByteArray()
                        val h = java.util.Arrays.hashCode(bytes)
                        if (bytes.size < LinkProtocol.MAX_FRAME - 64 && (imageDirty || h != lastImageHash)) {
                            imageDirty = false; lastImageHash = h
                            for (c in clients.values) {
                                if (c.level != LinkProtocol.ACCESS_FULL) continue
                                val sec = c.secure ?: continue
                                send.execute { runCatching { sec.writeFrame(LinkProtocol.T_IMAGE, bytes) }.onFailure { dropClient(c) } }
                            }
                        }
                    } catch (t: Throwable) {
                        // A DROPPED FRAME LEAVES THE LAST ONE ON THE GUEST'S SCREEN, so a relay that fails every frame
                        // looks exactly like a host that stopped drawing. One line per distinct cause, not per frame.
                        val key = t.javaClass.simpleName + ": " + t.message
                        if (imageFailLogged.add(key)) android.util.Log.w("KeyPort", "link.image relay failed " + key, t)
                    }
                }
            }
            pollImage()
        }, 300)
    }

    private fun advertise(port: Int) {
        val nm = ctx.getSystemService(Context.NSD_SERVICE) as? NsdManager ?: return
        registration?.let { runCatching { nm.unregisterService(it) } }
        registration = null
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
            c.secure?.let { sec -> send.execute { runCatching { sec.writeFrame(LinkProtocol.T_BYE, ByteArray(0)) } } }
            runCatching { c.sock.close() }
        }
        clients.clear()
        for (srv in servers) runCatching { srv.close() }
        servers = emptyList()
        registration?.let { runCatching { (ctx.getSystemService(Context.NSD_SERVICE) as? NsdManager)?.unregisterService(it) } }
        registration = null
        ui.post { onState("Room closed") }
    }
}

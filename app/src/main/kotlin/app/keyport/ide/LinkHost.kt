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
import java.util.concurrent.Executors

/**
 * Host half of the two-phone link, always the editor phone: it holds the project, files, storage and the
 * terminal PTY. It advertises a service named keyport-<6-digit code> over NSD, accepts one terminal phone
 * at a time, mirrors the active terminal screen to it and feeds that phone's keys into the active session.
 */
class LinkHost(
    private val ctx: Context,
    private val pane: () -> TerminalPane?,
    private val onState: (String) -> Unit,
) {
    @Volatile var code = LinkProtocol.newCode()
        private set
    @Volatile var running = false
        private set
    @Volatile var linked = false
        private set
    @Volatile private var server: ServerSocket? = null
    @Volatile private var client: Socket? = null
    @Volatile private var clientOut: DataOutputStream? = null
    private var registration: NsdManager.RegistrationListener? = null
    private var lastSent: LinkProtocol.Screen? = null
    private val send = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())

    fun start() {
        if (running) { say(); return }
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
        val msg = if (linked) "Terminal phone linked" else "Second-screen pairing code: $code (waiting for the terminal phone)"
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
                    linked -> {
                        LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO_FAIL, LinkProtocol.encodeText("a terminal phone is already linked")); s.close()
                    }
                    else -> {
                        client = s; clientOut = w; linked = true; lastSent = null
                        LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO_OK, LinkProtocol.encodeText(android.os.Build.MODEL ?: "editor phone"))
                        say()
                        readLoop(s, r)
                    }
                }
            } catch (_: Throwable) { runCatching { s.close() } }
        }, "link-host-client").start()
    }

    private fun readLoop(s: Socket, r: DataInputStream) {
        try {
            while (running) {
                val (t, payload) = LinkProtocol.readFrame(r)
                when (t) {
                    LinkProtocol.T_KEY -> ui.post { pane()?.linkInput(payload) }
                    LinkProtocol.T_RESIZE -> {
                        val (c, rr) = LinkProtocol.decodeResize(payload)
                        ui.post { pane()?.linkResize(c, rr) }
                    }
                    LinkProtocol.T_PING -> clientOut?.let { o -> send.execute { runCatching { LinkProtocol.writeFrame(o, LinkProtocol.T_PONG, ByteArray(0)) } } }
                    LinkProtocol.T_BYE -> { dropClient(); return }
                    else -> { }
                }
            }
        } catch (_: Throwable) { }
        dropClient()
    }

    private fun dropClient() {
        if (!linked && client == null) return
        linked = false
        runCatching { client?.close() }
        client = null; clientOut = null; lastSent = null
        say()
    }

    /** Push the active terminal screen to the linked phone about six times a second, only when it changed. */
    private fun poll() {
        if (!running) return
        ui.postDelayed({
            if (!running) return@postDelayed
            val w = clientOut
            if (w != null) {
                val scr = pane()?.linkScreen()
                    ?: LinkProtocol.Screen(80, 24, 0, 0, "KeyPort", listOf("Open a terminal on the editor phone", "and this phone becomes its screen."))
                val last = lastSent
                if (last == null || !scr.sameText(last) || scr.cols != last.cols || scr.rows != last.rows) {
                    lastSent = scr
                    send.execute { runCatching { LinkProtocol.writeFrame(w, LinkProtocol.T_SCREEN, LinkProtocol.encodeScreen(scr)) }.onFailure { dropClient() } }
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
        dropClient()
        runCatching { server?.close() }
        server = null
        registration?.let { runCatching { (ctx.getSystemService(Context.NSD_SERVICE) as? NsdManager)?.unregisterService(it) } }
        registration = null
        ui.post { onState("Second-screen pairing off") }
    }
}

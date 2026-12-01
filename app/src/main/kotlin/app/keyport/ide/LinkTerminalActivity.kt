package app.keyport.ide

import android.app.Activity
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import java.io.DataOutputStream
import java.net.Socket
import java.util.concurrent.Executors

/**
 * The terminal-only phone of the two-phone link. It discovers the editor phone by the 6-digit pairing
 * code over NSD, links, and becomes a fullscreen terminal screen: every key goes to the host PTY and
 * the host's screen frames are drawn here. Reconnects automatically while it is open.
 */
class LinkTerminalActivity : Activity() {
    private val ui = Handler(Looper.getMainLooper())
    private val send = Executors.newSingleThreadExecutor()
    @Volatile private var secure: LinkCrypto.Secure? = null
    @Volatile private var socket: Socket? = null
    @Volatile private var running = true
    @Volatile private var linked = false
    private var discovery: NsdManager.DiscoveryListener? = null
    private var termView: LinkTermView? = null
    private var statusView: TextView? = null
    private var access = LinkProtocol.ACCESS_TERMINAL
    private var filesHandler: ((Int, String, String) -> Unit)? = null
    private var code = ""
    private var multicastLock: android.net.wifi.WifiManager.MulticastLock? = null
    private var cols = 80
    private var rows = 24

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showPairing("Enter the 6-digit code shown on the editor phone")
    }

    // ---------------- pairing UI ----------------

    private fun showPairing(status: String) {
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(0xFF1E1F22.toInt())
            val pad = (24 * resources.displayMetrics.density).toInt()
            setPadding(pad, pad * 2, pad, pad)
        }
        val title = TextView(this).apply { text = "KeyPort Terminal"; textSize = 20f; setTextColor(0xFFFFFFFF.toInt()) }
        val statusTv = TextView(this).apply { text = status; textSize = 13f; setTextColor(0xFF9DA0A8.toInt()); setPadding(0, 24, 0, 24) }
        statusView = statusTv
        val field = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_NUMBER
            hint = "123456"; setHintTextColor(0xFF6B6E73.toInt()); setTextColor(0xFFFFFFFF.toInt())
            setText(code)
        }
        // Connection type: Wi-Fi discovery, a USB cable (tethering), or the coming relay server.
        val group = android.widget.RadioGroup(this).apply { orientation = android.widget.RadioGroup.VERTICAL }
        val wifi = android.widget.RadioButton(this).apply { text = "Same Wi-Fi network"; textSize = 13f; setTextColor(0xFFDFE1E5.toInt()); id = 1 }
        val usb = android.widget.RadioButton(this).apply { text = "USB cable (USB tethering)"; textSize = 13f; setTextColor(0xFFDFE1E5.toInt()); id = 2 }
        val remote = android.widget.RadioButton(this).apply { text = "Remote server (coming with the KeyPort server)"; textSize = 13f; setTextColor(0xFF6B6E73.toInt()); id = 3 }
        group.addView(wifi); group.addView(usb); group.addView(remote)
        group.check(1)
        val button = Button(this).apply { text = "Link" }
        button.setOnClickListener {
            code = field.text.toString().trim()
            if (code.length != 6) { statusTv.text = "The code is 6 digits"; return@setOnClickListener }
            when (group.checkedRadioButtonId) {
                2 -> startUsb()
                3 -> statusTv.text = "Coming with the KeyPort server. The same end-to-end encryption will run through it - the server never sees your data."
                else -> { statusTv.text = "Looking for the editor phone..."; discover() }
            }
        }
        layout.addView(title); layout.addView(statusTv); layout.addView(field); layout.addView(group); layout.addView(button)
        setContentView(layout)
    }

    private fun status(s: String) { ui.post { statusView?.text = s } }

    // ---------------- discovery + connect ----------------

    private fun discover() {
        if (multicastLock == null) {
            @Suppress("DEPRECATION")
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
            @Suppress("DEPRECATION")
            multicastLock = wm?.createMulticastLock("keyport-link")?.apply { setReferenceCounted(true); runCatching { acquire() } }
        }
        val nm = getSystemService(Context.NSD_SERVICE) as? NsdManager
        if (nm == null) { status("Network discovery unavailable"); return }
        stopDiscovery()
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(t: String) { }
            override fun onDiscoveryStopped(t: String) { }
            override fun onStartDiscoveryFailed(t: String, err: Int) { status("Discovery failed ($err)") }
            override fun onStopDiscoveryFailed(t: String, err: Int) { }
            override fun onServiceLost(info: NsdServiceInfo) {
                if (info.serviceName == "keyport-$code") { linked = false; status("Link lost, reconnecting..."); reconnectSoon() }
            }
            override fun onServiceFound(info: NsdServiceInfo) {
                if (info.serviceName != "keyport-$code") return
                @Suppress("DEPRECATION")
                nm.resolveService(info, object : NsdManager.ResolveListener {
                    override fun onResolveFailed(i: NsdServiceInfo, err: Int) { status("Resolve failed ($err)") }
                    override fun onServiceResolved(i: NsdServiceInfo) {
                        stopDiscovery()
                        connect(i.host.hostAddress ?: return status("No address"), i.port)
                    }
                })
            }
        }
        discovery = listener
        runCatching { nm.discoverServices(LinkProtocol.SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener) }
    }

    private fun stopDiscovery() {
        discovery?.let { runCatching { (getSystemService(Context.NSD_SERVICE) as? NsdManager)?.stopServiceDiscovery(it) } }
        discovery = null
    }

    private fun connect(host: String, port: Int) {
        Thread({
            try {
                val s = Socket(host, port)
                val w = LinkProtocol.writer(s.getOutputStream())
                val r = LinkProtocol.reader(s.getInputStream())
                // Ephemeral ECDH handshake; the HMAC proof binds the pairing code into the session key.
                val kp = LinkCrypto.newKeyPair()
                val myPub = LinkCrypto.pubB64(kp)
                LinkProtocol.writeFrame(w, LinkProtocol.T_HELLO, LinkProtocol.encodeHello(myPub))
                val (t, payload) = LinkProtocol.readFrame(r)
                when (t) {
                    LinkProtocol.T_HELLO_OK -> {
                        val (level, name, hostPub) = LinkProtocol.decodeHelloOk(payload)
                        val key = LinkCrypto.sessionKey(kp, hostPub)
                        LinkProtocol.writeFrame(w, LinkProtocol.T_AUTH, LinkCrypto.confirm(key, "client", code, myPub, hostPub))
                        val (at, authPayload) = try { LinkProtocol.readFrame(r) } catch (e: java.io.IOException) {
                            runCatching { s.close() }
                            status("Wrong code. Check the 6 digits on the editor phone.")
                            return@Thread
                        }
                        val expect = LinkCrypto.confirm(key, "host", code, myPub, hostPub)
                        if (at != LinkProtocol.T_AUTH || !authPayload.contentEquals(expect)) {
                            s.close()
                            status("The editor phone failed verification - not linking")
                            return@Thread
                        }
                        socket = s; secure = LinkCrypto.Secure(w, r, key, false); linked = true
                        access = level
                        ui.post { showTerminal(name) }
                        readLoop(s)
                    }
                    else -> {
                        s.close()
                        status("Not linked: " + LinkProtocol.decodeText(payload))
                    }
                }
            } catch (e: Throwable) {
                status("Could not reach the editor phone (${e.javaClass.simpleName})")
                reconnectSoon()
            }
        }, "link-client-connect").start()
    }

    /** USB cable: the editor phone USB-tethers; its address is this phone's gateway on that link. */
    private fun startUsb() {
        status("Plug the USB cable and turn on USB tethering on the editor phone - connecting automatically...")
        Thread({
            runCatching {
                var tries = 0
                while (running && !linked && tries < 150) {
                    val gw = runCatching { LinkConnectors.usbGateway(this) }.getOrNull()
                    if (gw != null) { connect(gw, LinkProtocol.DEFAULT_PORT); return@Thread }
                    Thread.sleep(2000)
                    tries++
                }
                if (running && !linked) status("No USB tethering link found. Check the cable and that USB tethering is on.")
            }
        }, "link-usb").start()
    }

    private fun reconnectSoon() {
        if (!running) return
        ui.postDelayed({ if (running && !linked && code.length == 6) { status("Reconnecting..."); discover() } }, 2000)
    }

    private fun readLoop(s: Socket) {
        val sec = secure ?: return
        try {
            while (running) {
                val (t, payload) = sec.readFrame()
                when (t) {
                    LinkProtocol.T_SCREEN -> {
                        val scr = LinkProtocol.decodeScreen(payload)
                        ui.post { termView?.setScreen(scr) }
                    }
                    LinkProtocol.T_PING -> send.execute { runCatching { sec.writeFrame(LinkProtocol.T_PONG, ByteArray(0)) } }
                    LinkProtocol.T_LIST_RES, LinkProtocol.T_READ_RES, LinkProtocol.T_WRITE_RES -> {
                        val (path, body) = LinkProtocol.decodePathBody(payload)
                        val h = filesHandler
                        if (h != null) ui.post { h(t, path, body) }
                    }
                    LinkProtocol.T_BYE -> throw java.io.EOFException("host said bye")
                    else -> { }
                }
            }
        } catch (_: Throwable) { }
        linked = false
        runCatching { s.close() }
        socket = null; secure = null
        ui.post {
            if (running) {
                showPairing("Link lost. Reconnecting with the same code...")
                reconnectSoon()
            }
        }
    }

    // ---------------- terminal UI ----------------

    private fun showTerminal(hostName: String) {
        val v = LinkTermView(this) { b ->
            val o = secure ?: return@LinkTermView
            send.execute { runCatching { o.writeFrame(LinkProtocol.T_KEY, b) } }
        }
        termView = v
        if (access == LinkProtocol.ACCESS_FULL) { showFullShell(v, hostName); return }
        setContentView(v)
        v.isFocusable = true; v.isFocusableInTouchMode = true
        v.requestFocus()
        v.post {
            cols = (v.width / v.charW).toInt().coerceIn(20, 400)
            rows = (v.height / v.lineH).toInt().coerceIn(6, 200)
            val o = secure ?: return@post
            send.execute { runCatching { o.writeFrame(LinkProtocol.T_RESIZE, LinkProtocol.encodeResize(cols, rows)) } }
        }
        android.widget.Toast.makeText(this, "Linked to $hostName (" + (if (access == LinkProtocol.ACCESS_FULL) "full access" else "terminal only") + ")", android.widget.Toast.LENGTH_SHORT).show()
    }

    // ---------------- full-access mode: the shared project on this phone ----------------

    /** Full access: a top bar switches between the host's terminal and the shared project's files. */
    private fun showFullShell(termV: View, hostName: String) {
        val root = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xFF1E1F22.toInt()) }
        val bar = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; setBackgroundColor(0xFF252629.toInt()) }
        val filesBtn = Button(this).apply { text = "Files" }
        val termBtn = Button(this).apply { text = "Terminal" }
        bar.addView(termBtn); bar.addView(filesBtn)
        val body = android.widget.FrameLayout(this)
        root.addView(bar, LinearLayout.LayoutParams(-1, -2))
        root.addView(body, LinearLayout.LayoutParams(-1, 0, 1f))
        val filesView = LinkFilesView(filesBtn)
        termBtn.setOnClickListener { body.removeAllViews(); body.addView(termV); termV.requestFocus() }
        filesBtn.setOnClickListener { body.removeAllViews(); body.addView(filesView.root); filesView.open("") }
        body.addView(termV)
        setContentView(root)
        termV.post { termV.requestFocus() }
        android.widget.Toast.makeText(this, "Linked to $hostName (full access)", android.widget.Toast.LENGTH_SHORT).show()
    }

    /** Project files browser/editor for full-access devices. */
    private inner class LinkFilesView(back: View) {
        val root = LinearLayout(this@LinkTerminalActivity).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xFF1E1F22.toInt()) }
        private val pathLabel = TextView(this@LinkTerminalActivity).apply { textSize = 12f; setTextColor(0xFF9DA0A8.toInt()); setPadding(16, 8, 16, 4) }
        private val list = android.widget.ListView(this@LinkTerminalActivity)
        private var path = ""
        private var entries = listOf<Pair<Boolean, String>>()  // isDir, name

        init {
            val head = LinearLayout(this@LinkTerminalActivity).apply { orientation = LinearLayout.HORIZONTAL }
            val up = Button(this@LinkTerminalActivity).apply { text = ".."; setOnClickListener { open(path.substringBeforeLast('/', "")) } }
            head.addView(up)
            root.addView(head, LinearLayout.LayoutParams(-1, -2))
            root.addView(pathLabel, LinearLayout.LayoutParams(-1, -2))
            root.addView(list, LinearLayout.LayoutParams(-1, 0, 1f))
            list.setOnItemClickListener { _, _, i, _ ->
                val (isDir, name) = entries.getOrNull(i) ?: return@setOnItemClickListener
                val sub = if (path.isEmpty()) name else "$path/$name"
                if (isDir) open(sub) else readFile(sub)
            }
            filesHandler = { t, p, body ->
                if (t == LinkProtocol.T_LIST_RES && p == path) {
                    if (body.startsWith("!")) pathLabel.text = body
                    else {
                        entries = body.lines().filter { it.length > 2 }.map { (it[0] == 'd') to it.substring(2) }
                        list.adapter = android.widget.ArrayAdapter(this@LinkTerminalActivity, android.R.layout.simple_list_item_1,
                            entries.map { (d, n) -> if (d) "\u25B8 $n/" else n })
                    }
                } else if (t == LinkProtocol.T_READ_RES) {
                    val (fp, content) = p to body
                    if (content.startsWith("!")) pathLabel.text = content else showEditor(fp, content)
                } else if (t == LinkProtocol.T_WRITE_RES) {
                    android.widget.Toast.makeText(this@LinkTerminalActivity, if (body == "ok") "Saved $p" else body, android.widget.Toast.LENGTH_SHORT).show()
                }
            }
        }

        fun open(p: String) {
            path = p
            pathLabel.text = "/" + p
            val o = secure ?: return
            send.execute { runCatching { o.writeFrame(LinkProtocol.T_LIST, LinkProtocol.encodeText(p)) } }
        }

        private fun readFile(p: String) {
            pathLabel.text = "/$p (loading...)"
            val o = secure ?: return
            send.execute { runCatching { o.writeFrame(LinkProtocol.T_READ, LinkProtocol.encodeText(p)) } }
        }

        private fun showEditor(p: String, content: String) {
            val ed = EditText(this@LinkTerminalActivity).apply {
                setText(content); typeface = Fonts.mono(this@LinkTerminalActivity); textSize = 13f
                setTextColor(0xFFDFE1E5.toInt()); setBackgroundColor(0xFF1E1F22.toInt()); gravity = android.view.Gravity.TOP
            }
            val save = Button(this@LinkTerminalActivity).apply {
                text = "Save"
                setOnClickListener {
                    val o = secure ?: return@setOnClickListener
                    val body = ed.text.toString()
                    send.execute { runCatching { o.writeFrame(LinkProtocol.T_WRITE, LinkProtocol.encodePathBody(p, body)) } }
                }
            }
            val wrap = LinearLayout(this@LinkTerminalActivity).apply {
                orientation = LinearLayout.VERTICAL
                addView(save, LinearLayout.LayoutParams(-2, -2))
                addView(android.widget.ScrollView(this@LinkTerminalActivity).apply { addView(ed) }, LinearLayout.LayoutParams(-1, 0, 1f))
            }
            root.removeAllViews()
            root.addView(wrap, LinearLayout.LayoutParams(-1, -1))
        }
    }

    override fun onDestroy() {
        running = false
        stopDiscovery()
        secure?.let { o -> send.execute { runCatching { o.writeFrame(LinkProtocol.T_BYE, ByteArray(0)) } } }
        runCatching { socket?.close() }
        send.shutdown()
        runCatching { multicastLock?.let { if (it.isHeld) it.release() } }
        multicastLock = null
        super.onDestroy()
    }
}

/** The terminal phone's screen: draws the host's screen frames and turns keys into byte frames. */
class LinkTermView(ctx: Context, private val sink: (ByteArray) -> Unit) : View(ctx) {
    private var screen: LinkProtocol.Screen? = null
    private val paint = Paint().apply {
        color = 0xFFDFE1E5.toInt()
        textSize = 14f * ctx.resources.displayMetrics.scaledDensity
        typeface = Fonts.mono(ctx)
        isAntiAlias = true
    }
    private val cursorPaint = Paint().apply { color = 0x66FFFFFF }
    val charW = paint.measureText("M").coerceAtLeast(1f)
    val lineH = paint.fontSpacing.coerceAtLeast(1f)

    init { setBackgroundColor(0xFF1E1F22.toInt()) }

    fun setScreen(s: LinkProtocol.Screen) { screen = s; invalidate() }

    override fun onDraw(c: Canvas) {
        super.onDraw(c)
        val s = screen ?: run {
            c.drawText("Linked. Waiting for the editor phone's terminal...", 12f, lineH + 12f, paint)
            return
        }
        var y = lineH
        for (line in s.lines) {
            if (y > height + lineH) break
            c.drawText(line, 0f, y, paint)
            y += lineH
        }
        if (s.cursorRow in s.lines.indices) {
            val cx = s.cursorCol * charW
            val cy = s.cursorRow * lineH
            c.drawRect(cx, cy, cx + charW, cy + lineH, cursorPaint)
        }
    }

    private fun send(s: String) = sink(s.toByteArray(Charsets.UTF_8))

    override fun onKeyDown(kc: Int, ev: KeyEvent): Boolean {
        val ctrl = ev.isCtrlPressed
        if (ctrl && kc in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z) {
            send(String(byteArrayOf((kc - KeyEvent.KEYCODE_A + 1).toByte())))
            return true
        }
        when (kc) {
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> send("\r")
            KeyEvent.KEYCODE_DEL -> send("\u007f")
            KeyEvent.KEYCODE_DPAD_UP -> send("\u001b[A")
            KeyEvent.KEYCODE_DPAD_DOWN -> send("\u001b[B")
            KeyEvent.KEYCODE_DPAD_RIGHT -> send("\u001b[C")
            KeyEvent.KEYCODE_DPAD_LEFT -> send("\u001b[D")
            KeyEvent.KEYCODE_MOVE_HOME -> send("\u001b[H")
            KeyEvent.KEYCODE_MOVE_END -> send("\u001b[F")
            KeyEvent.KEYCODE_TAB -> send("\t")
            KeyEvent.KEYCODE_ESCAPE -> send("\u001b")
            KeyEvent.KEYCODE_PAGE_UP -> send("\u001b[5~")
            KeyEvent.KEYCODE_PAGE_DOWN -> send("\u001b[6~")
            else -> {
                val u = ev.unicodeChar
                if (u > 0) send(String(Character.toChars(u))) else return super.onKeyDown(kc, ev)
            }
        }
        return true
    }

    override fun onCheckIsTextEditor() = true

    override fun onCreateInputConnection(attrs: EditorInfo): InputConnection {
        attrs.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        attrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_FLAG_NO_FULLSCREEN
        return object : BaseInputConnection(this, true) {
            override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean {
                if (text != null && text.isNotEmpty()) send(text.toString())
                return true
            }
            override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
                repeat(beforeLength) { send("\u007f") }
                return true
            }
            override fun sendKeyEvent(ev: KeyEvent): Boolean = onKeyDown(ev.keyCode, ev)
        }
    }
}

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
    private var hostName = ""
    private var mirrorView: LinkMirrorView? = null
    private var code = ""
    private var multicastLock: android.net.wifi.WifiManager.MulticastLock? = null
    private var cols = 80
    private var rows = 24
    // A debuggable build can be pointed at an editor phone by address instead of by discovery, for the
    // two-emulator QA run where multicast NSD cannot cross the two emulator instances.
    private var fixedHost: String? = null
    private var fixedPort = LinkProtocol.DEFAULT_PORT

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Pal.load(this)
        if ((applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            val h = intent?.getStringExtra("kp_link_host")
            if (!h.isNullOrBlank()) {
                fixedHost = h
                fixedPort = intent?.getIntExtra("kp_link_port", LinkProtocol.DEFAULT_PORT) ?: LinkProtocol.DEFAULT_PORT
                val c = intent?.getStringExtra("kp_link_code")?.trim().orEmpty()
                if (c.length == 6) {
                    code = c
                    showPairing("Connecting to $h:$fixedPort ...")
                    connect(h, fixedPort)
                    return
                }
            }
        }
        showPairing("Enter the 6-digit code shown on the editor phone")
    }

    // ---------------- pairing UI ----------------

    private fun showPairing(status: String) {
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Pal.bgI)
            val pad = (24 * resources.displayMetrics.density).toInt()
            setPadding(pad, pad * 2, pad, pad)
        }
        val title = TextView(this).apply { text = "KeyPort Terminal"; textSize = 20f; setTextColor(Pal.hiI) }
        val statusTv = TextView(this).apply { text = status; textSize = 13f; setTextColor(Pal.dimI); setPadding(0, 24, 0, 24) }
        statusView = statusTv
        val field = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_NUMBER
            hint = "123456"; setHintTextColor(Pal.dimI); setTextColor(Pal.hiI)
            setText(code)
        }
        // Connection type: Wi-Fi discovery, a USB cable (tethering), or the coming relay server.
        val group = android.widget.RadioGroup(this).apply { orientation = android.widget.RadioGroup.VERTICAL }
        val wifi = android.widget.RadioButton(this).apply { text = "Same Wi-Fi network"; textSize = 13f; setTextColor(Pal.textI); id = 1 }
        val usb = android.widget.RadioButton(this).apply { text = "USB cable (USB tethering)"; textSize = 13f; setTextColor(Pal.textI); id = 2 }
        val remote = android.widget.RadioButton(this).apply { text = "Remote server (coming with the KeyPort server)"; textSize = 13f; setTextColor(Pal.dimI); id = 3; isEnabled = false }   // not available yet: unselectable
        group.addView(wifi); group.addView(usb); group.addView(remote)
        group.check(1)
        val button = Button(this).apply { text = "Link" }
        button.setOnClickListener {
            code = field.text.toString().trim()
            if (code.length != 6) { statusTv.text = "The code is 6 digits"; return@setOnClickListener }
            when (group.checkedRadioButtonId) {
                2 -> startUsb()
                else -> { statusTv.text = "Looking for the editor phone..."; discover() }
            }
        }
        val exit = Button(this).apply { text = "Close"; setOnClickListener { finish() } }   // on-screen exit (hardware Back also works)
        layout.addView(title); layout.addView(statusTv); layout.addView(field); layout.addView(group); layout.addView(button); layout.addView(exit)
        val scroll = android.widget.ScrollView(this).apply { isFillViewport = true; setBackgroundColor(Pal.bgI); addView(layout) }   // landscape: the form scrolls instead of clipping
        setContentView(scroll)
    }

    private fun status(s: String) { ui.post { statusView?.text = s } }

    // ---------------- discovery + connect ----------------

    private fun discover() {
        fixedHost?.let { connect(it, fixedPort); return }   // QA: address given in the intent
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
                    LinkProtocol.T_IMAGE -> {
                        val bm = android.graphics.BitmapFactory.decodeByteArray(payload, 0, payload.size)
                        if (bm != null) ui.post { mirrorView?.setImage(bm) }
                    }
                    LinkProtocol.T_LEVEL -> {
                        val lv = LinkProtocol.decodeText(payload).trim()
                        if (lv.isNotEmpty() && lv != access) { access = lv; ui.post { showTerminal(hostName) } }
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

    private fun showTerminal(name: String) {
        hostName = name
        if (access == LinkProtocol.ACCESS_FULL) { termView = null; showProject(name); return }
        mirrorView = null
        val v = LinkTermView(this) { b ->
            val o = secure ?: return@LinkTermView
            send.execute { runCatching { o.writeFrame(LinkProtocol.T_KEY, b) } }
        }
        termView = v
        setContentView(v)
        v.isFocusable = true; v.isFocusableInTouchMode = true
        v.requestFocus()
        v.onResize = resize@{ w, h ->
            cols = (w / v.charW).toInt().coerceIn(20, 400)
            rows = (h / v.lineH).toInt().coerceIn(6, 200)
            val o = secure ?: return@resize
            send.execute { runCatching { o.writeFrame(LinkProtocol.T_RESIZE, LinkProtocol.encodeResize(cols, rows)) } }
        }
        android.widget.Toast.makeText(this, "Linked to $name (Terminal)", android.widget.Toast.LENGTH_SHORT).show()
    }

    // ---------------- Project mode: the guest shows the host's whole window and drives it ----------------

    private fun showProject(name: String) {
        val frames = { type: Int, payload: ByteArray ->
            val o = secure
            if (o != null) send.execute { runCatching { o.writeFrame(type, payload) } }
        }
        val v = LinkMirrorView(this,
            { a, x, y -> frames(LinkProtocol.T_TOUCH, LinkProtocol.encodeTouch(a, x, y)) },
            { a, k, m -> frames(LinkProtocol.T_KEYEV, LinkProtocol.encodeKeyEv(a, k, m)) },
            { t -> frames(LinkProtocol.T_TEXT, LinkProtocol.encodeText(t)) })
        mirrorView = v
        val root = android.widget.FrameLayout(this)
        root.addView(v, android.widget.FrameLayout.LayoutParams(-1, -1))
        val kb = android.widget.ImageView(this).apply {
            val kbPath = androidx.core.graphics.PathParser.createPathFromPathData(KpIcons.KEYBOARD_PATH)
            val shape = android.graphics.drawable.ShapeDrawable(android.graphics.drawable.shapes.PathShape(kbPath, 24f, 24f))
            shape.paint.color = 0xFFFFFFFF.toInt(); shape.intrinsicWidth = 64; shape.intrinsicHeight = 64
            setImageDrawable(shape); setBackgroundColor(0x99000000.toInt())
            setPadding(28, 16, 28, 16); contentDescription = "Keyboard"
            setOnClickListener {
                val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager
                v.requestFocus(); imm.toggleSoftInput(android.view.inputmethod.InputMethodManager.SHOW_FORCED, 0)
            }
        }
        root.addView(kb, android.widget.FrameLayout.LayoutParams(-2, -2, android.view.Gravity.BOTTOM or android.view.Gravity.END))
        setContentView(root)
        v.requestFocus()
        android.widget.Toast.makeText(this, "Linked to $name (Project: same screen as the host)", android.widget.Toast.LENGTH_SHORT).show()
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
// BUILT IN CODE, NEVER INFLATED: the sink this view writes into has no XML form (see TerminalPane's note).
@android.annotation.SuppressLint("ViewConstructor")
class LinkTermView(ctx: Context, private val sink: (ByteArray) -> Unit) : View(ctx) {
    private var screen: LinkProtocol.Screen? = null
    private val paint = Paint().apply {
        color = Pal.textI
        textSize = 14f * ctx.resources.displayMetrics.scaledDensity
        typeface = Fonts.mono(ctx)
        isAntiAlias = true
    }
    private val cursorPaint = Paint().apply { color = 0x66FFFFFF }
    val charW = paint.measureText("M").coerceAtLeast(1f)
    val lineH = paint.fontSpacing.coerceAtLeast(1f)

    init { setBackgroundColor(Pal.bgI) }

    /** Rotation keeps the activity alive (configChanges), so size changes arrive here: tell the activity. */
    var onResize: ((Int, Int) -> Unit)? = null
    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (w > 0 && h > 0 && (w != oldw || h != oldh)) onResize?.invoke(w, h)
    }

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

/** Project mode screen: draws the host's window image fit to the view and sends touches (normalized) and keys back to the host. */
// BUILT IN CODE, NEVER INFLATED: the mirror is fed by the host session (see TerminalPane's note).
@android.annotation.SuppressLint("ViewConstructor")
class LinkMirrorView(
    ctx: Context,
    private val sendTouch: (Int, Float, Float) -> Unit,
    private val sendKey: (Int, Int, Int) -> Unit,
    private val sendText: (String) -> Unit,
) : View(ctx) {
    private var bmp: android.graphics.Bitmap? = null
    private val dst = android.graphics.RectF()
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val msg = Paint().apply { color = Pal.textI; textSize = 14f * ctx.resources.displayMetrics.scaledDensity; isAntiAlias = true }
    private var touching = false

    init { setBackgroundColor(0xFF000000.toInt()); isFocusable = true; isFocusableInTouchMode = true }

    fun setImage(b: android.graphics.Bitmap) { bmp = b; invalidate() }

    private fun fit(b: android.graphics.Bitmap) {
        val s = minOf(width.toFloat() / b.width, height.toFloat() / b.height)
        val w = b.width * s; val h = b.height * s
        val l = (width - w) / 2f; val t = (height - h) / 2f
        dst.set(l, t, l + w, t + h)
    }

    override fun onDraw(c: Canvas) {
        super.onDraw(c)
        val b = bmp ?: run { c.drawText("Linked. Waiting for the host screen...", 12f, 48f, msg); return }
        fit(b)
        c.drawBitmap(b, null, dst, paint)
    }

    /**
     * ACCESSIBILITY: THE MIRROR IS A TOUCH-HANDLING VIEW TOO. Lint's ClickableViewAccessibility wants the click action
     * exposed (report 2026-12-27-524622f7, same rule as KpEditor's); the touch forwarding below is unchanged.
     */
    override fun performClick(): Boolean {
        super.performClick()
        return true
    }

    override fun onTouchEvent(e: android.view.MotionEvent): Boolean {
        val b = bmp ?: return true
        fit(b)
        if (dst.width() <= 0f || dst.height() <= 0f) return true
        val nx = (e.x - dst.left) / dst.width(); val ny = (e.y - dst.top) / dst.height()
        when (e.actionMasked) {
            android.view.MotionEvent.ACTION_DOWN -> {
                if (nx < 0f || nx > 1f || ny < 0f || ny > 1f) return true
                touching = true; requestFocus()
                sendTouch(android.view.MotionEvent.ACTION_DOWN, nx, ny)
            }
            android.view.MotionEvent.ACTION_MOVE -> if (touching) sendTouch(android.view.MotionEvent.ACTION_MOVE, nx.coerceIn(0f, 1f), ny.coerceIn(0f, 1f))
            android.view.MotionEvent.ACTION_UP -> if (touching) { performClick(); touching = false; sendTouch(android.view.MotionEvent.ACTION_UP, nx.coerceIn(0f, 1f), ny.coerceIn(0f, 1f)) }
            android.view.MotionEvent.ACTION_CANCEL -> if (touching) { touching = false; sendTouch(android.view.MotionEvent.ACTION_CANCEL, nx.coerceIn(0f, 1f), ny.coerceIn(0f, 1f)) }
        }
        return true
    }

    override fun onKeyDown(kc: Int, ev: KeyEvent): Boolean {
        // Volume keys keep their normal job on the guest phone.
        if (kc == KeyEvent.KEYCODE_BACK || kc == KeyEvent.KEYCODE_VOLUME_UP || kc == KeyEvent.KEYCODE_VOLUME_DOWN) return super.onKeyDown(kc, ev)
        sendKey(KeyEvent.ACTION_DOWN, kc, ev.metaState); return true
    }

    override fun onKeyUp(kc: Int, ev: KeyEvent): Boolean {
        if (kc == KeyEvent.KEYCODE_BACK || kc == KeyEvent.KEYCODE_VOLUME_UP || kc == KeyEvent.KEYCODE_VOLUME_DOWN) return super.onKeyUp(kc, ev)
        sendKey(KeyEvent.ACTION_UP, kc, ev.metaState); return true
    }

    override fun onCheckIsTextEditor() = true

    override fun onCreateInputConnection(attrs: EditorInfo): InputConnection {
        attrs.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        attrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_FLAG_NO_FULLSCREEN
        return object : BaseInputConnection(this, true) {
            override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean {
                if (text != null && text.isNotEmpty()) sendText(text.toString())
                return true
            }
            override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
                repeat(maxOf(beforeLength, 1)) { sendKey(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DEL, 0); sendKey(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_DEL, 0) }
                return true
            }
            override fun sendKeyEvent(ev: KeyEvent): Boolean { sendKey(ev.action, ev.keyCode, ev.metaState); return true }
        }
    }
}

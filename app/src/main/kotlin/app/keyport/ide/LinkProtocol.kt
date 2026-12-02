package app.keyport.ide

import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.EOFException
import java.io.InputStream
import java.io.OutputStream

/**
 * Two-phone link protocol. The editor phone is always the host: it holds the project, the files,
 * the terminal PTY and the storage. The second phone is a terminal-only screen.
 *
 * Pairing is a 6-digit code the host shows; the terminal phone discovers the host over NSD (mDNS)
 * on the local network and proves itself with the code. No QR, no manual addresses.
 *
 * Framing: 4-byte big-endian payload length (including the 1-byte type), 1-byte type, payload.
 */
object LinkProtocol {
    const val SERVICE_TYPE = "_keyport._tcp."
    const val DEFAULT_PORT = 42737
    const val MAX_FRAME = 1_000_000

    const val T_HELLO = 1       // client -> host: ephemeral public key only (the pairing code never travels)
    const val T_HELLO_OK = 2    // host -> client: linked; payload: host device name (utf8)
    const val T_HELLO_FAIL = 3  // host -> client: wrong code or host busy; payload: reason (utf8)
    const val T_KEY = 4         // client -> host: terminal input bytes (utf8 / escape sequences)
    const val T_RESIZE = 5      // client -> host: cols(2) rows(2)
    const val T_SCREEN = 6      // host -> client: screen frame, see Screen
    const val T_PING = 7        // either direction, keepalive; answer with T_PONG
    const val T_PONG = 8
    const val T_BYE = 9         // either direction: clean disconnect
    const val T_LIST = 10       // client -> host: list a project directory; payload: path (utf8, "" = root)
    const val T_LIST_RES = 11   // host -> client: "path\n" + one "d<tab>name" / "f<tab>name" per line, or "!error"
    const val T_READ = 12       // client -> host: read a project file; payload: path
    const val T_READ_RES = 13   // host -> client: "path\ncontent" or "path\n!error"
    const val T_WRITE = 14      // client -> host: write a project file; payload: "path\ncontent"
    const val T_WRITE_RES = 15  // host -> client: "path\nok" or "path\n!error"
    const val T_AUTH = 16       // both directions, plaintext: HMAC proof of session key + pairing code
    const val T_SEC = 17        // both directions: AES-GCM frame; everything after the handshake
    const val T_LEVEL = 18      // host -> client: the device's access level changed; payload: level (utf8)
    const val T_IMAGE = 19      // host -> client (project mode): JPEG of the host's whole window
    const val T_TOUCH = 20      // client -> host (project mode): action(1) x(float, 0..1) y(float, 0..1)
    const val T_KEYEV = 21      // client -> host (project mode): action(1) keyCode(int) metaState(int)
    const val T_TEXT = 22       // client -> host (project mode): typed text (utf8), turned into key events on the host

    /** Access levels a host grants a joining device at pairing; the host can change them per device later. */
    const val ACCESS_TERMINAL = "terminal"  // Terminal: the guest is a fullscreen terminal with full input (default)
    const val ACCESS_FULL = "full"          // Project: the guest sees and drives the host's whole window (same screen as the host)

    /** One terminal screen mirrored from the host to the terminal phone. v1 is text + cursor, colors come later. */
    data class Screen(val cols: Int, val rows: Int, val cursorCol: Int, val cursorRow: Int, val title: String, val lines: List<String>) {
        fun sameText(o: Screen) = lines == o.lines && cursorCol == o.cursorCol && cursorRow == o.cursorRow && title == o.title
    }

    /** The host's half of a pairing: the code it shows and the name it advertises. Pure so it is unit-tested. */
    fun newCode(rand: () -> Int = { (0..999999).random() }): String = "%06d".format(rand() % 1_000_000)

    // ---- framing (I/O) ----

    fun writeFrame(out: DataOutputStream, type: Int, payload: ByteArray) {
        synchronized(out) {
            out.writeInt(payload.size + 1)
            out.writeByte(type)
            out.write(payload)
            out.flush()
        }
    }

    /** Returns (type, payload). Throws EOFException on a clean close, IllegalArgumentException on a corrupt frame. */
    fun readFrame(inp: DataInputStream): Pair<Int, ByteArray> {
        val len = inp.readInt()
        if (len < 1 || len > MAX_FRAME) throw IllegalArgumentException("bad frame length $len")
        val type = inp.readByte().toInt()
        val payload = ByteArray(len - 1)
        inp.readFully(payload)
        return type to payload
    }

    fun writer(o: OutputStream) = DataOutputStream(java.io.BufferedOutputStream(o))
    fun reader(i: InputStream) = DataInputStream(java.io.BufferedInputStream(i))

    // ---- payloads (pure) ----

    /** HELLO payload: only the client's ephemeral public key. The pairing code never travels; it is only an input to the AUTH HMAC. */
    fun encodeHello(clientPub: String) = encodeText("\n" + clientPub)
    fun decodeHello(b: ByteArray): Pair<String, String> {
        val t = decodeText(b)
        val i = t.indexOf('\n')
        return if (i < 0) t.trim() to "" else t.substring(0, i).trim() to t.substring(i + 1).trim()
    }

    fun encodeTouch(action: Int, x: Float, y: Float): ByteArray {
        val o = java.io.ByteArrayOutputStream(9); val w = DataOutputStream(o)
        w.writeByte(action); w.writeFloat(x); w.writeFloat(y); w.flush()
        return o.toByteArray()
    }
    fun decodeTouch(b: ByteArray): Triple<Int, Float, Float> {
        require(b.size >= 9) { "touch needs 9 bytes" }
        val r = DataInputStream(java.io.ByteArrayInputStream(b))
        return Triple(r.readByte().toInt(), r.readFloat(), r.readFloat())
    }
    fun encodeKeyEv(action: Int, keyCode: Int, meta: Int): ByteArray {
        val o = java.io.ByteArrayOutputStream(9); val w = DataOutputStream(o)
        w.writeByte(action); w.writeInt(keyCode); w.writeInt(meta); w.flush()
        return o.toByteArray()
    }
    fun decodeKeyEv(b: ByteArray): Triple<Int, Int, Int> {
        require(b.size >= 9) { "key event needs 9 bytes" }
        val r = DataInputStream(java.io.ByteArrayInputStream(b))
        return Triple(r.readByte().toInt(), r.readInt(), r.readInt())
    }

    fun encodeText(s: String) = s.toByteArray(Charsets.UTF_8)
    fun decodeText(b: ByteArray) = String(b, Charsets.UTF_8)

    /** HELLO_OK payload: the granted access level, the host name, then the host's ephemeral public key. */
    fun encodeHelloOk(level: String, hostName: String, hostPub: String) = encodeText(level + "\n" + hostName + "\n" + hostPub)
    fun decodeHelloOk(b: ByteArray): Triple<String, String, String> {
        val t = decodeText(b)
        val i = t.indexOf('\n')
        if (i < 0) return Triple(ACCESS_TERMINAL, t, "")
        val j = t.indexOf('\n', i + 1)
        if (j < 0) return Triple(t.substring(0, i), t.substring(i + 1), "")
        return Triple(t.substring(0, i), t.substring(i + 1, j), t.substring(j + 1))
    }

    /** "path\nbody" payload used by the file frames. */
    fun encodePathBody(path: String, body: String) = encodeText(path + "\n" + body)
    fun decodePathBody(b: ByteArray): Pair<String, String> {
        val t = decodeText(b)
        val i = t.indexOf('\n')
        return if (i < 0) t to "" else t.substring(0, i) to t.substring(i + 1)
    }

    fun encodeResize(cols: Int, rows: Int): ByteArray =
        byteArrayOf((cols shr 8).toByte(), cols.toByte(), (rows shr 8).toByte(), rows.toByte())

    fun decodeResize(b: ByteArray): Pair<Int, Int> {
        require(b.size >= 4) { "resize needs 4 bytes" }
        return ((b[0].toInt() and 0xFF) shl 8 or (b[1].toInt() and 0xFF)) to
            ((b[2].toInt() and 0xFF) shl 8 or (b[3].toInt() and 0xFF))
    }

    fun encodeScreen(s: Screen): ByteArray {
        val title = s.title.toByteArray(Charsets.UTF_8)
        val body = s.lines.joinToString("\n").toByteArray(Charsets.UTF_8)
        val out = java.io.ByteArrayOutputStream(10 + title.size + body.size)
        val w = DataOutputStream(out)
        w.writeShort(s.cols); w.writeShort(s.rows); w.writeShort(s.cursorCol); w.writeShort(s.cursorRow)
        w.writeShort(title.size); w.write(title)
        w.writeInt(body.size); w.write(body)
        w.flush()
        return out.toByteArray()
    }

    fun decodeScreen(b: ByteArray): Screen {
        val r = DataInputStream(java.io.ByteArrayInputStream(b))
        val cols = r.readShort().toInt(); val rows = r.readShort().toInt()
        val cc = r.readShort().toInt(); val cr = r.readShort().toInt()
        val tl = r.readShort().toInt() and 0xFFFF
        require(tl <= r.available()) { "screen title length past the message end" }
        val title = ByteArray(tl).also { r.readFully(it) }.toString(Charsets.UTF_8)
        val bl = r.readInt()
        require(bl >= 0 && bl <= r.available()) { "screen body length past the message end" }
        val body = ByteArray(bl).also { r.readFully(it) }.toString(Charsets.UTF_8)
        val lines = if (body.isEmpty()) List(rows) { "" } else body.split("\n")
        return Screen(cols, rows, cc, cr, title, lines)
    }
}

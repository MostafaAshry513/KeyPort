package app.keyport.ide

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.io.OutputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * What actually goes down the wire on a keystroke. The subject is the bytes the client writes, not the helper
 * that computes them: a range edit for an ordinary edit, the whole text when the file is replaced.
 */
class IncrementalSyncTest {
    private val uri = "file:///home/qa/KpSync.kt"

    /**
     * A server that answers the handshake when it is asked, and nothing before: a reply sitting in the pipe
     * ahead of the request would be dropped by the client and read as a timeout, at random.
     */
    private class FakeTransport(private val syncKind: Int) : LspTransport {
        val written = ByteArrayOutputStream()
        private val lock = Object()
        private var answered = 0
        private var reply = ByteArray(0)
        private var pos = 0
        @Volatile private var closed = false

        /** Answers any request frame written since the last look. Notifications get no reply. */
        private fun respond() {
            val all = synchronized(written) { written.toByteArray() }
            val inp = ByteArrayInputStream(all)
            var seen = 0
            while (true) {
                val body = LspFraming.read(inp) ?: break
                seen++
                if (seen <= answered) continue
                answered = seen
                val m = LspJson.parse(body) as? Map<*, *> ?: continue
                if (m["method"] != "initialize") continue
                val id = m["id"] ?: continue
                val b = "{\"jsonrpc\":\"2.0\",\"id\":$id,\"result\":{\"capabilities\":{\"textDocumentSync\":$syncKind}}}"
                reply = "Content-Length: ${b.toByteArray().size}\r\n\r\n$b".toByteArray()
                pos = 0
            }
        }

        override val input: InputStream = object : InputStream() {
            override fun read(): Int {
                while (!closed) {
                    synchronized(lock) {
                        if (pos >= reply.size) respond()
                        if (pos < reply.size) return reply[pos++].toInt() and 0xFF
                    }
                    Thread.sleep(2)
                }
                return -1
            }
        }

        override val output: OutputStream get() = written
        override fun close() { closed = true }
    }

    private fun frames(t: FakeTransport): List<Map<*, *>> {
        val out = ArrayList<Map<*, *>>()
        val inp = ByteArrayInputStream(t.written.toByteArray())
        while (true) {
            val body = LspFraming.read(inp) ?: break
            (LspJson.parse(body) as? Map<*, *>)?.let { out.add(it) }
        }
        return out
    }

    private fun changes(t: FakeTransport): List<Map<*, *>> = frames(t)
        .filter { it["method"] == "textDocument/didChange" }
        .map { ((it["params"] as Map<*, *>)["contentChanges"] as List<*>).first() as Map<*, *> }

    private fun doc(lines: Int) = buildString {
        for (i in 1..lines) append("fun f$i(a: Int): Int = a * $i + 1\n")
    }

    private data class Harness(val t: FakeTransport, val c: LspClient)

    private fun harness(syncKind: Int = 2): Harness {
        val t = FakeTransport(syncKind)
        val c = LspClient({ t })
        val ok = c.start()
        assertTrue("the handshake must succeed for the row to be about sync: " + c.lastError, ok)
        return Harness(t, c)
    }

    @Test
    fun aKeystrokeSendsARangeNotTheWholeFile() {
        val (t, c) = harness()
        val text = doc(300)
        c.didOpen(uri, "kotlin", 1, text)

        val edited = text.replace("fun f150(a: Int): Int = a * 150 + 1", "fun f150(a: Int): Int = a * 150 + 12")
        val before = t.written.size()
        c.sync(uri, 2, edited)

        val change = changes(t).last()
        assertNotNull("an ordinary edit must go as a range, not the whole document: $change", change["range"])
        assertEquals("2", change["text"])
        val cost = t.written.size() - before
        assertTrue("one keystroke cost $cost bytes on a ${text.length} character document", cost < 1000)
        assertTrue("the document is much larger than the frame", text.length > 8000)
    }

    @Test
    fun aReplacedFileSendsTheWholeText() {
        val (t, c) = harness()
        c.didOpen(uri, "kotlin", 1, doc(300))

        c.sync(uri, 2, "completely different\ncontent\n")

        val change = changes(t).last()
        assertFalse("a wholesale replacement has no meaningful range: $change", change.containsKey("range"))
        assertEquals("completely different\ncontent\n", change["text"])
    }

    @Test
    fun anUnchangedTextSendsNothing() {
        val (t, c) = harness()
        val text = doc(50)
        c.didOpen(uri, "kotlin", 1, text)
        val before = t.written.size()

        c.sync(uri, 2, text)

        assertEquals("no change, no notification", before, t.written.size())
    }

    @Test
    fun theServersCopyFollowsEveryEdit() {
        val (t, c) = harness()
        var text = doc(80)
        c.didOpen(uri, "kotlin", 1, text)

        var version = 1
        repeat(5) { i ->
            text = text.replace("a * ${10 + i}", "a * ${10 + i}0")
            version++
            c.sync(uri, version, text)
        }

        // Replay what the server was told onto a copy: the client's own bookkeeping must survive the sequence.
        var serverCopy = doc(80)
        for (ch in changes(t)) {
            val r = ch["range"] as? Map<*, *>
            serverCopy = if (r == null) ch["text"] as String else LspClient.applyChange(
                serverCopy,
                TextChange(
                    ((r["start"] as Map<*, *>)["line"] as Number).toInt(),
                    ((r["start"] as Map<*, *>)["character"] as Number).toInt(),
                    ((r["end"] as Map<*, *>)["line"] as Number).toInt(),
                    ((r["end"] as Map<*, *>)["character"] as Number).toInt(),
                    ch["text"] as String,
                ),
            )
        }
        assertEquals("what the server holds must equal what the editor shows", text, serverCopy)
    }

    @Test
    fun aFullSyncServerStillGetsTheWholeText() {
        val (t, c) = harness(syncKind = 1)
        val text = doc(40)
        c.didOpen(uri, "kotlin", 1, text)

        c.sync(uri, 2, text.replace("a * 3", "a * 30"))

        val change = changes(t).last()
        assertFalse("a server that asked for full sync must get full text: $change", change.containsKey("range"))
        assertEquals(text.replace("a * 3", "a * 30"), change["text"])
    }
}

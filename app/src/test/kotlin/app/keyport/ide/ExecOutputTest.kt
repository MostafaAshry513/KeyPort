package app.keyport.ide

import java.io.InputStream
import org.junit.Assert.assertEquals
import org.junit.Test

/** The tail of a remote command's output must survive a channel that reports closed just before it is readable. */
class ExecOutputTest {

    /** Reports zero available bytes for a while, then releases the whole payload at once. */
    private class LateStream(private val payload: ByteArray, private val emptyPolls: Int) : InputStream() {
        private var polls = 0
        private var released = false
        private var pos = 0

        override fun available(): Int {
            if (!released) {
                polls++
                if (polls > emptyPolls) released = true
            }
            return if (released) payload.size - pos else 0
        }

        override fun read(): Int = if (released && pos < payload.size) payload[pos++].toInt() and 0xFF else -1

        override fun read(b: ByteArray, off: Int, len: Int): Int {
            if (!released || pos >= payload.size) return -1
            val n = minOf(len, payload.size - pos)
            System.arraycopy(payload, pos, b, off, n)
            pos += n
            return n
        }
    }

    private fun clock(): () -> Long {
        var t = 0L
        return { t += 40; t }
    }

    @Test
    fun keepsATailThatArrivesAfterTheChannelReportsClosed() {
        val stream = LateStream("KP_OK\n".toByteArray(), emptyPolls = 3)

        val out = ExecOutput.read(stream, { true }, 20_000, 300, clock(), {})

        assertEquals("KP_OK\n", out)
    }

    @Test
    fun returnsEmptyWhenNothingEverArrives() {
        val stream = LateStream(ByteArray(0), emptyPolls = 0)

        val out = ExecOutput.read(stream, { true }, 20_000, 300, clock(), {})

        assertEquals("", out)
    }

    @Test
    fun readsOutputFromAChannelThatIsStillOpen() {
        val stream = LateStream("Kotlin   Ln 3, Col 18\n".toByteArray(), emptyPolls = 0)
        var open = 2

        val out = ExecOutput.read(stream, { open-- <= 0 }, 20_000, 300, clock(), {})

        assertEquals("Kotlin   Ln 3, Col 18\n", out)
    }
}

package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.InputStream

/**
 * Reads a remote command's stdout to the end.
 *
 * A channel can report closed a moment before the last bytes are readable. Treating one empty available() as
 * the end dropped the tail of a successful command, and callers read a dropped tail as "it printed nothing".
 */
object ExecOutput {
    fun read(
        input: InputStream,
        isClosed: () -> Boolean,
        timeoutMs: Long,
        graceMs: Long = 300,
        now: () -> Long = System::currentTimeMillis,
        sleep: (Long) -> Unit = { Thread.sleep(it) },
    ): String {
        val buf = ByteArrayOutputStream()
        val chunk = ByteArray(8192)
        val deadline = now() + timeoutMs
        var closedAt = -1L
        while (true) {
            while (input.available() > 0) { val n = input.read(chunk); if (n < 0) break; buf.write(chunk, 0, n) }
            if (isClosed()) {
                if (closedAt < 0) closedAt = now()
                if (input.available() <= 0 && now() - closedAt >= graceMs) break
            }
            if (now() > deadline) error("remote command timed out after ${timeoutMs / 1000}s")
            sleep(30)
        }
        return buf.toByteArray().toString(Charsets.UTF_8)
    }
}

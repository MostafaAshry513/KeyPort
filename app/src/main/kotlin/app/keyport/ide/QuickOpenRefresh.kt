package app.keyport.ide

/**
 * When the quick-open list is worth re-scanning.
 *
 * Ctrl+P reads `Workspace.files`, a flat list a background scan publishes. That list was built once when the project
 * opened, so a file created afterwards was invisible to quick open for the rest of the session. The palette now asks for
 * a rescan when it opens - but not on every single press: a reader who taps Ctrl+P twice in a second should not start
 * two full walks of a 20000-file folder, and the second walk would only cancel the first at its next loop check.
 *
 * The rule is one line on purpose: rescan when nothing has been scanned yet, or when the last scan started at least
 * [MIN_INTERVAL_MS] ago. A file added inside that window is picked up by the next press, which is the same promise the
 * tree's own Refresh makes.
 */
object QuickOpenRefresh {
    const val MIN_INTERVAL_MS = 1000L

    fun shouldRescan(lastScanAt: Long, now: Long): Boolean = lastScanAt <= 0L || now - lastScanAt >= MIN_INTERVAL_MS
}

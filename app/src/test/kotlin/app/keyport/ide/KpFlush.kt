package app.keyport.ide

import androidx.compose.runtime.snapshots.Snapshot

/**
 * Applies the global snapshot at class start for the compose-rule classes.
 *
 * A background write to a mutableStateOf outside a snapshot is legal and a device applies it within one main-loop
 * turn, because GlobalSnapshotManager's write observer posts sendApplyNotifications to the main handler. Under
 * Robolectric the compose test environment's entry idle at ComposeUiTest.android.kt:326 runs before the activity is
 * launched, and the strategy's drain step (RobolectricIdlingStrategy:66) does not drain the paused looper, so that
 * write is never applied and Snapshot.current.hasPendingChanges() pins the idle until the 60-second policy expires.
 *
 * sendApplyNotifications() is the public call that advances the global snapshot: it hands the old modified set to
 * every registered applyObserver and swaps in a snapshot whose modified is null. It does not author a new pending
 * set, so it cannot throw SnapshotApplyConflictException against DiffView.kt:75's write on the calling thread.
 *
 * The line it prints is the evidence: class, hasPendingChanges before and after, and a wall clock.
 */
internal object KpFlush {
    @JvmStatic
    fun run(name: String) {
        val before = pending()
        var threw: String? = null
        try {
            Snapshot.sendApplyNotifications()
        } catch (e: Throwable) {
            threw = e::class.java.name + ": " + e.message
        }
        val after = pending()
        val line =
            "KPFLUSH class=$name before=$before after=$after wall=${System.currentTimeMillis()}" +
                (threw?.let { " threw=$it" } ?: "")
        println(line)
        // A hung class loses its stdout, so the line also goes to a file the workflow uploads with if: always().
        try {
            val f = java.io.File(System.getenv("GITHUB_WORKSPACE") ?: ".", "arm-status/kp-flush.txt")
            f.parentFile?.mkdirs()
            f.appendText(line + "\n")
        } catch (e: Throwable) {
            println("KPFLUSH_WRITE_FAILED class=$name ${e::class.java.name}: ${e.message}")
        }
    }

    private fun pending(): String = try {
        Snapshot.current.hasPendingChanges().toString()
    } catch (e: Throwable) {
        "THREW(" + e::class.java.name + ")"
    }
}

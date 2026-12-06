package app.keyport.ide

import androidx.compose.runtime.snapshots.Snapshot

/**
 * Applies the global snapshot once per test method, before the compose rules' entry idle.
 *
 * A background write to a mutableStateOf outside a snapshot is legal and a device applies it within one main-loop
 * turn, because a write observer posts sendApplyNotifications to the main handler. Under Robolectric the compose test
 * environment's entry idle at ComposeUiTest.android.kt:326 runs before the activity is launched, and the strategy's
 * drain step (RobolectricIdlingStrategy:66) does not drain the paused looper, so that write is never applied and
 * Snapshot.current.hasPendingChanges() pins the idle until the 60-second policy expires.
 *
 * sendApplyNotifications() is the public call that advances the global snapshot: it hands the old modified set to
 * every registered applyObserver and swaps in a snapshot whose modified is null. It does not author a new pending
 * set, so it cannot throw SnapshotApplyConflictException against DiffView.kt:75's write on the calling thread.
 *
 * Called from KpRobolectricRunner.beforeTest through the sandbox classloader. It returns its line instead of writing
 * a file: the runner is host code and owns arm-status/kp-runner.txt, so the per-method state and the per-method
 * proof of life land in the same artifact and a hung class keeps both.
 */
internal object KpFlush {
    @JvmStatic
    fun run(target: String): String {
        val before = pending()
        var threw: String? = null
        try {
            Snapshot.sendApplyNotifications()
        } catch (e: Throwable) {
            threw = e::class.java.name + ": " + e.message
        }
        val after = pending()
        return "KPFLUSH target=$target before=$before after=$after wall=${System.currentTimeMillis()}" +
            (threw?.let { " threw=$it" } ?: "")
    }

    private fun pending(): String = try {
        Snapshot.current.hasPendingChanges().toString()
    } catch (e: Throwable) {
        "THREW(" + e::class.java.name + ")"
    }
}

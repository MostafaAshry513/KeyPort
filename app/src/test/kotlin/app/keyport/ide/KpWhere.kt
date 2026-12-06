package app.keyport.ide

import androidx.compose.runtime.snapshots.Snapshot

/**
 * Where the global snapshot gets dirtied, printed at each class boundary of the four-class population.
 *
 * Nothing is applied here. The point is to find the first class after which Snapshot.current.hasPendingChanges() is
 * true, because that class is the writer and it decides whether a flush belongs in every compose class or whether one
 * class needs its teardown fixed instead.
 *
 * A line is written to a FILE as well as stdout: a hung class loses its stdout, and arm-status/kp-where.txt is
 * uploaded with if: always().
 */
internal object KpWhere {
    @JvmStatic
    fun probe(tag: String) {
        val line = try {
            val cur = Snapshot.current
            "KPWHERE tag=$tag pendingChanges=${cur.hasPendingChanges()} snapshotId=${cur.id} " +
                "threads=${Thread.getAllStackTraces().size} wall=${System.currentTimeMillis()}"
        } catch (e: Throwable) {
            "KPWHERE tag=$tag THREW ${e::class.java.name}: ${e.message} wall=${System.currentTimeMillis()}"
        }
        println(line)
        try {
            val f = java.io.File(System.getenv("GITHUB_WORKSPACE") ?: ".", "arm-status/kp-where.txt")
            f.parentFile?.mkdirs()
            f.appendText(line + "\n")
        } catch (e: Throwable) {
            println("KPWHERE_WRITE_FAILED $tag ${e::class.java.name}: ${e.message}")
        }
    }
}

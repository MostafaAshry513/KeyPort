package app.keyport.ide

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

class RTRow(val path: String, val name: String, val isDir: Boolean, val depth: Int) {
    var expanded by mutableStateOf(false)
}

/** Sidebar tree over an SFTP folder. Listing and edits run on helper threads; the row list is only changed on the main thread. */
class RemoteTree(private val fs: RemoteFs, val root: String) {
    val rows = mutableStateListOf<RTRow>()
    var selected by mutableStateOf(0)
    var status by mutableStateOf("Loading...")
    /** When [rows] last came from the server (0 = never); the header shows it, so an old listing looks old. */
    var lastListed by mutableStateOf(0L)
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    private fun join(dir: String, name: String) = if (dir.endsWith("/")) dir + name else "$dir/$name"

    private fun listRows(dir: String, depth: Int): List<RTRow> =
        fs.list(dir).map { RTRow(join(dir, it.name), it.name, it.isDir, depth) }

    fun load() {
        Thread {
            try {
                val top = listRows(root, 0)
                main.post { rows.clear(); rows.addAll(top); selected = 0; status = root; lastListed = System.currentTimeMillis() }
            } catch (e: Throwable) { main.post { status = "Failed: ${e.message}" } }
        }.start()
    }

    fun expand(i: Int) {
        val row = rows.getOrNull(i) ?: return
        if (!row.isDir || row.expanded) return
        row.expanded = true
        Thread {
            try {
                val kids = listRows(row.path, row.depth + 1)
                main.post {
                    val at = rows.indexOf(row)
                    if (at >= 0 && row.expanded && (at + 1 >= rows.size || rows[at + 1].depth <= row.depth)) rows.addAll(at + 1, kids)
                }
            } catch (e: Throwable) { main.post { row.expanded = false; status = "Failed: ${e.message}" } }
        }.start()
    }

    fun collapse(i: Int) {
        val row = rows.getOrNull(i) ?: return
        if (!row.isDir || !row.expanded) return
        row.expanded = false
        var end = i + 1
        while (end < rows.size && rows[end].depth > row.depth) end++
        repeat(end - i - 1) { rows.removeAt(i + 1) }
    }

    fun parentOf(i: Int): Int {
        val d = rows.getOrNull(i)?.depth ?: return -1
        for (k in i - 1 downTo 0) if (rows[k].depth < d) return k
        return -1
    }

    /** Directory that new items go into for the selected row. */
    fun targetDir(i: Int): String {
        val row = rows.getOrNull(i) ?: return root
        if (row.isDir) return row.path
        val p = parentOf(i)
        return if (p >= 0) rows[p].path else root
    }

    /** Reload everything, keeping expanded folders open and the selection by path. */
    fun refresh() {
        val open = rows.filter { it.expanded }.map { it.path }.toSet()
        val sel = rows.getOrNull(selected)?.path
        Thread {
            try {
                val out = ArrayList<RTRow>()
                fun walk(dir: String, depth: Int) {
                    for (r in listRows(dir, depth)) {
                        out.add(r)
                        if (r.isDir && r.path in open) { r.expanded = true; walk(r.path, depth + 1) }
                    }
                }
                walk(root, 0)
                main.post {
                    rows.clear(); rows.addAll(out)
                    selected = out.indexOfFirst { it.path == sel }.let { if (it >= 0) it else selected.coerceIn(0, maxOf(0, out.size - 1)) }
                    status = root; lastListed = System.currentTimeMillis()
                }
            } catch (e: Throwable) { main.post { status = "Failed: ${e.message}" } }
        }.start()
    }
}

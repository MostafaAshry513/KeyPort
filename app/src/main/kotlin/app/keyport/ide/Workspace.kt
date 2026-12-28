package app.keyport.ide

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

class Entry(val uri: Uri, val docId: String, val name: String, val isDir: Boolean, val path: String)

class TreeRow(val entry: Entry, val depth: Int) {
    var expanded by mutableStateOf(false)
}

/**
 * An opened folder (Storage Access Framework tree). Needs no storage permission.
 *
 * THE ROOT CAN BE A SUBFOLDER OF THE GRANTED TREE. Every URI here is built "using tree" from [treeUri], so a docId that
 * sits inside the granted tree is read and written under the grant the user already gave - no new permission, no second
 * picker. [rootDocId] is the folder this workspace treats as its root, and [grantedRootDocId] stays the tree's own root
 * so a caller can tell the two apart (the picker can only ever grant the latter).
 */
class Workspace(private val context: Context, val treeUri: Uri, rootOverride: String? = null) {
    val rootDocId: String = rootOverride ?: DocumentsContract.getTreeDocumentId(treeUri)
    val grantedRootDocId: String = DocumentsContract.getTreeDocumentId(treeUri)
    /** True when this workspace's root is the folder the user granted, not a subfolder of it. */
    val atGrantedRoot: Boolean get() = rootDocId == grantedRootDocId
    val name: String = rootDocId.substringAfterLast(':').substringAfterLast('/').ifEmpty { "Folder" }
    /** The granted folder's own name, so a destination that goes back to it can say where it goes. */
    val grantedName: String = grantedRootDocId.substringAfterLast(':').substringAfterLast('/').ifEmpty { "Folder" }
    val rows = mutableStateListOf<TreeRow>()

    /** Flat list of every file, for quick open. Filled by a background scan. */
    @Volatile var files: List<Entry> = emptyList()
    var scanning by mutableStateOf(true)
    /** Why the quick-open list may be incomplete: the 20000 file cap, or folders the provider refused to list. Empty when complete. */
    var scanNote by mutableStateOf("")
    @Volatile private var scanGen = 0
    /** The generation the published [files] came from: what the quick-open perf line reports, so a stale list is visible. */
    @Volatile var filesGeneration: Int = 0
        private set
    @Volatile private var listErrors = 0
    var selected by mutableStateOf(0)

    private val skipDirs = setOf(".git", "node_modules", "build", "__pycache__", ".gradle", ".idea", ".venv", "venv")

    fun list(parentDocId: String, parentPath: String): List<Entry> {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        val out = ArrayList<Entry>()
        try {
            context.contentResolver.query(
                childrenUri,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                ),
                null, null, null,
            )?.use { c ->
                while (c.moveToNext()) {
                    val id = c.getString(0)
                    val n = c.getString(1) ?: continue
                    val dir = c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR
                    out.add(
                        Entry(
                            DocumentsContract.buildDocumentUriUsingTree(treeUri, id), id, n, dir,
                            if (parentPath.isEmpty()) n else "$parentPath/$n",
                        ),
                    )
                }
            }
        } catch (e: Exception) {
            listErrors++
            android.util.Log.w("KeyPort", "list $parentDocId failed", e)
        }
        return out.sortedWith(compareBy({ !it.isDir }, { it.name.lowercase() }))
    }

    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    /**
     * List the root for the tree, and APPEND what that listing found to the quick-open list.
     *
     * THE SAME LISTING FEEDS BOTH. The tree used to be listed here while the quick-open list was rebuilt by a walk of
     * its own, so the two could disagree and a file that arrived after the project opened showed in the tree and stayed
     * invisible to Ctrl+P. Now this listing is the source: whatever it found is merged into [files] (see [FileIndex]),
     * and re-listing the root is all it costs - no second walk of the project.
     */
    fun loadRoot() {
        rows.clear()
        selected = 0
        val gen = ++scanGen   // a newer listing makes older ones stop publishing
        scanning = true
        Thread {
            val top = list(rootDocId, "")
            main.post { if (gen == scanGen) top.forEach { rows.add(TreeRow(it, 0)) } }
            appendToFiles(top)
            scanning = false
        }.start()
    }

    /**
     * The ONE walk of the project, at open: list the root for the tree and then scan everything under it, so a nested
     * file is in the quick-open list before any folder has been expanded. Every later listing appends instead.
     */
    fun openProject() {
        rows.clear()
        selected = 0
        val gen = ++scanGen
        scanning = true
        Thread {
            val top = list(rootDocId, "")
            main.post { if (gen == scanGen) top.forEach { rows.add(TreeRow(it, 0)) } }
            appendToFiles(top)
            scan(gen)
        }.start()
    }

    /** Merge what a listing found into the quick-open list; a no-op when it found nothing new. */
    private fun appendToFiles(found: List<Entry>) {
        val merged = FileIndex.merge(files, found)
        if (merged !== files) { files = merged; filesGeneration = scanGen }
    }

    private fun scan(gen: Int) {
        listErrors = 0
        val found = ArrayList<Entry>()
        var published = 0
        val stack = ArrayDeque<Entry>()
        stack.add(Entry(treeUri, rootDocId, name, true, ""))
        while (stack.isNotEmpty() && found.size < 20000) {
            if (gen != scanGen) return
            val dir = stack.removeLast()
            for (e in list(dir.docId, dir.path)) {
                if (e.isDir) { if (e.name !in skipDirs) stack.add(e) } else found.add(e)
            }
            // Publish partial results so quick open works while a big folder is still scanning.
            if (found.size - published >= 500 && gen == scanGen) { files = ArrayList(found); filesGeneration = gen; published = found.size }
        }
        if (gen != scanGen) return
        files = found
        filesGeneration = gen
        scanNote = when {
            stack.isNotEmpty() -> "Only the first 20000 files are listed"
            listErrors > 0 -> "$listErrors folder(s) could not be read"
            else -> ""
        }
        scanning = false
    }

    fun toggle(index: Int) {
        val row = rows.getOrNull(index) ?: return
        if (!row.entry.isDir) return
        if (row.expanded) collapse(index) else expand(index)
    }

    fun expand(index: Int) {
        val row = rows.getOrNull(index) ?: return
        if (!row.entry.isDir || row.expanded) return
        row.expanded = true
        Thread {
            val kids = list(row.entry.docId, row.entry.path).map { TreeRow(it, row.depth + 1) }
            main.post {
                // The tree may have changed while loading: re-find the row.
                val at = rows.indexOf(row)
                if (at >= 0 && row.expanded && (at + 1 >= rows.size || rows[at + 1].depth <= row.depth)) rows.addAll(at + 1, kids)
            }
        }.start()
    }

    fun collapse(index: Int) {
        val row = rows.getOrNull(index) ?: return
        if (!row.entry.isDir || !row.expanded) return
        row.expanded = false
        var end = index + 1
        while (end < rows.size && rows[end].depth > row.depth) end++
        repeat(end - index - 1) { rows.removeAt(index + 1) }
    }

    private fun parentUriOf(e: Entry, parentDocId: String) = DocumentsContract.buildDocumentUriUsingTree(treeUri, parentDocId)

    /** Directory docId that new items go into for the selected row (the dir itself, its parent for a file, root when none). */
    fun targetDirDocId(index: Int): String {
        val row = rows.getOrNull(index) ?: return rootDocId
        if (row.entry.isDir) return row.entry.docId
        val p = parentOf(index)
        return if (p >= 0) rows[p].entry.docId else rootDocId
    }

    /** Creates a file or folder; returns the new uri or null. Call off the main thread. */
    /** True when [parentDocId] already holds an entry called [name] (SAF would silently rename a collision to "name (1)"). */
    fun nameTaken(parentDocId: String, name: String, exceptDocId: String? = null): Boolean =
        list(parentDocId, "").any { it.docId != exceptDocId && it.name.equals(name, ignoreCase = true) }

    fun create(parentDocId: String, name: String, dir: Boolean): Uri? = try {
        DocumentsContract.createDocument(context.contentResolver, DocumentsContract.buildDocumentUriUsingTree(treeUri, parentDocId),
            if (dir) DocumentsContract.Document.MIME_TYPE_DIR else "application/octet-stream", name)
    } catch (_: Exception) { null }

    fun rename(e: Entry, newName: String): Uri? = try {
        DocumentsContract.renameDocument(context.contentResolver, e.uri, newName)
    } catch (_: Exception) { null }

    fun delete(e: Entry): Boolean = try {
        DocumentsContract.deleteDocument(context.contentResolver, e.uri)
    } catch (_: Exception) { false }

    /** Reload the tree keeping expanded folders open (re-lists each expanded dir). */
    fun refresh() {
        val open = rows.filter { it.expanded }.map { it.entry.docId }.toSet()
        val sel = rows.getOrNull(selected)?.entry?.docId
        val gen = ++scanGen
        scanning = true
        Thread {
            val out = ArrayList<TreeRow>()
            fun walk(docId: String, path: String, depth: Int) {
                for (e in list(docId, path)) {
                    val r = TreeRow(e, depth)
                    out.add(r)
                    if (e.isDir && e.docId in open) { r.expanded = true; walk(e.docId, e.path, depth + 1) }
                }
            }
            walk(rootDocId, "", 0)
            main.post {
                rows.clear(); rows.addAll(out)
                selected = out.indexOfFirst { it.entry.docId == sel }.let { if (it >= 0) it else selected.coerceIn(0, maxOf(0, out.size - 1)) }
            }
            // THE SAME LISTING FEEDS QUICK OPEN: the files this walk of the OPEN folders found are appended, and no
            // second walk of the project is started. A folder that is not expanded is not listed here, so its files stay
            // whatever the open-time scan put there.
            appendToFiles(out.map { it.entry })
            scanning = false
        }.start()
    }

    /** Index of the parent row of rows[index], or -1. */
    fun parentOf(index: Int): Int {
        val d = rows.getOrNull(index)?.depth ?: return -1
        for (i in index - 1 downTo 0) if (rows[i].depth < d) return i
        return -1
    }

    companion object {
        /** Subsequence match; lower score is better. Null when not a match. */
        fun fuzzy(query: String, e: Entry): Int? {
            if (query.isEmpty()) return e.path.length
            val q = query.lowercase()
            val p = e.path.lowercase()
            val nameStart = p.length - e.name.length
            var qi = 0
            var score = 0
            var last = -1
            for (i in p.indices) {
                if (qi < q.length && p[i] == q[qi]) {
                    if (last >= 0 && i != last + 1) score += 3
                    if (i < nameStart) score += 1 else score -= 1
                    last = i
                    qi++
                }
            }
            if (qi < q.length) return null
            return score * 10 + p.length
        }
    }
}

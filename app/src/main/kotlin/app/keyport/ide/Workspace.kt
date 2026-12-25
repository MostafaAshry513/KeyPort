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
    companion object {
        /** [rootState] when the root was read and holds nothing. */
        const val EMPTY = "empty"
        /** [rootState] prefix when the root could not be read at all; the rest is the reason. */
        const val UNREADABLE = "unreadable: "
    }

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
    /**
     * WHAT THE ROOT LISTING SAID, because an empty tree is not one state. "" until the listing answers, [EMPTY] when the
     * folder was read and holds nothing, [UNREADABLE] plus the reason when the provider refused or threw.
     *
     * Before this, both came out as an empty row list and the sidebar drew the same nothing for each, so a folder whose
     * grant was not live looked exactly like a folder with no files in it. That is the shape the box measured on 25 Dec:
     * USE THIS FOLDER, ALLOW, and a blank tree with no sentence saying why.
     */
    var rootState by mutableStateOf("")
    /** Called on the main thread when a root listing answers that it could not read the folder. Wired by the activity. */
    var onRootUnreadable: (() -> Unit)? = null
    @Volatile private var scanGen = 0
    @Volatile private var listErrors = 0
    var selected by mutableStateOf(0)

    private val skipDirs = setOf(".git", "node_modules", "build", "__pycache__", ".gradle", ".idea", ".venv", "venv")

    fun list(parentDocId: String, parentPath: String): List<Entry> {
        val out = ArrayList<Entry>()
        listInto(parentDocId, parentPath, out)
        return out.sortedWith(compareBy({ !it.isDir }, { it.name.lowercase() }))
    }

    /**
     * Lists [parentDocId] into [out] and RETURNS WHY IT COULD NOT, "" when it could. The reason is returned rather than
     * kept in a field because [list] runs on several threads at once (expand, refresh, the scan), and a shared field would
     * let one call's failure be read as another's answer.
     *
     * A null cursor is a refusal, not an empty folder: the provider answered nothing at all, and it used to fall out of the
     * `?.use` and be counted as zero entries.
     */
    private fun listInto(parentDocId: String, parentPath: String, out: MutableList<Entry>): String {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        var why = ""
        try {
            val cursor = context.contentResolver.query(
                childrenUri,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                ),
                null, null, null,
            )
            if (cursor == null) why = "the provider returned no listing"
            cursor?.use { c ->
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
            why = (e.javaClass.simpleName + ": " + (e.message ?: "no message")).trim()
            android.util.Log.w("KeyPort", "list $parentDocId failed", e)
        }
        return why
    }

    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    fun loadRoot() {
        rows.clear()
        selected = 0
        rootState = ""
        val gen = ++scanGen   // a newer scan makes older ones stop publishing
        Thread {
            val top = ArrayList<Entry>()
            val why = listInto(rootDocId, "", top)
            top.sortWith(compareBy({ !it.isDir }, { it.name.lowercase() }))
            main.post {
                if (gen == scanGen) {
                    rootState = when {
                        why.isNotEmpty() -> UNREADABLE + why
                        top.isEmpty() -> EMPTY
                        else -> ""
                    }
                    // One line, so a row can tell "the folder really is empty" from "the app never read it" without
                    // inferring either from a screenshot.
                    android.util.Log.i("KeyPort", "folder.read root=$rootDocId entries=${top.size} state=" + rootState.ifEmpty { "ok" })
                    top.forEach { rows.add(TreeRow(it, 0)) }
                    // The all-files question is asked from here, not at pick time: at pick time the listing has not
                    // answered yet, so the state that prompt exists for is not known.
                    if (rootState.startsWith(UNREADABLE)) onRootUnreadable?.invoke()
                }
            }
            scan(gen)
        }.start()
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
            if (found.size - published >= 500 && gen == scanGen) { files = ArrayList(found); published = found.size }
        }
        if (gen != scanGen) return
        files = found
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
        Thread {
            val out = ArrayList<TreeRow>()
            var rootWhy = ""
            fun walk(docId: String, path: String, depth: Int) {
                val kids = ArrayList<Entry>()
                val why = listInto(docId, path, kids)
                kids.sortWith(compareBy({ !it.isDir }, { it.name.lowercase() }))
                // The root's own answer decides the sentence above the tree; a subfolder that failed is the scanNote's job.
                if (depth == 0 && docId == rootDocId) rootWhy = why
                for (e in kids) {
                    val r = TreeRow(e, depth)
                    out.add(r)
                    if (e.isDir && e.docId in open) { r.expanded = true; walk(e.docId, e.path, depth + 1) }
                }
            }
            walk(rootDocId, "", 0)
            main.post {
                rows.clear(); rows.addAll(out)
                rootState = when {
                    rootWhy.isNotEmpty() -> UNREADABLE + rootWhy
                    out.isEmpty() -> EMPTY
                    else -> ""
                }
                selected = out.indexOfFirst { it.entry.docId == sel }.let { if (it >= 0) it else selected.coerceIn(0, maxOf(0, out.size - 1)) }
            }
            scan(gen)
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

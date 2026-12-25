package app.keyport.ide

/**
 * THE REAL PATH BEHIND A SAF DOCUMENT, so the Python completer can be told what project it is in.
 *
 * jedi answers `import mym` from the file's own directory and from the environment's sys.path. The app hands it the tab's
 * NAME - "sp.py" - which has no directory, so on a device the only path jedi sees is the process's working directory and a
 * module next to the file is invisible: measured against jedi 0.19.2, `import mym` with a path whose directory does not
 * exist answers nothing, and the same call with `project=<the folder>` answers `mymodule`.
 *
 * Shared storage names its volume in the document id - `primary:Download/sp.py` - and the tree the app opens is always
 * that volume, which is the mapping MainActivity already uses in the other direction (treeUriForPath). A document from
 * any other provider answers null: a wrong root is worse than none, because jedi would then resolve imports against a
 * project that is not the one on screen.
 */
object SharedStorage {
    /** The volume prefix a document id can start with, and the directory it names. */
    private val VOLUMES = mapOf("primary" to "/storage/emulated/0", "home" to "/storage/emulated/0/Documents")

    /** The real path of a document URI, or null when the URI does not name a shared-storage document. */
    fun pathOf(uri: String?): String? {
        val u = uri ?: return null
        if (!u.startsWith("content://com.android.externalstorage.documents/")) return null
        val marker = if (u.contains("/tree/")) "/tree/" else if (u.contains("/document/")) "/document/" else return null
        val raw = u.substringAfter(marker).substringBefore('/').substringBefore('?')
        val id = decode(raw) ?: return null
        val colon = id.indexOf(':')
        if (colon < 0) return null
        val base = VOLUMES[id.substring(0, colon)] ?: return null
        val rel = id.substring(colon + 1).trim('/')
        if (rel.isEmpty()) return base
        if (rel.split('/').any { it == ".." || it.isEmpty() }) return null
        return "$base/$rel"
    }

    /** The folder a document lives in, which is what jedi needs as its project root. */
    fun folderOf(uri: String?): String? = pathOf(uri)?.let { if (it.contains('/')) it.substringBeforeLast('/') else it }

    /**
     * The project root to hand jedi for a document: the open workspace when there is one, else the file's own folder.
     *
     * THE PRECEDENCE IS THE DECISION, so it lives here where a JVM test can hold it. Both jedi questions take this value -
     * the popup's completion and the signature bar - and the bar was built without it, so a call into a module at the
     * project root answered nothing there while the popup answered the module's names. A workspace root wins because a
     * module at the root is the case the root exists for; when no workspace is open, the file's own folder is still
     * better than the tab's name, which has no directory at all. Null means "no root", and jedi is then asked exactly as
     * it was before this existed.
     */
    fun rootFor(workspaceRoot: String?, uri: String?): String? =
        workspaceRoot ?: folderOf(uri)

    /**
     * The path to hand jedi for a document: the real path when the document has one, else the name it was given.
     *
     * THE ROOT IS NOT THIS. jedi resolves `import x` from the file's own directory AND from the project it is told
     * about, and the two cover different cases: with the workspace root alone, a module in the file's own folder (a
     * subfolder of the project) answers nothing - measured on jedi 0.19.2, `import helper` from ws/sub/caller.py with
     * root=ws answers '' while the same call with path=ws/sub/caller.py answers helper(a, b=2); and with the real path
     * alone, a module at the workspace root answers '' while root=ws answers it. Both are needed, so this is the other
     * half rather than a replacement for rootFor.
     *
     * An untitled tab, or a document from a provider whose ids this cannot map, falls back to the name it was given -
     * which is what jedi was told before this existed, so an unknown document behaves exactly as it did.
     */
    fun pathFor(uri: String?, name: String?): String? = pathOf(uri) ?: name

    /** %3A and %2F are how a document id travels inside a URI; every other escape is left as it arrives. */
    private fun decode(s: String): String? = runCatching {
        s.replace("%3A", ":", ignoreCase = true).replace("%2F", "/", ignoreCase = true)
    }.getOrNull()
}

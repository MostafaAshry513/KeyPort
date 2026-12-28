package app.keyport.ide

/**
 * The quick-open list, fed by the SAME listing the file tree uses.
 *
 * The list used to be built by a walk of its own (`Workspace.scan`), and the tree had its own listing on top; the two
 * could disagree, and after the project opened only the tree was ever listed again - so a file that arrived later showed
 * in the tree and stayed invisible to Ctrl+P. This is the other arrangement: the tree's listing is the one source, and
 * whatever it found is APPENDED here.
 *
 * Appending, not rebuilding, is the point. A rebuild would drop every file the tree has not listed yet (a collapsed
 * folder's contents), and a second walk per palette open would cost the whole project every time. An entry already
 * present is not added twice, a directory is not a file, and the list stops at [CAP] so a folder that grows without
 * bound cannot grow this one without bound either.
 *
 * [merge] returns the SAME list instance when nothing new was found, which is what lets the palette tell a real change
 * from a no-op by identity alone.
 */
object FileIndex {
    /** The same ceiling the scan uses: past it the list is a liability on a phone, not a convenience. */
    const val CAP = 20000

    fun merge(existing: List<Entry>, added: List<Entry>): List<Entry> {
        if (added.isEmpty()) return existing
        val seen = HashSet<String>(existing.size * 2)
        for (e in existing) seen.add(e.docId)
        var out: ArrayList<Entry>? = null
        for (e in added) {
            if (e.isDir) continue
            if (!seen.add(e.docId)) continue
            if (out == null) out = ArrayList(existing)
            if (out.size >= CAP) break
            out.add(e)
        }
        return out ?: existing
    }
}

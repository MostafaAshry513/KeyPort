package app.keyport.ide

/**
 * The document id for a path on the shared volume.
 *
 * A folder handed to this app through the system picker is a tree of document uris, not a directory: the git panes hold
 * PATHS (git speaks in paths) and the provider speaks in document ids, so a file that no tab has open had no uri at all
 * and its read fell back to java.io.File, which a SAF folder refuses. This is the half of that translation that can be
 * proved without a device: a path becomes the id the external storage provider uses for it.
 *
 * WHAT IT DELIBERATELY DOES NOT DO. It answers only for the shared volume, because that is the one provider whose ids are
 * a documented function of the path ("primary:<relative path>"). A card or a third-party provider names documents with
 * opaque ids that no path arithmetic can produce; there the answer stays null and the pane keeps its refusal, which is the
 * honest sentence rather than a guess.
 */
object SafPath {
    private const val PRIMARY = "/storage/emulated/0"

    /** The volume-relative path ("Documents/KpFlow/src/x.kt"), or null when [path] is not on the shared volume. */
    fun relOnShared(path: String): String? {
        val p = path.trim().trimEnd('/')
        val rel = when {
            p == PRIMARY || p == "/sdcard" -> ""
            p.startsWith("$PRIMARY/") -> p.removePrefix("$PRIMARY/")
            p.startsWith("/sdcard/") -> p.removePrefix("/sdcard/")
            else -> return null
        }
        // A RELATIVE PATH THAT CLIMBS IS NOT A PATH THIS APP OPENED. ".." or an empty segment would build an id naming a
        // document outside the tree the user granted, so it is refused here rather than handed to the provider.
        if (rel.isNotEmpty() && rel.split('/').any { it == ".." || it.isEmpty() }) return null
        return rel
    }

    /** The external storage document id for [path]: "primary:<relative path>", or "primary:" for the volume root. */
    fun docId(path: String): String? {
        val rel = relOnShared(path) ?: return null
        return if (rel.isEmpty()) "primary:" else "primary:$rel"
    }
}

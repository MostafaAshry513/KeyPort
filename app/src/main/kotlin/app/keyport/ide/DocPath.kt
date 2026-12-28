package app.keyport.ide

/**
 * What "copy this file's path" means, as text.
 *
 * THE PHONE HAS NO FILE MANAGER IN REACH, so a path is the one thing a reader has to retype into a terminal, an issue or a
 * message, and the app could not produce one: the tab shows a name, and a name is not a path. Two answers are useful and
 * they are different questions - where the file is on the device, and where it is inside the folder that is open - so both
 * are here, and both are decided without an editor so a JVM test can hold them.
 *
 * A REMOTE TAB HAS NEITHER. Its `uri` is null (the server path lives elsewhere) and the honest answer is the name it was
 * given, not a device path it does not have; the same rule keeps a document from a provider the app does not model - where
 * [SharedStorage] refuses to guess - from producing a plausible-looking wrong path.
 */
object DocPath {
    /** The file's path on the device, or the name it was given when it has no path the app can name. */
    fun full(uri: String?, name: String): String = SharedStorage.pathOf(uri) ?: name

    /**
     * [s] quoted for a POSIX shell: wrapped in single quotes with every internal single quote written as '\''.
     * Paths with spaces, dollar signs or quotes then paste into a terminal command as one word, unchanged.
     */
    fun shellQuote(s: String): String = "'" + s.replace("'", "'\\''") + "'"

    /**
     * The file's own name: what a message, a commit line or a terminal argument usually wants, instead of the whole
     * path. A tab's name is normally the basename already; a path-shaped name (a remote tab or a restored title) has
     * its directory parts removed here, and the filename's dots are left alone.
     */
    fun fileName(name: String): String = name.substringAfterLast('/').substringAfterLast('\\')

    /**
     * The file's name without its extension: `notes.md` -> `notes`, `archive.tar.gz` -> `archive.tar`.
     *
     * Only the LAST dot counts, because that is what a reader means by "the extension", and a name that is all dots
     * (`.gitignore`, `.env`) keeps its name: the dot is the whole name, not a separator with nothing in front of it.
     */
    fun fileStem(name: String): String {
        val base = fileName(name)
        val dot = base.lastIndexOf('.')
        return if (dot <= 0) base else base.substring(0, dot)
    }

    /**
     * The folder the file sits in, or null when the app cannot name it.
     *
     * IT IS A DIFFERENT QUESTION FROM [relative]: that one answers "where inside the project", this one answers "where on the device" -
     * the directory a reader would `cd` to, or paste into a file picker. The volume root answers its own path (a file in the root of
     * shared storage lives in /storage/emulated/0, not in nothing), and a document the app cannot map - a remote tab, another
     * provider - answers null rather than a plausible-looking directory.
     */
    fun folder(uri: String?): String? = SharedStorage.pathOf(uri)?.let { if (it.contains('/')) it.substringBeforeLast('/') else null }

    /**
     * The last segment of a folder path - the folder's own name, which is what a message or a commit line usually
     * wants instead of the whole directory path. A trailing slash is not a different folder; the root itself has no
     * name (null) rather than an empty string.
     */
    fun folderName(folder: String?): String? {
        val p = folder?.trimEnd('/') ?: return null
        if (p.isEmpty()) return null
        return p.substringAfterLast('/').takeIf { it.isNotEmpty() }
    }

    /**
     * The position a reader pastes into a message: `path:line:col`, the shape every compiler, grep and `file:line` link uses.
     *
     * THE NUMBERS ARE 1-BASED HERE because every tool that prints them is: the editor counts lines and columns from zero, and a
     * reference that mixed the two would point one line up and one column left - the kind of near miss a reader only notices after
     * sending it. The path is [full], so a file with no device path still produces the name it was given rather than nothing.
     */
    /**
     * A RANGE of lines, the shape a review comment uses: `path:40-52`, or `path:40` when the range is one line.
     *
     * The numbers are 1-based like [lineRef]'s, and the range is written with the smaller number first whatever order the
     * caller's selection was made in - a reference that read `52-40` would be a puzzle, not a pointer.
     */
    fun rangeRef(uri: String?, name: String, firstLine: Int, lastLine: Int): String {
        val a = minOf(firstLine, lastLine) + 1
        val b = maxOf(firstLine, lastLine) + 1
        val path = full(uri, name)
        return if (a == b) path + ":" + a else path + ":" + a + "-" + b
    }

    fun lineRef(uri: String?, name: String, line: Int, column: Int): String =
        full(uri, name) + ":" + (line + 1) + ":" + (column + 1)

    /**
     * The file's path relative to [root], the open folder, or null when it is not inside it.
     *
     * NULL IS THE ANSWER FOR THREE DIFFERENT REASONS and the caller says which: no folder is open, the file has no device
     * path to compare, or it is outside the folder. A relative path is only ever produced by removing a prefix that is
     * really there - guessing at one would hand the reader a path that resolves somewhere else.
     */
    fun relative(root: String?, uri: String?, name: String): String? {
        val base = root?.trimEnd('/') ?: return null
        if (base.isEmpty()) return null
        val path = SharedStorage.pathOf(uri) ?: return null
        if (path == base || !path.startsWith("$base/")) return null
        return path.removePrefix("$base/")
    }
}

package app.keyport.ide

/**
 * Where a markdown image points, resolved against the document it appears in.
 *
 * WHY THIS IS SEPARATE FROM DRAWING IT. The preview has no image item at all - MdItem carries Heading, Para,
 * Code, Bullet, TableRow, Rule and Pending - so `![alt](shot.png)` in a README previews as text or nothing.
 * The part worth testing without a device is the resolution: a relative target is relative to the document,
 * not to the app's working directory, and a target that climbs out of the document's folder is a different
 * answer from one that names a file that is not there. Drawing the bitmap is Android work; deciding what to
 * draw is this file.
 */
sealed class MdImageTarget {
    /** A path on this device, absolute and with its . and .. segments already resolved. */
    data class Local(val path: String) : MdImageTarget()

    /** An http(s) url. */
    data class Remote(val url: String) : MdImageTarget()

    /**
     * A content:// uri inside the document's own tree, built the way DocumentsContract builds a child: the
     * tree part of the document's uri, then the sibling's document id. A document opened through a tree has no
     * filesystem path - its uri is .../tree/<treeId>/document/<docId> - so a relative reference has to become a
     * sibling DOCUMENT ID, not a path with the name appended.
     */
    data class Content(val uri: String) : MdImageTarget()

    /** A target this preview cannot show, with the reason kept for the row's evidence rather than dropped. */
    data class Unsupported(val why: String) : MdImageTarget()

    /** A relative target that resolves above the document's own folder. */
    data class OutsideDocument(val path: String) : MdImageTarget()
}

object MdImages {

    /**
     * PERCENT-ESCAPES ARE PART OF THE LINK, NOT PART OF THE FILE NAME. `[a](my%20file.md)` and `![shot](my%20shot.png)`
     * are how markdown writes a space, and every editor's link autocomplete emits them; the pane passed "my%20file.md"
     * to the filesystem, so a document or a picture whose name has a space could not be opened or drawn from a link.
     * It looked like a missing file: the pane said it could not read ".../my%20shot.png", which is not the name on disk.
     *
     * Decoded BEFORE the path is normalised, so the guard that refuses a target above the document's folder sees the
     * real path: "%2e%2e%2fx" arrives as "../x" and is refused like any other.
     *
     * A '%' that does not begin a valid escape is left alone, so "100% done.md" is the file the author meant, and '+'
     * is not a space here because it is not one in a path.
     */
    fun decodePercent(s: String): String {
        if (s.indexOf('%') < 0) return s
        val out = java.io.ByteArrayOutputStream(s.length)
        var i = 0
        while (i < s.length) {
            if (s[i] == '%' && i + 2 < s.length) {
                val v = s.substring(i + 1, i + 3).toIntOrNull(16)
                if (v != null) { out.write(v); i += 3; continue }
            }
            val cp = s.codePointAt(i)
            val bytes = String(Character.toChars(cp)).toByteArray(Charsets.UTF_8)
            out.write(bytes, 0, bytes.size)
            i += Character.charCount(cp)
        }
        return String(out.toByteArray(), Charsets.UTF_8)
    }

    fun resolve(docPath: String?, target: String): MdImageTarget {
        val t = target.trim()
        if (t.isEmpty()) return MdImageTarget.Unsupported("the target is empty")
        // a full content:// reference is used as it stands: it names its own tree and its own document
        if (t.lowercase().startsWith("content://")) return MdImageTarget.Content(t)
        val lower = t.lowercase()
        if (lower.startsWith("http://") || lower.startsWith("https://")) return MdImageTarget.Remote(t)
        if (lower.startsWith("data:")) return MdImageTarget.Unsupported("a data: uri is inline base64, not a file or a url")
        // any other scheme (ftp:, mailto:, file: with a host, javascript:) is not an image this pane loads
        val scheme = Regex("^[A-Za-z][A-Za-z0-9+.-]*:").find(t)?.value
        if (scheme != null) return MdImageTarget.Unsupported("the scheme $scheme is not loaded by the preview")
        // a local target: cut a fragment or query, which a file path does not have, then decode the escapes the
        // author had to write - `my%20shot.png` names the file "my shot.png" on disk
        val clean = decodePercent(t.substringBefore('#').substringBefore('?'))
        if (clean.isEmpty()) return MdImageTarget.Unsupported("the target is empty once its fragment is removed")
        if (docPath != null && docPath.startsWith("content://")) return resolveInTree(docPath, clean)
        if (clean.startsWith("/")) return MdImageTarget.Local(normalise(clean))
        val dir = docPath?.let { it.substringBeforeLast('/', "") }
        if (dir.isNullOrEmpty()) {
            return MdImageTarget.Unsupported(
                if (docPath == null) "the document has no path, so a relative target has no base" else "the document sits at the root, so a relative target has no base"
            )
        }
        val joined = normalise("$dir/$clean")
        // climbing out of the document's folder is its own answer: the file may exist, and it is still not
        // something a preview of this document should reach for without saying so
        if (!joined.startsWith(dir.trimEnd('/') + "/")) return MdImageTarget.OutsideDocument(joined)
        return MdImageTarget.Local(joined)
    }

    /**
     * A relative reference inside a document that lives in a Storage Access Framework tree.
     *
     * THE BUG THIS REPLACES, because it was printed on the screen: the document uri was handed to the path
     * resolver, so `shot.png` became `<tree>/document/<tree><doc dir>/shot.png` - the tree id and the document
     * id both in the path, a path no file can have, and every image failed whether it existed or not. A tree
     * document has no filesystem path at all; its sibling is a document id built from the tree.
     */
    fun resolveInTree(docUri: String, ref: String): MdImageTarget {
        val marker = "/document/"
        val at = docUri.indexOf(marker)
        if (at < 0) return MdImageTarget.Unsupported("the document uri carries no $marker part, so no sibling can be built from it")
        val tree = docUri.substring(0, at)
        val id = decodeUri(docUri.substring(at + marker.length))
        val dir = id.substringBeforeLast('/', "")
        val joined = normalisePath(if (dir.isEmpty()) ref else "$dir/$ref")
        if (joined.isEmpty() || joined.startsWith("..") || joined.startsWith("/")) return MdImageTarget.OutsideDocument(joined)
        return MdImageTarget.Content(tree + marker + encodeUri(joined))
    }

    /**
     * The document's own uri, as a string the resolver can work from. A content:// uri keeps its scheme and
     * authority - `Uri.path` drops both, which is how a tree document became "/tree/primary:..." in the first
     * place - a file:// uri becomes its path, and a plain path is returned unchanged.
     */
    fun documentPath(uriString: String?): String? {
        val u = uriString ?: return null
        return when {
            u.startsWith("content://") -> u
            u.startsWith("file://") -> u.removePrefix("file://")
            else -> u
        }
    }

    /** Resolves . and .. in a relative document id ("primary:Documents/kpproj/notes.md"). */
    private fun normalisePath(path: String): String {
        val out = ArrayList<String>()
        for (seg in path.split('/')) {
            when (seg) {
                "", "." -> {}
                ".." -> if (out.isNotEmpty()) out.removeAt(out.size - 1) else return ".."
                else -> out.add(seg)
            }
        }
        return out.joinToString("/")
    }

    /** %3A and %2F are how a document id travels in a uri; anything else is passed through. */
    private fun decodeUri(s: String): String = s
        .replace("%3A", ":", ignoreCase = true)
        .replace("%2F", "/", ignoreCase = true)
        .replace("%20", " ")

    private fun encodeUri(s: String): String = s
        .replace("%", "%25")
        .replace(":", "%3A")
        .replace("/", "%2F")
        .replace(" ", "%20")

    /** Resolves . and .. segments; a leading / is kept, and .. above the root is dropped. */
    fun normalise(path: String): String {
        val absolute = path.startsWith("/")
        val out = ArrayList<String>()
        for (seg in path.split('/')) {
            when (seg) {
                "", "." -> {}
                ".." -> if (out.isNotEmpty() && out.last() != "..") out.removeAt(out.size - 1) else if (!absolute) out.add("..")
                else -> out.add(seg)
            }
        }
        val body = out.joinToString("/")
        return when {
            absolute -> "/$body"
            body.isEmpty() -> "."
            else -> body
        }
    }
}

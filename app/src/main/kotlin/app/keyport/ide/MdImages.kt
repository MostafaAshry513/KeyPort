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

    /** A target this preview cannot show, with the reason kept for the row's evidence rather than dropped. */
    data class Unsupported(val why: String) : MdImageTarget()

    /** A relative target that resolves above the document's own folder. */
    data class OutsideDocument(val path: String) : MdImageTarget()
}

object MdImages {

    fun resolve(docPath: String?, target: String): MdImageTarget {
        val t = target.trim()
        if (t.isEmpty()) return MdImageTarget.Unsupported("the target is empty")
        val lower = t.lowercase()
        if (lower.startsWith("http://") || lower.startsWith("https://")) return MdImageTarget.Remote(t)
        if (lower.startsWith("data:")) return MdImageTarget.Unsupported("a data: uri is inline base64, not a file or a url")
        // any other scheme (ftp:, mailto:, file: with a host, javascript:) is not an image this pane loads
        val scheme = Regex("^[A-Za-z][A-Za-z0-9+.-]*:").find(t)?.value
        if (scheme != null) return MdImageTarget.Unsupported("the scheme $scheme is not loaded by the preview")
        // a local target: cut a fragment or query, which a file path does not have
        val clean = t.substringBefore('#').substringBefore('?')
        if (clean.isEmpty()) return MdImageTarget.Unsupported("the target is empty once its fragment is removed")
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

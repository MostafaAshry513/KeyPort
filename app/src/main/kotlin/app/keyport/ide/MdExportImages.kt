package app.keyport.ide

/**
 * AN EXPORTED HTML FILE THAT CARRIES ITS OWN IMAGES.
 *
 * [MdHtml] writes a standalone document - inline styles, no scripts, nothing fetched - and then leaves every image
 * pointing at the path the markdown used. A relative path resolves only on the device that exported it, so the file that
 * opens perfectly there arrives somewhere else with three broken pictures, and a broken picture with no alt text looks
 * like nothing was ever there. That is the worst shape of failure: a file that looks fine and is not.
 *
 * SO THE BYTES GO INSIDE THE FILE, as a data: URI. The reader who copies the HTML to a laptop, a mail draft or a ticket
 * gets the pictures with it, and nothing is fetched when the page is opened.
 *
 * AND A PICTURE THAT CANNOT BE READ IS SAID OUT LOUD. The bytes come from wherever the document points - a path in the
 * vault, or a SAF uri the app can read - and either can fail: the file was moved, the grant was revoked, the name is a
 * folder. Dropping such an image silently would produce exactly the file this exists to prevent, so the tag is replaced
 * with a visible line naming the reference, and [Result.missing] carries the same references for the caller's notes.
 *
 * IT WORKS ON THE HTML, NOT ON THE SPANS, because the export has already escaped and laid out the document by then and a
 * second layout pass would be a second renderer to keep honest. The producer is [MdHtml] and the shape it writes is one
 * `<img src="...">` per image, so the scan below is exact rather than heuristic: it finds `<img`, takes the `src` value
 * up to the closing quote, and leaves every other attribute of that tag alone.
 */
object MdExportImages {

    /**
     * @param html the document from [MdHtml.document]
     * @param embedded how many references became data: URIs
     * @param missing the references that could not be read, in document order, exactly as the document wrote them
     */
    data class Result(val html: String, val embedded: Int, val missing: List<String>) {

        /**
         * What the export has to tell the reader about the images.
         *
         * THE SIZE IS PART OF IT. Embedding is the point of this pass and it is also a surprise: a document with twenty
         * photographs becomes a file with twenty photographs in it, and a reader who expected a few kilobytes of HTML
         * should be told what they have rather than discover it when they attach it to a mail.
         */
        val notes: List<String>
            get() = buildList {
                if (embedded > 0) {
                    val what = if (embedded == 1) "1 image" else "$embedded images"
                    val size = html.toByteArray(Charsets.UTF_8).size
                    add("embedded $what, the file is now " + humanSize(size))
                    if (size >= BIG_FILE) {
                        add("a file this size may be refused as a mail attachment; the images can be left as paths instead by " +
                            "exporting without embedding")
                    }
                }
                if (missing.size == 1) {
                    add("1 image could not be read and is marked as missing in the file: ${missing[0]}")
                } else if (missing.size > 1) {
                    add("${missing.size} images could not be read and are marked as missing in the file: ${missing.joinToString(", ")}")
                }
            }
    }

    /**
     * WHEN THE SIZE ITSELF IS THE PROBLEM. Measured, not guessed: twenty images at 250 KB each produce a 6.5 MB file, and
     * twenty at 2 MB each produce 52 MB - the first is past what several mail clients accept, the second is past every
     * one of them. Below this a note would be noise: twenty 50 KB screenshots come to 1.3 MB, which no client refuses.
     */
    internal const val BIG_FILE = 5 * 1024 * 1024

    /** Image types a browser will draw from a data: URI. An extension outside this list is not embedded, it is reported. */
    private val MIME = mapOf(
        "png" to "image/png",
        "jpg" to "image/jpeg",
        "jpeg" to "image/jpeg",
        "gif" to "image/gif",
        "webp" to "image/webp",
        "svg" to "image/svg+xml",
        "bmp" to "image/bmp",
        "avif" to "image/avif",
    )

    /**
     * Rewrite every readable image reference into a data: URI.
     *
     * `read` takes the reference as the document wrote it (unescaped, relative, with its own directory parts) and returns
     * the bytes, or null when it could not be read. It is the caller's job to know how to reach a path or a SAF uri; this
     * file decides only what the HTML says.
     */
    fun embed(html: String, read: (String) -> ByteArray?): Result {
        val out = StringBuilder(html.length)
        val missing = ArrayList<String>()
        var embedded = 0
        var i = 0
        while (i < html.length) {
            val start = html.indexOf("<img", i)
            if (start < 0) {
                out.append(html, i, html.length)
                break
            }
            out.append(html, i, start)
            val end = html.indexOf('>', start)
            if (end < 0) {
                // An unterminated tag is not ours to repair: copy the rest and stop.
                out.append(html, start, html.length)
                break
            }
            val tag = html.substring(start, end + 1)
            val src = attribute(tag, "src")
            val raw = src?.let { unescape(it) }
            if (raw == null || isSelfContained(raw)) {
                out.append(tag)
                i = end + 1
                continue
            }
            val bytes = read(raw)
            val mime = mimeFor(raw)
            if (bytes == null || bytes.isEmpty() || mime == null) {
                missing.add(raw)
                out.append(missingLine(raw, bytes == null || bytes.isEmpty()))
                i = end + 1
                continue
            }
            out.append(tag.replaceFirst("\"" + src + "\"", "\"data:" + mime + ";base64," + base64(bytes) + "\""))
            embedded++
            i = end + 1
        }
        return Result(out.toString(), embedded, missing)
    }

    /** A reference that already stands on its own needs nothing done to it: an absolute URL, or an existing data: URI. */
    private fun isSelfContained(ref: String): Boolean =
        ref.startsWith("data:") || ref.startsWith("#") || ref.contains("://") || ref.startsWith("//")

    private fun mimeFor(ref: String): String? {
        val clean = ref.substringBefore('#').substringBefore('?')
        val dot = clean.lastIndexOf('.')
        if (dot < 0) return null
        return MIME[clean.substring(dot + 1).lowercase()]
    }

    /**
     * THE PICTURE THAT IS NOT THERE SAYS SO IN THE FILE, not only in a log. A dashed red line with the reference in it
     * is visible in a browser, in an email preview and in a printed page, which is where the reader will be when they
     * discover the export is incomplete.
     */
    private fun missingLine(ref: String, unreadable: Boolean): String {
        val why = if (unreadable) "could not be read" else "is not an image type this export can embed"
        return "<p style=\"border:1px dashed #c00;color:#c00;padding:.4rem;margin:.5rem 0\">image not embedded: " +
            escape(ref) + " (" + why + ")</p>"
    }

    private fun attribute(tag: String, name: String): String? {
        val key = name + "=\""
        val at = tag.indexOf(key)
        if (at < 0) return null
        val from = at + key.length
        val to = tag.indexOf('"', from)
        if (to < 0) return null
        return tag.substring(from, to)
    }

    private fun escape(s: String): String = buildString {
        for (c in s) when (c) {
            '&' -> append("&amp;")
            '<' -> append("&lt;")
            '>' -> append("&gt;")
            '"' -> append("&quot;")
            else -> append(c)
        }
    }

    /** The inverse of the escaping [MdHtml] applied to the src it wrote, so `read` sees the reference the document used. */
    private fun unescape(s: String): String = buildString {
        var i = 0
        while (i < s.length) {
            if (s[i] == '&') {
                val rest = s.substring(i)
                val (txt, len) = when {
                    rest.startsWith("&amp;") -> "&" to 5
                    rest.startsWith("&quot;") -> "\"" to 6
                    rest.startsWith("&lt;") -> "<" to 4
                    rest.startsWith("&gt;") -> ">" to 4
                    else -> "" to 0
                }
                if (len > 0) {
                    append(txt)
                    i += len
                    continue
                }
            }
            append(s[i])
            i++
        }
    }

    /** Bytes as a reader reads them: whole kilobytes under a megabyte, one decimal above it. */
    private fun humanSize(bytes: Int): String = when {
        bytes < 1024 -> "$bytes bytes"
        bytes < 1024 * 1024 -> "${(bytes + 1023) / 1024} KB"
        else -> String.format(java.util.Locale.ROOT, "%.1f MB", bytes / 1048576.0)
    }

    private const val ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

    /**
     * Base64 by hand rather than through java.util.Base64, which is not on every Android version this app runs on. The
     * encoder is nine lines and is proven by the tests beside this file against known vectors.
     */
    internal fun base64(data: ByteArray): String {
        val out = StringBuilder((data.size + 2) / 3 * 4)
        var i = 0
        while (i + 2 < data.size) {
            val n = ((data[i].toInt() and 0xff) shl 16) or ((data[i + 1].toInt() and 0xff) shl 8) or (data[i + 2].toInt() and 0xff)
            out.append(ALPHABET[(n ushr 18) and 63])
            out.append(ALPHABET[(n ushr 12) and 63])
            out.append(ALPHABET[(n ushr 6) and 63])
            out.append(ALPHABET[n and 63])
            i += 3
        }
        when (data.size - i) {
            1 -> {
                val n = (data[i].toInt() and 0xff) shl 16
                out.append(ALPHABET[(n ushr 18) and 63])
                out.append(ALPHABET[(n ushr 12) and 63])
                out.append("==")
            }
            2 -> {
                val n = ((data[i].toInt() and 0xff) shl 16) or ((data[i + 1].toInt() and 0xff) shl 8)
                out.append(ALPHABET[(n ushr 18) and 63])
                out.append(ALPHABET[(n ushr 12) and 63])
                out.append(ALPHABET[(n ushr 6) and 63])
                out.append("=")
            }
        }
        return out.toString()
    }
}

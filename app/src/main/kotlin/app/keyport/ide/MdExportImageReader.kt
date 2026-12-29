package app.keyport.ide

import android.content.ContentResolver
import android.net.Uri

/**
 * WHERE AN EXPORTED IMAGE'S BYTES COME FROM, on the device.
 *
 * [MdExportImages] decides what the HTML says; this is the other half - it turns one reference from the document into
 * bytes, or into null when it cannot. It exists as its own file so the rule is written down once, in the place a reader
 * of the export will look for it.
 *
 * TWO KINDS OF REFERENCE, AND THEY ARE NOT THE SAME KIND.
 *
 * A relative reference (`assets/logo.png`, `../img/a.jpg`) is a path inside whatever the document itself is. The
 * document may be a plain file on disk or a file behind a SAF tree the user granted, so the reference is resolved
 * against the document's own Uri first: the same directory, one name. Absolute paths (`/sdcard/...`) are read directly,
 * because a document that spells one out is not asking to be resolved against anything.
 *
 * A `content://` reference is already a Uri and is read through the resolver, which is the only way to read a document
 * the app does not hold a path for.
 *
 * NOT COMPILED IN THIS PATCH, and said plainly rather than implied: this file needs the Android SDK to compile, the
 * call sites that would use it are in MainActivity's two export paths, and neither is changed here. A reader that has
 * never been compiled must not be read as a feature that works.
 */
object MdExportImageReader {

    /**
     * @param resolver the app's ContentResolver
     * @param docUri the document being exported, used to resolve relative references and to read a sibling
     * @return the image bytes, or null when the reference cannot be read (the export then marks it missing)
     */
    fun reader(resolver: ContentResolver, docUri: Uri?): (String) -> ByteArray? = { ref ->
        runCatching {
            when {
                ref.startsWith("content://") -> readUri(resolver, Uri.parse(ref))
                ref.startsWith("file://") -> readUri(resolver, Uri.parse(ref))
                ref.startsWith("/") -> java.io.File(ref).takeIf { it.isFile }?.readBytes()
                else -> sibling(resolver, docUri, ref)
            }
        }.getOrNull()
    }

    /**
     * A relative reference, resolved the way the document's own storage works. A document behind a SAF tree has no
     * directory on disk, so the reference is appended to the document's Uri and read through the resolver, which is what
     * the tree grant is for; a document with a real path is resolved with [java.io.File] and read directly.
     */
    private fun sibling(resolver: ContentResolver, docUri: Uri?, ref: String): ByteArray? {
        if (docUri == null) return null
        val cleaned = ref.removePrefix("./")
        if (docUri.scheme == "file") {
            val path = docUri.path ?: return null
            val dir = path.substringBeforeLast('/', "")
            return java.io.File(dir, cleaned).takeIf { it.isFile }?.readBytes()
        }
        val base = docUri.toString().substringBeforeLast('/')
        return readUri(resolver, Uri.parse(base + "/" + cleaned))
    }

    private fun readUri(resolver: ContentResolver, uri: Uri): ByteArray? =
        runCatching { resolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
}

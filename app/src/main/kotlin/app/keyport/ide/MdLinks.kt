package app.keyport.ide

/**
 * What a tap on a markdown link should do, resolved against the document the link appears in.
 *
 * WHY THIS EXISTS. MdPiece has carried the link url since the flattener was written (MdPreview.kt:25, filled
 * for every span under a link), and the pane has never made it tappable - so on the one device where tapping
 * is the only way to follow a link, a README's links are decoration. The decision of what a tap means is the
 * part that can be tested without a device; handing the result to the browser or to the editor is Android work.
 *
 * The rules are the ones a person expects, and each is its own answer rather than a fallback:
 *   - http(s) opens in the browser;
 *   - a #anchor stays in the pane (there is nothing to open, and the heading is already on screen);
 *   - a relative target opens the sibling document in the same tree or folder, resolved the same way an image
 *     is - a document id built from the tree, never a path with the name appended;
 *   - anything else says why it is not opened, so a dead link is visible rather than silent.
 */
sealed class MdLinkTarget {
    /** An http(s) url to hand to the browser. */
    data class Browser(val url: String) : MdLinkTarget()

    /** A path on this device to open in the editor. */
    data class File(val path: String) : MdLinkTarget()

    /** A content:// document in the same tree, to open in the editor. */
    data class Document(val uri: String) : MdLinkTarget()

    /** A fragment that refers to somewhere in this document. */
    data class Anchor(val fragment: String) : MdLinkTarget()

    /** Something this pane cannot open, with the reason kept. */
    data class Unsupported(val why: String) : MdLinkTarget()
}

object MdLinks {

    fun resolve(docPath: String?, target: String): MdLinkTarget {
        val t = target.trim()
        if (t.isEmpty()) return MdLinkTarget.Unsupported("the link is empty")
        if (t.startsWith("#")) {
            val frag = t.removePrefix("#")
            return if (frag.isEmpty()) MdLinkTarget.Unsupported("the link is a bare '#'") else MdLinkTarget.Anchor(frag)
        }
        val lower = t.lowercase()
        if (lower.startsWith("http://") || lower.startsWith("https://")) return MdLinkTarget.Browser(t)
        if (lower.startsWith("mailto:") || lower.startsWith("tel:")) return MdLinkTarget.Browser(t)
        // a link to a document elsewhere is opened as it stands; the pane does not need its tree
        if (lower.startsWith("content://")) return MdLinkTarget.Document(t)
        val scheme = Regex("^[A-Za-z][A-Za-z0-9+.-]*:").find(t)?.value
        if (scheme != null) return MdLinkTarget.Unsupported("the scheme $scheme is not opened by the preview")
        // the same decode the picture half uses, so a link and a picture to the same name agree
        val clean = MdImages.decodePercent(t.substringBefore('#').substringBefore('?'))
        if (clean.isEmpty()) return MdLinkTarget.Unsupported("the link names no target once its fragment is removed")
        if (docPath != null && docPath.startsWith("content://")) {
            return when (val r = MdImages.resolveInTree(docPath, clean)) {
                is MdImageTarget.Content -> MdLinkTarget.Document(r.uri)
                is MdImageTarget.OutsideDocument -> MdLinkTarget.Unsupported("the link leaves this document's folder (${r.path})")
                is MdImageTarget.Unsupported -> MdLinkTarget.Unsupported(r.why)
                else -> MdLinkTarget.Unsupported("the link could not be resolved in this document's tree")
            }
        }
        return when (val r = MdImages.resolve(docPath, clean)) {
            is MdImageTarget.Local -> MdLinkTarget.File(r.path)
            is MdImageTarget.OutsideDocument -> MdLinkTarget.Unsupported("the link leaves this document's folder (${r.path})")
            is MdImageTarget.Unsupported -> MdLinkTarget.Unsupported(r.why)
            is MdImageTarget.Content -> MdLinkTarget.Document(r.uri)
            is MdImageTarget.Remote -> MdLinkTarget.Browser(r.url)
        }
    }
}

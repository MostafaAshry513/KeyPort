package app.keyport.ide

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * Draws the flattened display model from MdPreview, one item at a time, in a lazy list.
 *
 * This is the part that keeps a large document off the heap: the document lives as [MdItem] data and
 * only the items on screen ever become Compose nodes, so opening a 330 KB file costs the same number
 * of nodes as opening a small one. The previous version put every block into a scrolling Column, which
 * is what ran the process out of memory after a few opens.
 *
 * [Controller] exists so the activity's existing preview keys (J/K, page, home/end) can drive a lazy
 * list, which owns its own scroll state.
 */
object MdPreviewView {

    /** Handle the activity holds so its key bindings keep working against the lazy list. */
    class Controller {
        /**
         * Where the pane opens, in items. The tab owns it, not the pane: MainActivity sets it from the position this
         * document was left at, so reopening a long README lands where the reader was and a second tab on another
         * file never inherits the first one's offset.
         */
        var startIndex: Int = 0
        private var state: LazyListState? = null
        private var scope: CoroutineScope? = null
        private var count: Int = 0

        internal fun attach(state: LazyListState, scope: CoroutineScope, count: Int) {
            this.state = state
            this.scope = scope
            this.count = count
        }

        fun scrollBy(px: Float) {
            val s = state ?: return
            val sc = scope
            if (sc == null) s.dispatchRawDelta(px) else sc.launch { s.scrollBy(px) }
        }

        /** the item the reader is looking at, so it can be remembered when the pane closes */
        fun top(): Int = state?.firstVisibleItemIndex ?: 0

        fun home() { val s = state ?: return; scope?.launch { s.scrollToItem(0) } }

        fun end() {
            val s = state ?: return
            val last = (count - 1).coerceAtLeast(0)
            scope?.launch { s.scrollToItem(last) }
        }

        /**
         * Put an item at the top of the pane. The find strip uses this: Enter on a match has to SHOW the match, or the
         * reader is told "2/24" while looking at the same paragraph they started on. Indices are the pane's own items,
         * which is what MdFind.matches returns, so no translation happens here.
         */
        fun scrollTo(index: Int) {
            val s = state ?: return
            scope?.launch { s.scrollToItem(index.coerceAtLeast(0)) }
        }
    }

    /**
     * A link is underlined and blue in every build; it is CLICKABLE only because of the annotation added here.
     * The pane had no clickable and no LinkAnnotation, so a README's links were decoration - on the one device
     * where tapping is the only way to follow one. A link that cannot be resolved still looks live on purpose:
     * the tap calls back and the activity says why, which is the difference between a dead link that explains
     * itself and a dead link that looks like a broken image.
     */
    private fun styled(pieces: List<MdPiece>, onOpenLink: (String) -> Unit, marks: List<IntRange> = emptyList(),
                       current: Boolean = false): AnnotatedString {
        val built = styledBase(pieces, onOpenLink)
        if (marks.isEmpty()) return built
        // THE MATCHES ARE DRAWN, not only counted: a strip that says "6 matches" while the pane shows none of them makes
        // the reader hunt for each one. The runs are offsets into the text this item draws, which is the same text the
        // count is taken over, so the two cannot disagree.
        val b = AnnotatedString.Builder(built)
        for (r in marks) {
            if (r.first < 0 || r.last + 1 > built.length) continue
            // THE MATCH ENTER LANDED ON IS DARKER than the others: with six runs painted the same, the reader cannot tell
            // which one the counter is talking about
            b.addStyle(SpanStyle(background = if (current) Pal.panel else Pal.line), r.first, r.last + 1)
        }
        return b.toAnnotatedString()
    }

    private fun styledBase(pieces: List<MdPiece>, onOpenLink: (String) -> Unit): AnnotatedString = buildAnnotatedString {
        for (p in pieces) {
            val url = p.link
            if (url != null) {
                withLink(
                    LinkAnnotation.Url(
                        url,
                        TextLinkStyles(style = SpanStyle(color = Color(0xFF6CB6FF), textDecoration = TextDecoration.Underline)),
                        // ui-text 1.7.5 (BOM 2024.10.01) declares `fun interface LinkInteractionListener { fun onClick(link: LinkAnnotation) }`,
                        // so the listener is a SAM lambda and not an anonymous object - the object form was what failed to compile,
                        // because the type it was created against was never imported.
                        LinkInteractionListener { onOpenLink(url) },
                    )
                ) {
                    withStyle(SpanStyle(fontWeight = if (p.bold) FontWeight.Bold else null, fontStyle = if (p.italic) FontStyle.Italic else null)) { append(p.text) }
                }
                continue
            }
            val deco = when {
                p.strike && p.link != null -> TextDecoration.combine(listOf(TextDecoration.LineThrough, TextDecoration.Underline))
                p.strike -> TextDecoration.LineThrough
                p.link != null -> TextDecoration.Underline
                else -> null
            }
            withStyle(
                SpanStyle(
                    fontWeight = if (p.bold) FontWeight.Bold else null,
                    fontStyle = if (p.italic) FontStyle.Italic else null,
                    textDecoration = deco,
                    fontFamily = if (p.code) FontFamily.Monospace else null,
                    background = if (p.code) Pal.line else Color.Unspecified,
                    color = if (p.link != null) Color(0xFF6CB6FF) else Color.Unspecified,
                )
            ) { append(p.text) }
        }
    }

    @Composable
    fun Preview(display: MdDisplay, controller: Controller, onClose: (() -> Unit)? = null, onOpenLink: (String) -> Unit = {},
                onToggle: ((line: Int, checked: Boolean) -> Unit)? = null,
                onJump: ((line: Int) -> Unit)? = null,
                onCopyCode: ((blockId: Int) -> Unit)? = null,
                findActive: Boolean = false, findQuery: String = "", findPos: Int = -1,
                outlineActive: Boolean = false, outlineSel: Int = 0,
                linkSel: Int = -1, linkTargets: List<String> = emptyList()) {
        val state = rememberLazyListState(initialFirstVisibleItemIndex = controller.startIndex)
        // where the matches are, computed once per query: the count, the drawn runs and the line the row reads all come
        // from this one map, so they cannot disagree with each other.
        val marks = remember(display, findQuery) { MdFind.markAll(display.items, findQuery) }
        // the item Enter landed on: with every run painted the same, the reader cannot tell which one the counter means
        val hits = remember(display, findQuery) { MdFind.matches(display.items, findQuery) }
        val currentItem = if (findPos >= 0 && findPos < hits.size) hits[findPos] else -1
        SideEffect {
            if (findQuery.isNotBlank()) {
                val emphasis = marks[currentItem]?.size ?: 0
                android.util.Log.i("KeyPort", "md-find query=\"" + findQuery + "\" hits=" + marks.size + " runs=" +
                    marks.values.sumOf { it.size } + " current=" + currentItem + " emphasis=" + emphasis)
            }
        }
        val scope = rememberCoroutineScope()
        SideEffect { controller.attach(state, scope, display.items.size) }
        Box(Modifier.fillMaxSize().background(Pal.bg)) {
            LazyColumn(state = state, modifier = Modifier.fillMaxSize().padding(16.dp)) {
                items(display.items.size, key = { it }) { i ->
                    Item(display.items[i], onOpenLink, onToggle, onJump, onCopyCode, marks = marks[i].orEmpty(),
                        current = i == currentItem)
                }
                if (display.placeholder) {
                    // Deliberate, not a blank pane: the top of the document is already readable and the
                    // line below says the rest is on its way.
                    item {
                        Text("Rendering preview\u2026", color = Pal.text2, fontSize = 12.sp,
                            modifier = Modifier.padding(top = 10.dp))
                    }
                }
            }
            // THE FIND STRIP SITS AT THE BOTTOM, so it never moves the document under the reader's eye and never shifts
            // the list the way an inserted row would. The count is the whole of this increment; navigation is the next.
            if (findActive) {
                val hits = remember(display, findQuery) { MdFind.matches(display.items, findQuery) }
                val count = when {
                    findQuery.isBlank() -> "type to search"
                    hits.isEmpty() -> "no matches"
                    hits.size == 1 -> "1 match"
                    else -> hits.size.toString() + " matches"
                }
                // the position, once Enter has been pressed: "2/7" says where in the document the reader is
                val where = if (findPos >= 0 && hits.isNotEmpty()) "  " + (findPos + 1) + "/" + hits.size else ""
                Row(Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Pal.panel).padding(horizontal = 10.dp, vertical = 6.dp)) {
                    Text("Find: " + (if (findQuery.isEmpty()) "\u2588" else findQuery), color = Pal.text, fontSize = 13.sp)
                    Text("   " + count + where, color = Pal.text2, fontSize = 13.sp)
                }
            }
            // THE HEADING THE READER IS UNDER, at the top edge, so a long README has a position. It is the nearest
            // heading ABOVE the first visible item: a heading that is itself at the top is already on screen, and above
            // the first heading there is nothing to name, so in both cases the bar draws nothing rather than guessing.
            val stickyAt = MdSticky.headingUnder(display.items, state.firstVisibleItemIndex)
            val sticky = MdSticky.label(display.items, stickyAt)
            if (sticky.isNotEmpty() && !outlineActive) {
                Row(Modifier.align(Alignment.TopCenter).fillMaxWidth().background(Pal.panel).padding(horizontal = 10.dp, vertical = 3.dp)) {
                    Text(sticky, color = Pal.text2, fontSize = 12.sp, maxLines = 1)
                }
            }
            // THE LINK BAR: the pane's links are clickable by touch only, and this app is keyboard first. It sits at the
            // bottom and names the address Enter will open, so the reader is never guessing what a key will do.
            if (linkSel >= 0 && linkTargets.isNotEmpty()) {
                val at = linkSel.coerceIn(0, linkTargets.size - 1)
                Row(Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Pal.panel).padding(horizontal = 10.dp, vertical = 6.dp)) {
                    Text("Link " + (at + 1) + "/" + linkTargets.size + "  " + linkTargets[at], color = Pal.text2, fontSize = 13.sp, maxLines = 1)
                }
            }
            // THE OUTLINE: every heading in the document, so a section thousands of lines down is one key away. It is
            // drawn over the pane rather than replacing it, and Esc leaves the pane exactly where the reader was.
            if (outlineActive) {
                val heads = remember(display) { MdOutline.headings(display.items) }
                // THE WINDOW FOLLOWS THE SELECTION. Drawing the first fourteen only meant a document with more headings
                // than that could be walked with the arrow keys but never seen: the highlight moved off the bottom of a
                // list that never scrolled. The window slides so the chosen heading is always on it.
                val win = MdOutline.window(outlineSel, heads.size, 14)
                Column(Modifier.align(Alignment.TopStart).fillMaxWidth().background(Pal.panel).padding(vertical = 4.dp)) {
                    win.forEach { i ->
                        val at = heads[i]
                        val chosen = i == outlineSel
                        Text(
                            MdOutline.label(display.items, at),
                            color = if (chosen) Pal.hi else Pal.text2,
                            fontSize = 13.sp,
                            maxLines = 1,
                            modifier = Modifier.fillMaxWidth()
                                .background(if (chosen) Pal.line else Color.Transparent)
                                .padding(start = (6 + (MdOutline.level(display.items, at) - 1) * 10).dp, top = 3.dp, bottom = 3.dp),
                        )
                    }
                }
            }
            if (onClose != null) KpIconButton(KpIcons.CLOSE, 18.dp, "Close preview",
                Modifier.align(Alignment.TopEnd).padding(4.dp)) { onClose() }
        }
    }

    /**
     * TEXT IN THE PANE IS SELECTABLE, so a reader can quote a README without going back to the source - which in a
     * keyboard-first app is exactly backwards. It is scoped to prose that carries no control of its own: a paragraph
     * with a link keeps its link taps, a heading keeps its jump, a task box keeps its tick, a code block keeps its copy.
     * A selection container over those would swallow the long-press they rely on, and a preview whose boxes stop ticking
     * is a worse trade than a heading that cannot be copied.
     */
    private fun selectable(pieces: List<MdPiece>): Boolean = pieces.none { it.link != null }

    /** Indent for nesting, and the quote stripe, without needing intrinsic sizes inside a lazy item. */
    private fun Modifier.placed(it: MdItem): Modifier =
        if (it.quote) this.padding(start = 10.dp).background(Color(0xFF26282B)).padding(6.dp)
        else this.padding(start = (it.depth * 10).dp)

    @Composable
    private fun Item(it: MdItem, onOpenLink: (String) -> Unit, onToggle: ((line: Int, checked: Boolean) -> Unit)? = null,
                     onJump: ((line: Int) -> Unit)? = null,
                onCopyCode: ((blockId: Int) -> Unit)? = null,
                findActive: Boolean = false, findQuery: String = "", findPos: Int = -1,
                marks: List<IntRange> = emptyList(), current: Boolean = false) {
        val fg = Pal.text
        when (it) {
            is MdItem.Heading -> Text(styled(it.pieces, onOpenLink, marks, current), color = Pal.hi,
                fontSize = (28 - it.level * 3).coerceAtLeast(14).sp, fontWeight = FontWeight.Bold,
                // a heading is where a reader decides they want the source: the tap closes the pane and puts the caret
                // on that line. Not on a heading the parser could not place (line -1), which would jump to line 1.
                modifier = Modifier.placed(it).padding(top = 12.dp, bottom = 6.dp)
                    .then(if (onJump != null && it.line >= 0) Modifier.clickable { onJump(it.line) } else Modifier))
            is MdItem.Para -> {
                // the lambda, not the call: a composable invoked outside the container emits nothing inside it, which
                // would have shipped a selection container wrapped around an empty box
                val body: @Composable () -> Unit = {
                    Text(styled(it.pieces, onOpenLink, marks, current), color = fg, fontSize = 14.sp,
                        modifier = Modifier.placed(it).padding(vertical = 4.dp))
                }
                if (selectable(it.pieces)) SelectionContainer { body() } else body()
            }
            is MdItem.Code -> Text(it.code, color = Pal.text2, fontFamily = FontFamily.Monospace, fontSize = 12.sp,
                // A CODE LINE IS NOT PROSE: wrapping it breaks mid-token and takes the indentation with it, so the reader
                // cannot tell where the line actually ends. The line stays one line and the block pans sideways instead,
                // which is what the editor does with the same file. softWrap off is what makes the height one line; the
                // scroll is what keeps the rest reachable.
                softWrap = false,
                // a tap copies the WHOLE block, not the chunk under the finger: the id joins the chunks back together
                modifier = Modifier.fillMaxWidth().background(Pal.panel)
                    .then(if (onCopyCode != null && it.blockId >= 0) Modifier.clickable { onCopyCode(it.blockId) } else Modifier)
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 8.dp)
                    .padding(top = if (it.opensBlock) 8.dp else 0.dp, bottom = if (it.closesBlock) 8.dp else 0.dp))
            is MdItem.Checkbox -> Row(Modifier.placed(it).then(
                // the box is the control, not the whole line: a tap on the text must still select it
                if (onToggle != null && it.line >= 0) Modifier.clickable { onToggle(it.line, it.checked) } else Modifier
            )) {
                // a glyph rather than a drawn Box, so the state is in the accessibility tree as text and a row
                // can read it: \u2611 checked, \u2610 unchecked
                Text(if (it.checked) "\u2611 " else "\u2610 ", color = if (it.checked) Pal.hi else fg, fontSize = 14.sp)
                Text(styled(it.pieces, onOpenLink, marks, current), color = fg, fontSize = 14.sp)
            }
            is MdItem.Bullet -> {
                val line: @Composable () -> Unit = {
                    Row(Modifier.placed(it)) {
                        Text(it.marker, color = fg, fontSize = 14.sp)
                        Text(styled(it.pieces, onOpenLink, marks, current), color = fg, fontSize = 14.sp)
                    }
                }
                if (selectable(it.pieces)) SelectionContainer { line() } else line()
            }
            is MdItem.TableRow -> Row(Modifier.placed(it).padding(vertical = 2.dp)) {
                it.cells.forEachIndexed { ci, c ->
                    // the author's column alignment, applied inside the same fixed-width cell: a right-aligned column
                    // is right-aligned on screen, which is what a numeric table means
                    Text(styled(c, onOpenLink, marks, current),
                        color = if (it.header) Pal.hi else fg,
                        fontWeight = if (it.header) FontWeight.Bold else null,
                        fontSize = 13.sp,
                        textAlign = when (it.align.getOrNull(ci)) {
                            MdAlign.CENTER -> TextAlign.Center
                            MdAlign.RIGHT -> TextAlign.End
                            else -> TextAlign.Start
                        },
                        // THE COLUMNS SHARE THE WIDTH THEY HAVE. A fixed 110.dp cell put a five-column table past the
                        // edge of a phone screen with no way to reach it; weight divides the row instead, so a wide table
                        // fits and a narrow one spreads. The alignment above still lands inside the cell it belongs to.
                        modifier = Modifier.weight(1f).padding(2.dp))
                }
            }
            is MdItem.Rule -> Text("\u2500".repeat(30), color = Color(0xFF5A5D63),
                modifier = Modifier.placed(it).padding(vertical = 6.dp))
            is MdItem.Image -> MdImageItem(it)
            is MdItem.Pending -> Column(Modifier.placed(it)) {
                for (line in it.lines) Text(line, color = Pal.text2, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
            }
        }
    }

    /**
     * A markdown image. A local file is decoded at a bounded size and drawn; everything else is a labelled
     * line rather than a broken picture, because the reason matters: a remote url is not fetched (a preview
     * does not make network requests the user did not ask for), a data: uri is not decoded, a target outside
     * the document's folder is named, and a file that will not decode says which path it looked at.
     */
    @Composable
    private fun MdImageItem(it: MdItem.Image) {
        val label = it.alt.ifEmpty { "image" }
        when (val t = it.target) {
            is MdImageTarget.Local -> {
                val bmp = androidx.compose.runtime.remember(t.path) { decodeCapped(t.path) }
                if (bmp != null) {
                    Image(
                        bitmap = bmp.asImageBitmap(),
                        contentDescription = label,
                        contentScale = ContentScale.FillWidth,
                        modifier = Modifier.placed(it).fillMaxWidth().padding(vertical = 6.dp),
                    )
                } else {
                    Text("[$label: cannot read ${t.path}]", color = Pal.text2, fontSize = 12.sp,
                        modifier = Modifier.placed(it).padding(vertical = 4.dp))
                }
            }
            is MdImageTarget.Content -> {
                val ctx = androidx.compose.ui.platform.LocalContext.current
                val bmp = androidx.compose.runtime.remember(t.uri) { decodeContent(ctx, t.uri) }
                if (bmp != null) {
                    Image(
                        bitmap = bmp.asImageBitmap(),
                        contentDescription = label,
                        contentScale = ContentScale.FillWidth,
                        modifier = Modifier.placed(it).fillMaxWidth().padding(vertical = 6.dp),
                    )
                } else {
                    Text("[$label: cannot read ${t.uri}]", color = Pal.text2, fontSize = 12.sp,
                        modifier = Modifier.placed(it).padding(vertical = 4.dp))
                }
            }
            is MdImageTarget.Remote -> Text("[$label: ${t.url} — not loaded in the preview]", color = Pal.text2, fontSize = 12.sp,
                modifier = Modifier.placed(it).padding(vertical = 4.dp))
            is MdImageTarget.Unsupported -> Text("[$label: ${t.why}]", color = Pal.text2, fontSize = 12.sp,
                modifier = Modifier.placed(it).padding(vertical = 4.dp))
            is MdImageTarget.OutsideDocument -> Text("[$label: outside this document — ${t.path}]", color = Pal.text2, fontSize = 12.sp,
                modifier = Modifier.placed(it).padding(vertical = 4.dp))
        }
    }

    /**
     * Decodes at most [MAX_IMAGE_PX] on the long edge. A 12 MP photo decoded at full size is ~48 MB of heap
     * for a row that is at most a phone screen wide, so the sample size is computed from the bounds first and
     * the pixels are only allocated once. Returns null for a file that is not there or not an image.
     */
    private fun decodeCapped(path: String): android.graphics.Bitmap? {
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
            var sample = 1
            while (bounds.outWidth / sample > MAX_IMAGE_PX || bounds.outHeight / sample > MAX_IMAGE_PX) sample *= 2
            BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })
        } catch (_: Throwable) {
            null
        }
    }

    /**
     * Decodes a content:// image through the resolver, bounded twice: at most [MAX_IMAGE_BYTES] are read, and
     * the bitmap is sampled down like a file's. A tree document has no path to hand BitmapFactory, which is why
     * this path exists at all - and why the previous version, which called decodeFile on a uri, could not have
     * worked for any image in a tree.
     */
    private fun decodeContent(ctx: android.content.Context, uri: String): android.graphics.Bitmap? {
        return try {
            val bytes = ctx.contentResolver.openInputStream(android.net.Uri.parse(uri))?.use { ins ->
                val buf = java.io.ByteArrayOutputStream()
                val chunk = ByteArray(64 * 1024)
                var total = 0
                while (true) {
                    val n = ins.read(chunk)
                    if (n <= 0) break
                    total += n
                    if (total > MAX_IMAGE_BYTES) return null
                    buf.write(chunk, 0, n)
                }
                buf.toByteArray()
            } ?: return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
            var sample = 1
            while (bounds.outWidth / sample > MAX_IMAGE_PX || bounds.outHeight / sample > MAX_IMAGE_PX) sample *= 2
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
        } catch (_: Throwable) {
            null
        }
    }

    private const val MAX_IMAGE_BYTES = 8 * 1024 * 1024
    private const val MAX_IMAGE_PX = 1024
}

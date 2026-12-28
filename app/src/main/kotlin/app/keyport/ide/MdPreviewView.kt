package app.keyport.ide

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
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
        /** The model this controller drives. Kept so a line can be answered without the caller holding the items too. */
        private var items: List<MdItem> = emptyList()

        internal fun attach(state: LazyListState, scope: CoroutineScope, count: Int, items: List<MdItem>) {
            this.state = state
            this.scope = scope
            this.count = count
            this.items = items
        }

        /**
         * Move the pane so the item containing [line] is at the top. A line with no answer (-1: a footnote body, or a
         * model that carries no lines) leaves the pane exactly where it is, which is what the reader expects when the
         * caret moves inside a block the pane is already showing.
         */
        fun syncToLine(line: Int) {
            if (items.isEmpty()) return
            val index = MdScrollSync.itemForLine(items, line)
            if (index >= 0) jumpTo(index)
        }

        /**
         * The document line at the top of the pane, or -1 when this model has no lines - the editor keeps its caret
         * where it is rather than jumping to the start of the file.
         */
        fun topLine(): Int = if (items.isEmpty()) -1 else MdScrollSync.lineForItem(items, top())

        /**
         * The matches of the current search and which one the reader is on.
         *
         * THEY ARE COMPOSE STATE, not plain fields: the pane recomposes to paint them, and a search that only updated a
         * field would find the text and show nothing until the next unrelated redraw.
         */
        val findHits = androidx.compose.runtime.mutableStateOf<List<MdFind.Hit>>(emptyList())
        val findCurrent = androidx.compose.runtime.mutableStateOf<MdFind.Hit?>(null)

        /** Search [query] from the top, move the pane to the first match, and return what to tell the reader. */
        fun find(query: String): String {
            findHits.value = MdFind.findAll(items, query)
            findCurrent.value = findHits.value.firstOrNull()
            findCurrent.value?.let { jumpTo(it.item) }
            return MdFind.status(findHits.value, findCurrent.value)
        }

        fun nextMatch(): String {
            findCurrent.value = MdFind.next(findHits.value, findCurrent.value)
            findCurrent.value?.let { jumpTo(it.item) }
            return MdFind.status(findHits.value, findCurrent.value)
        }

        fun previousMatch(): String {
            findCurrent.value = MdFind.previous(findHits.value, findCurrent.value)
            findCurrent.value?.let { jumpTo(it.item) }
            return MdFind.status(findHits.value, findCurrent.value)
        }

        /** Clearing the search also clears the bands: a highlight nobody asked for any more is a lie about the text. */
        fun clearFind() {
            findHits.value = emptyList()
            findCurrent.value = null
        }

        fun scrollBy(px: Float) {
            val s = state ?: return
            val sc = scope
            if (sc == null) s.dispatchRawDelta(px) else sc.launch { s.scrollBy(px) }
        }

        /** the item the reader is looking at, so it can be remembered when the pane closes */
        fun top(): Int = state?.firstVisibleItemIndex ?: 0

        fun home() { val s = state ?: return; scope?.launch { s.scrollToItem(0) } }

        /** Move the pane so item [index] is at the top, the way home() and end() land. Clamped, so a stale index
         *  from a document that shrank since the link was drawn cannot throw. */
        fun jumpTo(index: Int) {
            val s = state ?: return
            scope?.launch { s.scrollToItem(index.coerceIn(0, (count - 1).coerceAtLeast(0))) }
        }

        fun end() {
            val s = state ?: return
            val last = (count - 1).coerceAtLeast(0)
            scope?.launch { s.scrollToItem(last) }
        }
    }

    /**
     * A link is underlined and blue in every build; it is CLICKABLE only because of the annotation added here.
     * The pane had no clickable and no LinkAnnotation, so a README's links were decoration - on the one device
     * where tapping is the only way to follow one. A link that cannot be resolved still looks live on purpose:
     * the tap calls back and the activity says why, which is the difference between a dead link that explains
     * itself and a dead link that looks like a broken image.
     */
    /**
     * The matches, painted onto text that is already styled.
     *
     * A BAND RATHER THAN A REWRITE: the runs the text was built from stay exactly as they are, and the matches are added
     * as background ranges on top. The current match is the darker band, which is the only thing that tells the reader
     * which of five hits the pane is looking at.
     */
    private fun highlight(base: AnnotatedString, hits: List<MdFind.Hit>, current: MdFind.Hit?): AnnotatedString {
        if (hits.isEmpty()) return base
        val extra = hits.map {
            AnnotatedString.Range(
                SpanStyle(background = if (it == current) Color(0xFF7A5D00) else Color(0x55FFC107)),
                it.start.coerceIn(0, base.length),
                it.end.coerceIn(0, base.length),
            )
        }
        return AnnotatedString(base.text, base.spanStyles + extra, base.paragraphStyles)
    }

    private fun styled(pieces: List<MdPiece>, onOpenLink: (String) -> Unit): AnnotatedString = buildAnnotatedString {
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
                onToggle: ((line: Int, checked: Boolean) -> Unit)? = null, onVisibleLine: ((Int) -> Unit)? = null) {
        val state = rememberLazyListState(initialFirstVisibleItemIndex = controller.startIndex)
        val scope = rememberCoroutineScope()
        SideEffect { controller.attach(state, scope, display.items.size, display.items) }
        // THE LINE AT THE TOP OF THE PANE, reported as the reader scrolls. It is collected rather than pushed from the key
        // handlers because the pane also scrolls by fling and by the scrollbar, and a caret that only followed the keys
        // would be wrong the moment a finger touched the screen. A -1 is passed through: the caller decides, and an item
        // with no line is not a reason to move anything.
        if (onVisibleLine != null) {
            androidx.compose.runtime.LaunchedEffect(state, display.items) {
                androidx.compose.runtime.snapshotFlow { state.firstVisibleItemIndex }
                    .collect { i -> onVisibleLine(MdScrollSync.lineForItem(display.items, i)) }
            }
        }
        Box(Modifier.fillMaxSize().background(Pal.bg)) {
            LazyColumn(state = state, modifier = Modifier.fillMaxSize().padding(16.dp)) {
                // TEXT IN THE PREVIEW IS SELECTABLE, ONE ITEM AT A TIME. Nothing in this pane could be selected except a
                // code block, which got its own copy button, so a reader who wanted one sentence of a README had to open
                // the file in the editor to take it.
                //
                // PER ITEM, NOT AROUND THE LazyColumn: a SelectionContainer around a LazyColumn does not let a selection
                // cross item boundaries - the items are composed lazily and each is its own node - and the request for
                // cross-item selection in Compose is still answered with a third-party container. A per-item container is
                // what the framework supports today, and the item key is what keeps a selection attached to its item when
                // the list recycles.
                items(display.items.size, key = { it }) { i ->
                    androidx.compose.foundation.text.selection.SelectionContainer {
                        Item(
                            display.items[i], onOpenLink, onToggle, display.items,
                            mine = controller.findHits.value.filter { it.item == i },
                            currentHit = controller.findCurrent.value?.takeIf { it.item == i },
                        )
                    }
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
            if (onClose != null) KpIconButton(KpIcons.CLOSE, 18.dp, "Close preview",
                Modifier.align(Alignment.TopEnd).padding(4.dp)) { onClose() }
        }
    }

    /** Indent for nesting, and the quote stripe, without needing intrinsic sizes inside a lazy item. */
    private fun Modifier.placed(it: MdItem): Modifier =
        if (it.quote) this.padding(start = 10.dp).background(Color(0xFF26282B)).padding(6.dp)
        else this.padding(start = (it.depth * 10).dp)

    @Composable
    private fun Item(
        it: MdItem,
        onOpenLink: (String) -> Unit,
        onToggle: ((line: Int, checked: Boolean) -> Unit)? = null,
        siblings: List<MdItem> = emptyList(),
        mine: List<MdFind.Hit> = emptyList(),
        currentHit: MdFind.Hit? = null,
    ) {
        val fg = Pal.text
        when (it) {
            is MdItem.Heading -> Text(highlight(styled(it.pieces, onOpenLink), mine, currentHit), color = Pal.hi,
                fontSize = (28 - it.level * 3).coerceAtLeast(14).sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.placed(it).padding(top = 12.dp, bottom = 6.dp))
            is MdItem.Para -> Text(highlight(styled(it.pieces, onOpenLink), mine, currentHit), color = fg, fontSize = 14.sp,
                modifier = Modifier.placed(it).padding(vertical = 4.dp))
            is MdItem.Code -> Column(Modifier.fillMaxWidth().background(Pal.panel)) {
                // THE LANGUAGE THE AUTHOR NAMED, on the block's first slice. A fenced block that said ```kotlin used to
                // draw exactly like one that said nothing; the name was parsed and dropped on the way to the pane.
                val lang = it.language
                if (it.opensBlock && !lang.isNullOrBlank()) Text(lang, color = Pal.text2, fontSize = 11.sp,
                    fontFamily = FontFamily.Monospace, modifier = Modifier.padding(start = 8.dp, top = 6.dp))
                // A COPY ON THE BLOCK, not on the slice under the finger: a long block is several items, so the text is
                // reassembled by MdCodeCopy before anything reaches the clipboard. It is drawn on the block's first slice
                // only, because one block with four copy buttons is four ways to press the wrong one. The clipboard is the
                // one Android call here; which characters belong to the block is decided in MdCodeCopy, where it is tested.
                if (it.opensBlock && siblings.isNotEmpty()) {
                    val ctx = androidx.compose.ui.platform.LocalContext.current
                    Text(
                        MdCodeCopy.labelContaining(siblings, it),
                        color = Pal.text2,
                        fontSize = 11.sp,
                        fontFamily = FontFamily.Monospace,
                        modifier = Modifier.padding(start = 8.dp, top = 2.dp).clickable {
                            val cm = ctx.getSystemService(android.content.Context.CLIPBOARD_SERVICE)
                                as android.content.ClipboardManager
                            cm.setPrimaryClip(
                                android.content.ClipData.newPlainText("code", MdCodeCopy.textContaining(siblings, it)),
                            )
                        },
                    )
                }
                // THE SLICE IS DRAWN WITH THE COLOURS THE EDITOR GIVES THE SAME TOKENS. The block is tokenized whole
                // (a slice has no state of its own, so tokenizing it alone would lose a block comment on its second
                // slice) and this slice is drawn with the runs that fall inside it. When this build has no grammar for
                // the language, or the block is not in the list, the text is the text - one colour, as before.
                val body = androidx.compose.runtime.remember(it) { codeText(it) }
                Text(highlight(body, mine, currentHit), color = Pal.text2, fontFamily = FontFamily.Monospace, fontSize = 12.sp,
                    modifier = Modifier.fillMaxWidth()
                        .padding(horizontal = 8.dp)
                        .padding(top = if (it.opensBlock && lang.isNullOrBlank()) 8.dp else if (it.opensBlock) 2.dp else 0.dp,
                            bottom = if (it.closesBlock) 8.dp else 0.dp))
            }
            is MdItem.Checkbox -> Row(Modifier.placed(it).then(
                // the box is the control, not the whole line: a tap on the text must still select it
                if (onToggle != null && it.line >= 0) Modifier.clickable { onToggle(it.line, it.checked) } else Modifier
            )) {
                // a glyph rather than a drawn Box, so the state is in the accessibility tree as text and a row
                // can read it: \u2611 checked, \u2610 unchecked
                Text(if (it.checked) "\u2611 " else "\u2610 ", color = if (it.checked) Pal.hi else fg, fontSize = 14.sp)
                Text(highlight(styled(it.pieces, onOpenLink), mine, currentHit), color = fg, fontSize = 14.sp)
            }
            // A LOOSE LIST GETS ROOM BETWEEN ITS ITEMS. The parser records tight/loose in ListBlock.tight and the pane
            // drew every list compact, so the blank line an author wrote between two items never reached the screen.
            is MdItem.Bullet -> Row(Modifier.placed(it).padding(vertical = if (it.tight) 0.dp else 4.dp)) {
                Text(it.marker, color = fg, fontSize = 14.sp)
                Text(highlight(styled(it.pieces, onOpenLink), mine, currentHit), color = fg, fontSize = 14.sp)
            }
            is MdItem.TableRow -> Row(Modifier.placed(it).padding(vertical = 2.dp)) {
                // AN EQUAL SHARE OF THE PANE, NOT A FIXED 110dp. Every cell was 110dp wide, so a four-column table was
                // 440dp inside a pane 32dp narrower than the screen: the last column lay past the right edge with
                // nothing to scroll, and the author's fourth column could not be read at all. A weighted cell cannot
                // leave the pane, and the columns still line up across rows without a shared scroll state because the
                // parser pads every row to the header's cell count (a short row arrives as ["1", "", ""]).
                // What this does not do: a very wide table gets taller rather than sideways-scrollable.
                // THE AUTHOR'S OWN COLUMN ALIGNMENT. `:---:` and `---:` were parsed and then dropped here, so every
                // table drew left-aligned; the spec now travels on the row and is applied per cell.
                // A CELL THAT HOLDS A PICTURE DRAWS IT. A piece is text with style flags, so a picture in a cell had
                // nowhere to go and the cell was drawn blank: the picture was parsed, resolved and then dropped. The
                // text keeps its share of the row and the pictures sit under it in the same cell, which is what a
                // browser does with a picture in a table cell.
                for ((ci, c) in it.cells.withIndex()) {
                    val pics = it.cellImages[ci].orEmpty()
                    val cellAlign = when (it.align.getOrNull(ci)) {
                        MdAlign.CENTER -> TextAlign.Center
                        MdAlign.RIGHT -> TextAlign.End
                        else -> TextAlign.Start
                    }
                    // A CELL THAT HOLDS A PICTURE DRAWS IT, under the cell's own text. The two branches are written out
                    // rather than shared through a lambda because the weight is RowScope's: a composable lambda stored in
                    // a local has no RowScope receiver, so `Modifier.weight(1f)` inside one does not compile.
                    if (pics.isEmpty()) {
                        Text(styled(c, onOpenLink),
                            color = if (it.header) Pal.hi else fg,
                            fontWeight = if (it.header) FontWeight.Bold else null,
                            fontSize = 13.sp,
                            textAlign = cellAlign,
                            modifier = Modifier.weight(1f).padding(2.dp))
                    } else {
                        Column(Modifier.weight(1f).padding(2.dp)) {
                            // a cell that is nothing but a picture draws no empty line above it
                            if (c.any { p -> p.text.isNotBlank() })
                                Text(styled(c, onOpenLink),
                                    color = if (it.header) Pal.hi else fg,
                                    fontWeight = if (it.header) FontWeight.Bold else null,
                                    fontSize = 13.sp,
                                    textAlign = cellAlign,
                                    modifier = Modifier.fillMaxWidth())
                            for (p in pics) MdImageItem(p)
                        }
                    }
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
     * A markdown image. A local file is decoded at a bounded size and drawn, and so is a remote one: a README with
     * screenshots is the most common markdown file there is, and a pane that printed "not loaded" for every one of
     * them did not show the document. The remote fetch is bounded rather than free - a byte cap that refuses a
     * picture instead of allocating it, an 8 second timeout, a decode sampled to the same bound the local path uses,
     * and a cache keyed by url and sample so scrolling back does not fetch again (see MdRemoteImages).
     *
     * The rest stay labelled lines rather than broken pictures, because the reason matters: a data: uri is not
     * decoded, a target outside the document's folder is named, and a file that will not decode says which path it
     * looked at.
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
            is MdImageTarget.Remote -> {
                val state = androidx.compose.runtime.produceState<RemoteImageState>(
                    initialValue = RemoteImageState.Loading,
                    key1 = t.url,
                ) {
                    value = RemoteImageState.Loading
                    value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { loadRemoteImage(t.url) }
                }
                when (val s = state.value) {
                    is RemoteImageState.Ready -> Image(
                        bitmap = s.bitmap.asImageBitmap(),
                        contentDescription = label,
                        contentScale = ContentScale.FillWidth,
                        modifier = Modifier.placed(it).fillMaxWidth().padding(vertical = 6.dp),
                    )
                    is RemoteImageState.Loading -> Text("[$label: ${t.url} — loading]", color = Pal.text2, fontSize = 12.sp,
                        modifier = Modifier.placed(it).padding(vertical = 4.dp))
                    is RemoteImageState.Failed -> Text("[$label: ${t.url} — ${s.why}]", color = Pal.text2, fontSize = 12.sp,
                        modifier = Modifier.placed(it).padding(vertical = 4.dp))
                }
            }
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

/**
 * What the pane knows about a remote picture at a moment: it is being fetched, it is a bitmap, or it is a reason.
 * A reason is a row the reader can act on, which is what the placeholder was before the fetch existed.
 */
private sealed class RemoteImageState {
    object Loading : RemoteImageState()
    class Ready(val bitmap: android.graphics.Bitmap) : RemoteImageState()
    class Failed(val why: String) : RemoteImageState()
}

/**
 * ONE CACHE FOR THE PANE, WEIGHED IN BYTES. A README with ten screenshots is ten decodes on every scroll if nothing
 * is kept, and the thing that runs out on a phone is the heap rather than the entry count.
 */
private val remoteImageCache = RemoteImageCache<android.graphics.Bitmap>(MdRemoteImages.MAX_BYTES) { it.byteCount }

/**
 * The sample each url was last decoded at, so the cache can be asked for the entry that exists.
 *
 * THE KEY IS THE URL AND THE SAMPLE, NEVER THE URL ALONE: a picture decoded at one sample and served to a caller
 * that wanted another is a picture drawn at the wrong size. The lookup needs the sample before the decode, and the
 * sample is a function of bounds only the downloaded bytes know, so the last sample used for this url is what the
 * lookup asks for - and a picture whose bounds changed simply decodes again under its new key.
 */
private val remoteImageSamples = object : LinkedHashMap<String, Int>(16, 0.75f, true) {
    override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Int>): Boolean = size > 64
}

/**
 * A code slice as styled text: the block tokenized once, this slice drawn with the runs that fall inside it.
 *
 * THE BLOCK IS TOKENIZED WHOLE. A slice carries no grammar state, so tokenizing the slice alone would lose a block
 * comment on its second slice and a text block on its second line - the two cases the adapter's own test names.
 *
 * A GRAMMAR THIS BUILD DOES NOT HAVE IS NOT AN ERROR: the slice is returned as plain text, which is exactly how the pane
 * drew it before this existed. The work is per visible slice, not per frame: `remember` keys it to the slice.
 */
/**
 * A code slice as styled text, from the runs the loader already put on it.
 *
 * THIS FUNCTION DOES NO TOKENIZING. The block was tokenized once, on the loader's worker, and each slice carries the
 * runs that fall inside it - so drawing a slice costs a string walk and a span per run, which is what a frame can afford.
 * The colour comes from the editor's scheme at draw time, which is why the runs carry a slot rather than a colour.
 */
private fun codeText(slice: MdItem.Code): androidx.compose.ui.text.AnnotatedString {
    if (slice.spans.isEmpty()) return androidx.compose.ui.text.AnnotatedString(slice.code)
    return androidx.compose.ui.text.buildAnnotatedString {
        for (r in slice.spans) {
            val from = r.start.coerceIn(0, slice.code.length)
            val to = r.end.coerceIn(0, slice.code.length)
            if (to <= from) continue
            val piece = slice.code.substring(from, to)
            if (r.colorIndex == MdCodeSpans.PLAIN) append(piece)
            else withStyle(androidx.compose.ui.text.SpanStyle(color = Color(MdCodeHighlight.slotColor(r.colorIndex)))) { append(piece) }
        }
    }
}

private fun cachedRemoteImage(url: String): android.graphics.Bitmap? {
    val sample = remoteImageSamples[url] ?: return null
    return remoteImageCache.get(MdRemoteImages.cacheKey(url, sample))
}

/**
 * Fetches and decodes one remote picture. Never throws: every failure comes back as the sentence the pane prints.
 */
private fun loadRemoteImage(url: String): RemoteImageState {
    cachedRemoteImage(url)?.let { return RemoteImageState.Ready(it) }
    val got = MdRemoteImages.read({
        val connection = java.net.URL(url).openConnection() as java.net.HttpURLConnection
        connection.connectTimeout = 8_000
        connection.readTimeout = 8_000
        connection.instanceFollowRedirects = true
        connection.requestMethod = "GET"
        connection.inputStream
    })
    return when (got) {
        is RemoteImageBytes.Refused -> RemoteImageState.Failed(got.why)
        is RemoteImageBytes.Loaded -> {
            val bytes = got.bytes
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
                RemoteImageState.Failed("the bytes are not a picture")
            } else {
                val sample = MdRemoteImages.sampleFor(bounds.outWidth, bounds.outHeight)
                val bmp = try {
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
                } catch (_: Throwable) {
                    null
                }
                if (bmp == null) {
                    RemoteImageState.Failed("the picture would not decode")
                } else {
                    remoteImageSamples[url] = sample
                    remoteImageCache.put(MdRemoteImages.cacheKey(url, sample), bmp)
                    RemoteImageState.Ready(bmp)
                }
            }
        }
    }
}

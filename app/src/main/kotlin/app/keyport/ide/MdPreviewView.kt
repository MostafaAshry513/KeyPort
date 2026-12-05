package app.keyport.ide

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Draws the flattened display model from MdPreview. Inline styling is already resolved into
 * [MdPiece]s on the worker thread, so a row costs one linear pass here instead of walking a span tree.
 *
 * This file is the Compose half of the preview change and is deliberately small: it mirrors MdView's
 * existing widgets one for one, so the only new thing in it is the source of the styling.
 */
object MdPreviewView {

    private fun styled(pieces: List<MdPiece>): AnnotatedString = buildAnnotatedString {
        for (p in pieces) {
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
    fun Preview(display: MdDisplay, scroll: ScrollState, onClose: (() -> Unit)? = null) {
        Box(Modifier.fillMaxSize().background(Pal.bg)) {
            Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(16.dp)) {
                for (r in display.rows) Row0(r, 0)
                if (display.placeholder) {
                    // Deliberate, not a blank pane: the top of the document is already readable and the
                    // line below says the rest is on its way.
                    Text("Rendering preview\u2026", color = Pal.text2, fontSize = 12.sp,
                        modifier = Modifier.padding(top = 10.dp))
                }
            }
            if (onClose != null) KpIconButton(KpIcons.CLOSE, 18.dp, "Close preview",
                Modifier.align(Alignment.TopEnd).padding(4.dp)) { onClose() }
        }
    }

    @Composable
    private fun Row0(r: MdRow, depth: Int) {
        val fg = Pal.text
        when (r) {
            is MdRow.Heading -> Text(styled(r.pieces), color = Pal.hi,
                fontSize = (28 - r.level * 3).coerceAtLeast(14).sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.padding(top = 12.dp, bottom = 6.dp))
            is MdRow.Para -> Text(styled(r.pieces), color = fg, fontSize = 14.sp, modifier = Modifier.padding(vertical = 4.dp))
            is MdRow.Code -> Text(r.code, color = Pal.text2, fontFamily = FontFamily.Monospace, fontSize = 12.sp,
                modifier = Modifier.fillMaxWidth().background(Pal.panel).padding(8.dp))
            is MdRow.Quote -> Column(Modifier.padding(start = 10.dp).background(Color(0xFF26282B)).padding(6.dp)) {
                for (c in r.rows) Row0(c, depth + 1)
            }
            is MdRow.Bullets -> Column(Modifier.padding(start = (8 + depth * 8).dp)) {
                r.items.forEachIndexed { i, item ->
                    Row {
                        val mark = when {
                            item.checked == true -> "[x] "
                            item.checked == false -> "[ ] "
                            r.ordered -> "${r.start + i}. "
                            else -> "\u2022 "
                        }
                        Text(mark, color = fg, fontSize = 14.sp)
                        Column { for (c in item.rows) Row0(c, depth + 1) }
                    }
                }
            }
            is MdRow.Table -> Column(Modifier.padding(vertical = 6.dp)) {
                Row { for (h in r.header) Text(styled(h), color = Pal.hi, fontWeight = FontWeight.Bold, fontSize = 13.sp, modifier = Modifier.width(110.dp).padding(2.dp)) }
                for (row in r.rows) Row { for (c in row) Text(styled(c), color = fg, fontSize = 13.sp, modifier = Modifier.width(110.dp).padding(2.dp)) }
            }
            is MdRow.Rule -> Text("\u2500".repeat(30), color = Color(0xFF5A5D63), modifier = Modifier.padding(vertical = 6.dp))
            is MdRow.Pending -> Column {
                for (line in r.lines) Text(line, color = Pal.text2, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
            }
        }
    }
}

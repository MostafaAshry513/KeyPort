package app.keyport.ide

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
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

/** Read-only Markdown preview drawn from the parsed model. */
object MdView {
    private fun AnnotatedString.Builder.spans(l: List<MdSpan>) {
        for (s in l) when (s) {
            is MdSpan.Text -> append(s.text)
            is MdSpan.Bold -> withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { spans(s.children) }
            is MdSpan.Italic -> withStyle(SpanStyle(fontStyle = FontStyle.Italic)) { spans(s.children) }
            is MdSpan.Strike -> withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) { spans(s.children) }
            is MdSpan.Code -> withStyle(SpanStyle(fontFamily = FontFamily.Monospace, background = Color(0xFF393B40))) { append(s.text) }
            is MdSpan.Link -> withStyle(SpanStyle(color = Color(0xFF6CB6FF), textDecoration = TextDecoration.Underline)) { spans(s.children) }
            is MdSpan.Image -> append("[image: ${s.alt}]")
            is MdSpan.LineBreak -> append("\n")
            else -> {}
        }
    }

    private fun str(l: List<MdSpan>) = buildAnnotatedString { spans(l) }

    @Composable
    fun Preview(blocks: List<MdBlock>, scroll: ScrollState, onClose: (() -> Unit)? = null) {
        androidx.compose.foundation.layout.Box(Modifier.fillMaxSize().background(Color(0xFF1E1F22))) {
            Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(16.dp)) {
                for (b in blocks) Block(b, 0)
            }
            if (onClose != null) KpIconButton(KpIcons.CLOSE, 18.dp, "Close preview", Modifier.align(androidx.compose.ui.Alignment.TopEnd).padding(4.dp)) { onClose() }   // on-screen exit, same as Esc
        }
    }

    @Composable
    private fun Block(b: MdBlock, depth: Int) {
        val fg = Color(0xFFDFE1E5)
        when (b) {
            is MdBlock.Heading -> Text(str(b.spans), color = Color.White,
                fontSize = (28 - b.level * 3).coerceAtLeast(14).sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.padding(top = 12.dp, bottom = 6.dp))
            is MdBlock.Paragraph -> Text(str(b.spans), color = fg, fontSize = 14.sp, modifier = Modifier.padding(vertical = 4.dp))
            is MdBlock.CodeBlock -> Text(b.code, color = Color(0xFFB0B3B8), fontFamily = FontFamily.Monospace, fontSize = 12.sp,
                modifier = Modifier.fillMaxWidth().background(Color(0xFF2B2D30)).padding(8.dp))
            is MdBlock.BlockQuote -> Column(Modifier.padding(start = 10.dp).background(Color(0xFF26282B)).padding(6.dp)) {
                for (c in b.blocks) Block(c, depth + 1)
            }
            is MdBlock.ListBlock -> Column(Modifier.padding(start = (8 + depth * 8).dp)) {
                b.items.forEachIndexed { i, it ->
                    Row {
                        val mark = when {
                            it.checked == true -> "[x] "
                            it.checked == false -> "[ ] "
                            b.ordered -> "${b.start + i}. "
                            else -> "\u2022 "
                        }
                        Text(mark, color = fg, fontSize = 14.sp)
                        Column { for (c in it.blocks) Block(c, depth + 1) }
                    }
                }
            }
            is MdBlock.Table -> Column(Modifier.padding(vertical = 6.dp)) {
                Row { for (h in b.header) Text(str(h), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 13.sp, modifier = Modifier.width(110.dp).padding(2.dp)) }
                for (r in b.rows) Row { for (c in r) Text(str(c), color = fg, fontSize = 13.sp, modifier = Modifier.width(110.dp).padding(2.dp)) }
            }
            is MdBlock.ThematicBreak -> Text("\u2500".repeat(30), color = Color(0xFF5A5D63), modifier = Modifier.padding(vertical = 6.dp))
            else -> {}
        }
    }
}

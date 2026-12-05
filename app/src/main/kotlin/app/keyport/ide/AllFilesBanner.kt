package app.keyport.ide

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * The all-files banner under the terminal header. Phone width (under 600dp) puts the sentence on up to
 * [AllFilesAccess.bannerMaxLines] lines with the link on its own line below, so no word is cut. Wider
 * windows keep the sentence and the link on one row.
 */
@Composable
fun AllFilesBanner(widthDp: Int, onAllow: () -> Unit, onTextLayout: (TextLayoutResult) -> Unit = {}) {
    val maxLines = AllFilesAccess.bannerMaxLines(widthDp)
    if (widthDp < 600) {
        Column(Modifier.fillMaxWidth().background(Pal.panel).padding(horizontal = 8.dp, vertical = 2.dp)) {
            Text(AllFilesAccess.BANNER_TEXT, color = Pal.dim, fontSize = 11.sp, maxLines = maxLines, onTextLayout = onTextLayout, modifier = Modifier.fillMaxWidth())
            Text(AllFilesAccess.BANNER_LINK, color = Pal.hi, fontSize = 11.sp, modifier = Modifier.align(Alignment.End).clickable { onAllow() }.padding(horizontal = 6.dp, vertical = 3.dp))
        }
    } else {
        Row(Modifier.fillMaxWidth().background(Pal.panel).padding(horizontal = 8.dp, vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(AllFilesAccess.BANNER_TEXT, color = Pal.dim, fontSize = 11.sp, maxLines = maxLines, onTextLayout = onTextLayout, modifier = Modifier.weight(1f))
            Text(AllFilesAccess.BANNER_LINK, color = Pal.hi, fontSize = 11.sp, modifier = Modifier.clickable { onAllow() }.padding(horizontal = 6.dp, vertical = 3.dp))
        }
    }
}

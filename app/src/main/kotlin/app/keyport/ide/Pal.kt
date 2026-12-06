package app.keyport.ide

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb

/** The chrome palette (sidebar, menus, tabs, status bar, find bar, settings, viewers). It follows the editor theme, so a theme change repaints the whole app. */
object Pal {
    private class P(val bg: Long, val panel: Long, val raised: Long, val line: Long, val sel: Long, val hi: Long, val text: Long, val text2: Long, val dim: Long)

    private val table = mapOf(
        "darcula" to P(0xFF1E1F22, 0xFF2B2D30, 0xFF252629, 0xFF393B40, 0xFF2E436E, 0xFFFFFFFF, 0xFFDFE1E5, 0xFFB0B3B8, 0xFF9DA0A8),
        "ayu-dark" to P(0xFF0A0D13, 0xFF131721, 0xFF0D1017, 0xFF232834, 0xFF253A55, 0xFFFFFFFF, 0xFFCBCCC6, 0xFFB3B1AD, 0xFF8A92A3),
        "solarized_dark" to P(0xFF00212B, 0xFF002B36, 0xFF073642, 0xFF0F4A59, 0xFF14566A, 0xFFFDF6E3, 0xFF93A1A1, 0xFF839496, 0xFF7C9099),
        "quietlight" to P(0xFFF5F5F5, 0xFFE8E8E8, 0xFFEFEFEF, 0xFFCFCFCF, 0xFFBFD3F2, 0xFF000000, 0xFF2A2A2A, 0xFF4A4A4A, 0xFF666666),
    )

    var name by mutableStateOf("darcula")

    /** The themes this palette has colours for. Checked against Settings.THEMES, because [p] falls back to
     *  darcula for a name it does not know, which would leave the chrome on one theme and the editor on another. */
    val themeNames: List<String> get() = table.keys.toList()
    private val p: P get() = table[name] ?: table.getValue("darcula")
    val bg: Color get() = Color(p.bg)
    val panel: Color get() = Color(p.panel)
    val raised: Color get() = Color(p.raised)
    val line: Color get() = Color(p.line)
    val sel: Color get() = Color(p.sel)
    val hi: Color get() = Color(p.hi)
    val text: Color get() = Color(p.text)
    val text2: Color get() = Color(p.text2)
    val dim: Color get() = Color(p.dim)

    /** For the View-based screens (the link activity): read the saved theme once, then use the Int forms. */
    fun load(ctx: android.content.Context) { name = ctx.getSharedPreferences("keyport", android.content.Context.MODE_PRIVATE).getString("theme", "darcula") ?: "darcula" }
    val bgI: Int get() = bg.toArgb()
    val hiI: Int get() = hi.toArgb()
    val textI: Int get() = text.toArgb()
    val dimI: Int get() = dim.toArgb()
}

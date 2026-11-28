package app.keyport.ide

import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.KeyEvent
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import io.github.rosemoe.sora.event.SelectionChangeEvent
import io.github.rosemoe.sora.widget.CodeEditor

/**
 * KeyPort: keyboard-first native editor.
 *   Ctrl+O open     Ctrl+N new      Ctrl+S save (Ctrl+Shift+S save as)
 *   Ctrl+W close    Ctrl+Tab / Ctrl+Shift+Tab next / previous tab    Alt+1..9 jump to tab
 *   Ctrl+Alt+T cycle theme
 */
class MainActivity : ComponentActivity() {

    private val docs = mutableStateListOf<Doc>()
    private var active by mutableIntStateOf(0)
    private var cursorText by mutableStateOf("Ln 1, Col 1")
    private var themeName by mutableStateOf("darcula")
    private var editor: CodeEditor? = null

    private val prefs by lazy { getSharedPreferences("keyport", Context.MODE_PRIVATE) }

    private val openLauncher =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            uris.forEach { openUri(it) }
        }

    private val saveAsLauncher =
        registerForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri ->
            val doc = docs.getOrNull(active)
            if (uri != null && doc != null) {
                doc.uri = uri
                doc.name = displayName(uri)
                write(doc)
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        themeName = prefs.getString("theme", "darcula") ?: "darcula"
        Syntax.init(this, themeName)
        restoreSession()
        if (docs.isEmpty()) newDoc()

        setContent {
            MaterialTheme(colorScheme = darkColorScheme()) {
                val bg = Color(0xFF1E1F22)
                Column(Modifier.fillMaxSize().background(bg).statusBarsPadding().navigationBarsPadding()) {
                    TabBar()
                    val doc = docs.getOrNull(active)
                    AndroidView(
                        modifier = Modifier.weight(1f).fillMaxWidth(),
                        factory = { ctx ->
                            CodeEditor(ctx).also { ed ->
                                ed.setTextSize(14f)
                                ed.typefaceText = Typeface.MONOSPACE
                                ed.colorScheme = Syntax.colorScheme()
                                ed.subscribeAlways(SelectionChangeEvent::class.java) { ev ->
                                    cursorText = "Ln ${ev.left.line + 1}, Col ${ev.left.column + 1}"
                                }
                                editor = ed
                            }
                        },
                        update = { ed ->
                            if (doc != null && ed.tag !== doc) {
                                ed.tag = doc
                                ed.setText(doc.content)
                                ed.setEditorLanguage(Syntax.language(doc.scope))
                                ed.requestFocus()
                            }
                        },
                    )
                    Text(
                        text = "${Syntax.languageName(doc?.scope)}   $cursorText   $themeName   " +
                            "Ctrl+O open  Ctrl+S save  Ctrl+W close  Ctrl+Tab switch",
                        color = Color(0xFFB0B3B8),
                        fontSize = 11.sp,
                        modifier = Modifier.fillMaxWidth().background(Color(0xFF2B2D30)).padding(horizontal = 8.dp, vertical = 4.dp),
                        maxLines = 1,
                    )
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun TabBar() {
        Row(
            Modifier.fillMaxWidth().background(Color(0xFF2B2D30)).horizontalScroll(rememberScrollState()),
        ) {
            docs.forEachIndexed { i, d ->
                val isActive = i == active
                Text(
                    text = (if (d.dirty) "\u25CF " else "") + d.name,
                    color = if (isActive) Color.White else Color(0xFF9DA0A8),
                    fontSize = 13.sp,
                    maxLines = 1,
                    modifier = Modifier
                        .background(if (isActive) Color(0xFF1E1F22) else Color(0xFF2B2D30))
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                )
            }
        }
    }

    // Keyboard-first: shortcuts are handled before any view sees the key.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN) {
            val ctrl = event.isCtrlPressed
            val alt = event.isAltPressed
            val shift = event.isShiftPressed
            if (ctrl && !alt) {
                when (event.keyCode) {
                    KeyEvent.KEYCODE_O -> { openLauncher.launch(arrayOf("*/*")); return true }
                    KeyEvent.KEYCODE_N -> { newDoc(); return true }
                    KeyEvent.KEYCODE_S -> { save(shift); return true }
                    KeyEvent.KEYCODE_W -> { closeActive(); return true }
                    KeyEvent.KEYCODE_TAB -> { switchBy(if (shift) -1 else 1); return true }
                }
            }
            if (ctrl && alt && event.keyCode == KeyEvent.KEYCODE_T) { cycleTheme(); return true }
            if (alt && !ctrl && event.keyCode in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_9) {
                val idx = event.keyCode - KeyEvent.KEYCODE_1
                if (idx < docs.size) { active = idx }
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun newDoc() {
        docs.add(Doc(null, "untitled.txt", ""))
        active = docs.size - 1
    }

    private fun switchBy(delta: Int) {
        if (docs.size < 2) return
        active = (active + delta + docs.size) % docs.size
    }

    private fun cycleTheme() {
        val next = Syntax.themes[(Syntax.themes.indexOf(themeName) + 1) % Syntax.themes.size]
        themeName = next
        Syntax.setTheme(next)
        editor?.let { ed ->
            ed.colorScheme = Syntax.colorScheme()
            val doc = docs.getOrNull(active)
            if (doc != null) ed.setEditorLanguage(Syntax.language(doc.scope))
        }
        prefs.edit().putString("theme", next).apply()
    }

    private fun closeActive() {
        val doc = docs.getOrNull(active) ?: return
        if (doc.dirty && !doc.closeArmed) {
            doc.closeArmed = true
            toast("Unsaved changes. Ctrl+S to save, or Ctrl+W again to discard.")
            return
        }
        docs.removeAt(active)
        if (docs.isEmpty()) newDoc()
        active = active.coerceAtMost(docs.size - 1)
        editor?.tag = null // force reload of the new active doc
    }

    private fun openUri(uri: Uri) {
        val existing = docs.indexOfFirst { it.uri == uri }
        if (existing >= 0) { active = existing; return }
        try {
            try {
                contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
            } catch (_: SecurityException) {
            }
            val text = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                ?: error("cannot open file")
            // Replace an untouched empty untitled tab instead of stacking tabs.
            val first = docs.singleOrNull()
            if (first != null && first.uri == null && !first.dirty && first.content.length == 0) docs.clear()
            docs.add(Doc(uri, displayName(uri), text))
            active = docs.size - 1
        } catch (e: Exception) {
            toast("Open failed: ${e.message}")
        }
    }

    private fun save(saveAs: Boolean) {
        val doc = docs.getOrNull(active) ?: return
        if (doc.uri == null || saveAs) saveAsLauncher.launch(doc.name) else write(doc)
    }

    private fun write(doc: Doc) {
        val uri = doc.uri ?: return
        try {
            contentResolver.openOutputStream(uri, "wt")?.bufferedWriter()?.use { it.write(doc.content.toString()) }
                ?: error("cannot open file for writing")
            doc.dirty = false
            doc.closeArmed = false
            toast("Saved ${doc.name}")
            // Extension may have changed (save as): re-apply language.
            editor?.let { it.setEditorLanguage(Syntax.language(doc.scope)) }
        } catch (e: Exception) {
            toast("Save failed: ${e.message}")
        }
    }

    private fun restoreSession() {
        val saved = prefs.getString("open", null)?.split("\n")?.filter { it.isNotBlank() } ?: return
        for (s in saved) {
            val uri = Uri.parse(s)
            try {
                val text = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() } ?: continue
                docs.add(Doc(uri, displayName(uri), text))
            } catch (_: Exception) {
            }
        }
        active = prefs.getInt("active", 0).coerceIn(0, (docs.size - 1).coerceAtLeast(0))
    }

    override fun onPause() {
        super.onPause()
        prefs.edit()
            .putString("open", docs.mapNotNull { it.uri?.toString() }.joinToString("\n"))
            .putInt("active", active)
            .apply()
    }

    private fun displayName(uri: Uri): String =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        } ?: (uri.lastPathSegment ?: "file")

    private fun toast(msg: String) = Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()
}

package app.keyport.ide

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
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import io.github.rosemoe.sora.widget.CodeEditor

/**
 * KeyPort step 1: one editor, open and save from the keyboard.
 *   Ctrl+O  open a file
 *   Ctrl+S  save (Ctrl+Shift+S: save as)
 */
class MainActivity : ComponentActivity() {

    private var editor: CodeEditor? = null
    private var currentUri: Uri? = null
    private var fileName by mutableStateOf("untitled")

    private val openLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) loadFile(uri)
        }

    private val saveAsLauncher =
        registerForActivityResult(ActivityResultContracts.CreateDocument("text/plain")) { uri ->
            if (uri != null) {
                currentUri = uri
                fileName = displayName(uri)
                writeFile(uri)
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme {
                Column(Modifier.fillMaxSize().statusBarsPadding()) {
                    Text(
                        text = "$fileName    Ctrl+O open    Ctrl+S save",
                        style = MaterialTheme.typography.labelMedium,
                        modifier = Modifier.fillMaxWidth().padding(8.dp),
                    )
                    AndroidView(
                        modifier = Modifier.fillMaxSize(),
                        factory = { ctx ->
                            CodeEditor(ctx).also { ed ->
                                ed.setTextSize(14f)
                                ed.typefaceText = Typeface.MONOSPACE
                                ed.setText("# KeyPort\n# Ctrl+O to open a file, Ctrl+S to save.\n")
                                ed.requestFocus()
                                editor = ed
                            }
                        },
                    )
                }
            }
        }
    }

    // Keyboard-first: shortcuts are handled here, before any view sees the key.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN && event.isCtrlPressed) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_O -> {
                    openLauncher.launch(arrayOf("*/*"))
                    return true
                }
                KeyEvent.KEYCODE_S -> {
                    val uri = currentUri
                    if (uri == null || event.isShiftPressed) {
                        saveAsLauncher.launch(if (fileName == "untitled") "untitled.txt" else fileName)
                    } else {
                        writeFile(uri)
                    }
                    return true
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun loadFile(uri: Uri) {
        try {
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
            } catch (_: SecurityException) {
                // Provider does not allow persistable grants; fine for this session.
            }
            val text = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                ?: error("cannot open file")
            editor?.setText(text)
            currentUri = uri
            fileName = displayName(uri)
        } catch (e: Exception) {
            toast("Open failed: ${e.message}")
        }
    }

    private fun writeFile(uri: Uri) {
        try {
            val text = editor?.text?.toString() ?: return
            contentResolver.openOutputStream(uri, "wt")?.bufferedWriter()?.use { it.write(text) }
                ?: error("cannot open file for writing")
            toast("Saved")
        } catch (e: Exception) {
            toast("Save failed: ${e.message}")
        }
    }

    private fun displayName(uri: Uri): String =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        } ?: (uri.lastPathSegment ?: "file")

    private fun toast(msg: String) = Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()
}

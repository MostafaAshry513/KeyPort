package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/**
 * THE PASTE FUNNEL, KEPT A FUNNEL.
 *
 * The link-on-paste feature was first wired into MainActivity's Ctrl+V branch, and it looked right: the branch is
 * reached, the decision is tested, the text comes out as `[the words](url)`. It was also invisible to five other paste
 * entry points Sora already had - the long-press menu, the text action window, the system paste command, Sora's own
 * Ctrl+V and its KEYCODE_PASTE - all of which call `pasteText` directly. On a phone the long-press is the natural
 * gesture, so the feature worked where it was tested and did nothing where it was used.
 *
 * The fix is one override in KpEditor, on the method all of them funnel through. This case is what stops the seventh
 * entry point from appearing unnoticed: it counts the paste call sites in the vendored editor and in this app, and
 * fails when the population changes.
 *
 * A comment listing the six would not do this - it would be a list nobody re-reads, and it would still have been
 * correct on the day the seventh landed. A failing count is the only form of that promise a machine can keep.
 *
 * Run from the REPOSITORY ROOT (like MarkdownThemeTest, which reads app/src/main/assets): the paths below are relative.
 */
class KpEditorPasteEntryPointsTest {

    private val roots = listOf(File("sora-editor/src/main/java"), File("app/src/main/kotlin"))

    /** Every place that calls a paste entry, by file name. Declarations and javadoc links are not calls. */
    private fun callSites(): Map<String, Int> {
        val counts = sortedMapOf<String, Int>()
        for (root in roots) {
            if (!root.isDirectory) continue
            root.walkTopDown()
                .filter { it.isFile && (it.name.endsWith(".java") || it.name.endsWith(".kt")) }
                .forEach { f ->
                    f.readLines().forEach { line ->
                        val t = line.trim()
                        if (!t.contains("pasteText(")) return@forEach
                        if (t.startsWith("*") || t.contains("{@link")) return@forEach
                        if (t.contains("void pasteText(") || t.contains("fun pasteText(")) return@forEach
                        counts[f.name] = (counts[f.name] ?: 0) + 1
                    }
                }
        }
        return counts
    }

    @Test fun everyPasteCallStillGoesThroughTheMethodKpEditorOverrides() {
        val known = mapOf(
            "CodeEditor.java" to 3,            // the no-arg entry, plus the two that hand it clipboard text
            "EditorKeyEventHandler.java" to 2, // Sora's own KEYCODE_V and KEYCODE_PASTE
            "EditorTextActionWindow.java" to 1,
            "EditorContextMenuCreator.kt" to 1, // the long-press menu
            "EditorInputConnection.java" to 1,  // the system paste command
            "MainActivity.kt" to 1,             // the app's own branch, which now only calls through
            "KpEditor.kt" to 1                  // the override's own super call, which is the funnel's floor
        )
        val actual = callSites()
        assertEquals(
            "Paste call sites changed: $actual. If a NEW call site appeared and it calls pasteText(CharSequence), add " +
                "it here - KpEditor.pasteText already sees it. If it inserts text some other way (commitText, " +
                "text.replace, a clipboard read into the buffer), then KpEditor.pasteText never sees it and the " +
                "link-on-paste feature is missing on that path.",
            known,
            actual
        )
    }
}

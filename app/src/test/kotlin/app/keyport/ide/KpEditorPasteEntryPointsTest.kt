package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/**
 * THE PASTE FUNNEL, KEPT A FUNNEL.
 *
 * The link-on-paste feature was first wired into MainActivity's Ctrl+V branch, and it looked right: the branch is
 * reached, its decision is tested, the text comes out as `[the words](url)`. It was also invisible to five other paste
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
 * WHERE THE TREE COMES FROM, AND WHY IT IS NOT THE WORKING DIRECTORY. This case first wrote the two source roots as
 * plain relative paths, which resolve against the JVM's working directory. Gradle runs a test task with its working
 * directory at the MODULE, so on CI both roots resolved to `app/sora-editor/...` and `app/app/...` - neither exists,
 * every root was skipped by the `isDirectory` guard, the scan returned an empty map, and the failure read "Paste call
 * sites changed: {}." rather than "I could not see the tree". It passed only on the machine that ran it from the
 * repository root.
 *
 * The root is now derived from where this class was COMPILED: the code source is the directory the test classes were
 * written to (under `app/build/...` for both the JVM and the Android unit-test task), and the walk goes up from there
 * to the first directory holding `settings.gradle.kts`. That is stable under Gradle because the build directory is
 * inside the module, the module is inside the checkout, and the checkout root is where the settings file is - no
 * working directory, no `user.dir`, and no "try both and use whichever exists", which would be a guess that works until
 * it does not.
 *
 * AND A SCAN THAT SEES NOTHING IS ITS OWN FAILURE. Even with the root resolved, a path change would make the walk find
 * no files and the comparison would then report a map difference - a green-looking guard that scanned nothing, inside
 * the guard for the funnel, which is the exact defect the funnel exists to prevent. A missing root, or a walk that
 * reads zero source files, now fails with its own sentence before any comparison happens.
 */
class KpEditorPasteEntryPointsTest {

    /** The repository root: the first directory above this class's build output that holds settings.gradle.kts. */
    private fun repositoryRoot(): File {
        val codeSource = KpEditorPasteEntryPointsTest::class.java.protectionDomain?.codeSource?.location
            ?: throw AssertionError(
                "cannot find the repository root: this class has no code source, so there is no build directory to " +
                    "walk up from. The paste scan needs the tree it was compiled in and will not guess one."
            )
        val compiled = File(codeSource.toURI())
        var dir: File? = if (compiled.isDirectory) compiled else compiled.parentFile
        val walked = StringBuilder()
        while (dir != null) {
            if (File(dir, "settings.gradle.kts").isFile) return dir
            walked.append(dir.absolutePath).append(" < ")
            dir = dir.parentFile
        }
        throw AssertionError(
            "cannot find the repository root: no directory from $compiled up to the filesystem root holds " +
                "settings.gradle.kts (walked $walked). The paste scan needs the checkout it was compiled in; without " +
                "it every root below would be skipped and the comparison would report an empty population."
        )
    }

    /** The two trees the funnel spans: the vendored editor, and this app's own Kotlin. */
    private val roots: List<File> by lazy {
        val root = repositoryRoot()
        listOf(File(root, "sora-editor/src/main/java"), File(root, "app/src/main/kotlin"))
    }

    /** Every place that calls a paste entry, by file name. Declarations and javadoc links are not calls. */
    private fun callSites(): Map<String, Int> {
        val missing = roots.filterNot { it.isDirectory }
        if (missing.isNotEmpty()) {
            throw AssertionError(
                "the paste scan measured nothing: ${missing.joinToString(", ") { it.absolutePath }} " +
                    (if (missing.size == 1) "is not a directory" else "are not directories") +
                    ", so this run read no source at all. A scan that cannot see its tree is not a pass - it is the " +
                    "same silence a green over zero files would be."
            )
        }
        val counts = sortedMapOf<String, Int>()
        var scanned = 0
        for (root in roots) {
            root.walkTopDown()
                .filter { it.isFile && (it.name.endsWith(".java") || it.name.endsWith(".kt")) }
                .forEach { f ->
                    scanned += 1
                    f.readLines().forEach { line ->
                        val t = line.trim()
                        if (!t.contains("pasteText(")) return@forEach
                        if (t.startsWith("*") || t.contains("{@link")) return@forEach
                        if (t.contains("void pasteText(") || t.contains("fun pasteText(")) return@forEach
                        counts[f.name] = (counts[f.name] ?: 0) + 1
                    }
                }
        }
        if (scanned == 0) {
            throw AssertionError(
                "the paste scan measured nothing: 0 .java or .kt files under " +
                    roots.joinToString(", ") { it.absolutePath } +
                    ". The roots exist and hold no source, so the comparison below would report an empty population " +
                    "as a changed one."
            )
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

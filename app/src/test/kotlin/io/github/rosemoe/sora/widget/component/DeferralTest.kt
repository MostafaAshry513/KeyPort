package io.github.rosemoe.sora.widget.component

import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import app.keyport.ide.KpRobolectricRunner
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.lang.analysis.AnalyzeManager
import io.github.rosemoe.sora.lang.completion.CompletionItem
import io.github.rosemoe.sora.lang.completion.CompletionPublisher
import io.github.rosemoe.sora.lang.completion.SimpleCompletionItem
import io.github.rosemoe.sora.lang.styling.Styles
import io.github.rosemoe.sora.text.CharPosition
import io.github.rosemoe.sora.text.ContentReference
import io.github.rosemoe.sora.widget.CodeEditor
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.concurrent.atomic.AtomicInteger

/**
 * A keystroke that lands inside `cancelCompletionNs` is DEFERRED, not dropped: it must not start a second request at the
 * moment it arrives, and a request must run when the burst stops.
 *
 * WHY THIS TEST AND NOT A DEVICE ROW. ad06db50 made that change and no row can observe it. The device cannot make the
 * burst: `input text "A."` arrives as two key events 185 ms apart (aburst2-ea1f4daa.log), and the tightest injected
 * shape, `input keyevent 29 56`, puts the dot 62 ms after the A - inside the 70 ms window - and STILL logs no
 * `reason=require-throttle` (aburst3-47d8cad8.log), for a reason nobody has named yet. So the deferral has been
 * "implemented, not observed", and this drives it from the code instead of from a keyboard: the test calls the public
 * requireCompletion() twice on a paused looper, which is the same entry point a keystroke reaches.
 *
 * WHAT IT ASSERTS, AND NOTHING ELSE. The count of requests the language actually received. One call inside the window
 * plus a second inside it must leave that count at 1 - the second did not start a request - and idling the looper past
 * `cancelCompletionNs` must take it to 2, which is the deferred request running. A build that dropped the keystroke
 * leaves it at 1 forever; a build that started both immediately reaches 2 before the idle. The control case asserts the
 * other direction, so a test that passes because nothing ever runs cannot pass both.
 *
 * NO TEST-ONLY HOOK. requireCompletion() is public (EditorAutoCompletion.java:843) and the provider is the editor's own
 * language (targetLanguage = editor.getEditorLanguage(), CompletionThread), so the subject is the shipped class with a
 * language that answers instead of a server that does not.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class DeferralTest {

    /** A language whose only job is to say how many requests reached it and hand back two members. */
    private class CountingLanguage : Language {
        val requests = AtomicInteger(0)

        override fun requireAutoComplete(
            content: ContentReference,
            position: CharPosition,
            publisher: CompletionPublisher,
            extraArguments: android.os.Bundle?,
        ) {
            requests.incrementAndGet()
            val items: MutableList<CompletionItem> = ArrayList()
            items.add(SimpleCompletionItem("alpha", "alpha"))
            items.add(SimpleCompletionItem("beta", "beta"))
            publisher.addItems(items)
        }

        override fun getInterruptionLevel(): Int = Language.INTERRUPTION_LEVEL_SLIGHT
        override fun getIndentAdvance(content: ContentReference, line: Int, column: Int): Int = 0
        override fun useTab(): Boolean = false
        override fun getAnalyzeManager(): AnalyzeManager = throw UnsupportedOperationException("no analysis in this fixture")
        override fun destroy() {}
    }

    private fun editorWith(language: Language): Pair<CodeEditor, EditorAutoCompletion> {
        val editor = CodeEditor(ApplicationProvider.getApplicationContext())
        editor.setEditorLanguage(language)
        editor.setText("a")
        editor.setSelection(0, 1)
        return editor to EditorAutoCompletion(editor)
    }

    /**
     * THE SUBJECT: two calls inside the window. The first starts a request; the second must not, and the request it
     * defers must run when the window closes.
     */
    @Test
    fun aSecondCallInsideTheWindowIsDeferredAndRunsAfterIt() {
        val language = CountingLanguage()
        val (editor, completion) = editorWith(language)
        val windowMs = editor.props.cancelCompletionNs / 1_000_000L

        completion.requireCompletion()
        val afterFirst = language.requests.get()
        assertEquals("the first call must start exactly one request, or this fixture measures nothing", 1, afterFirst)

        completion.requireCompletion()
        assertEquals(
            "a second call ${'$'}windowMs ms inside cancelCompletionNs started a request of its own: the keystroke was " +
                "not deferred",
            1,
            language.requests.get(),
        )

        shadowOf(Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(windowMs + 200))
        assertEquals(
            "nothing ran when the burst stopped: the deferred request was dropped, which is the defect ad06db50 fixed",
            2,
            language.requests.get(),
        )
    }

    /**
     * THE CONTROL: two calls further apart than the window. The second is not throttled, so it starts its own request
     * immediately - and it does so WITHOUT the looper being idled, which is what tells this apart from the deferral.
     */
    @Test
    fun aCallOutsideTheWindowStartsItsOwnRequest() {
        val language = CountingLanguage()
        val (editor, completion) = editorWith(language)
        val windowMs = editor.props.cancelCompletionNs / 1_000_000L

        completion.requireCompletion()
        assertEquals(1, language.requests.get())
        Thread.sleep(windowMs + 60)
        completion.requireCompletion()
        assertEquals(
            "a call past cancelCompletionNs was throttled anyway: the guard is wider than the window it names",
            2,
            language.requests.get(),
        )
    }
}

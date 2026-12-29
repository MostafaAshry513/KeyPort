package app.keyport.ide

import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * THE PROMPT-DRIVEN COMMANDS, THROUGH THE ACTIVITY.
 *
 * `sortLinesByColumn`, `copyColumn` and `dedupeRowsByColumn` all ask for their column through `promptInput`, which is not a
 * dialog: it parks the answer callback in `inputAction` and switches the palette into INPUT mode. A test can therefore
 * answer the prompt by invoking that callback — no UI, no shadow dialog — which is what makes these three testable at all.
 *
 * Each case asserts the TEXT or the CLIPBOARD, because that is what the reader keeps.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MainActivityPromptOpsTest {
    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    private fun activity(): MainActivity =
        Robolectric.buildActivity(MainActivity::class.java, Intent()).setup().get()

    private fun ed(a: MainActivity): KpEditor = field(a, "ed1") as KpEditor

    private fun setText(a: MainActivity, text: String) {
        ed(a).setText(text)
        @Suppress("UNCHECKED_CAST") val docs = field(a, "docs") as List<Doc>
        val c = docs[0].content
        c.replace(0, c.length, text)
    }

    private fun call(a: MainActivity, name: String) {
        val m = a.javaClass.getDeclaredMethod(name)
        m.isAccessible = true
        m.invoke(a)
    }

    /** Answer the prompt the last handler opened. */
    @Suppress("UNCHECKED_CAST")
    private fun answer(a: MainActivity, value: String) {
        val action = field(a, "inputAction") as? ((String) -> Unit)
            ?: error("the handler did not open a prompt")
        action(value)
    }

    private fun clip(a: MainActivity): String? =
        (a.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).primaryClip?.getItemAt(0)?.text?.toString()

    @Test fun theColumnSortSortsByTheColumnAnswered() {
        val a = activity()
        setText(a, "b, 2\na, 3\nc, 1\n")
        call(a, "sortLinesByColumn")
        answer(a, "1")
        assertEquals("a, 3\nb, 2\nc, 1\n", ed(a).text.toString())
    }

    @Test fun aColumnBelowOneIsRefusedAndTheTextIsUntouched() {
        val a = activity()
        setText(a, "b, 2\na, 3\n")
        call(a, "sortLinesByColumn")
        answer(a, "0")
        assertEquals("b, 2\na, 3\n", ed(a).text.toString())
    }

    @Test fun theColumnCopyPutsThatColumnOnTheClipboard() {
        val a = activity()
        setText(a, "a, 1\nb, 2\n")
        call(a, "copyColumn")
        answer(a, "2")
        assertEquals("1\n2", clip(a))
    }

    @Test fun theColumnDedupeKeepsTheFirstRowOfEachKey() {
        val a = activity()
        setText(a, "1, apple\n1, pear\n2, plum\n")
        call(a, "dedupeRowsByColumn")
        answer(a, "1")
        assertEquals("1, apple\n2, plum\n", ed(a).text.toString())
    }
}

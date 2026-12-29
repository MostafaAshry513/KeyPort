package app.keyport.ide

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * THE APPLY HALF OF FIVE TEXT HANDLERS, THROUGH THE ACTIVITY.
 *
 * Each of these has a pure function with its own tests (`Fullwidth`, `SmartQuotes`, `EmphasisStrip`, `InvisibleChars`,
 * `TrailingPunct`) and a `MainActivity` handler with NONE: nothing checked that the handler replaces the range it means to,
 * marks the document dirty, or refuses when the pure function answers null. The harness is the one `d0f7f8fa` built - the
 * editor through `ed1`, the handler by name.
 *
 * With no selection the handlers act on the whole document, which is what these cases exercise; the selection path is the
 * same arithmetic and is covered for two of them in `MainActivityBlockOpsTest`.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MainActivityTextOpsTest {
    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    private fun activity(): MainActivity =
        Robolectric.buildActivity(MainActivity::class.java, Intent()).setup().get()

    private fun ed(a: MainActivity): KpEditor = field(a, "ed1") as KpEditor

    private fun call(a: MainActivity, name: String) {
        val m = a.javaClass.getDeclaredMethod(name)
        m.isAccessible = true
        m.invoke(a)
    }

    /**
     * BOTH THE EDITOR AND THE DOCUMENT, deliberately. Some handlers read `ed.text` and some read `doc.content` (the copy
     * commands do), so a test that sets only one of them passes or fails for a reason that has nothing to do with the
     * handler. `MainActivityClipboardOpsTest` learned this the hard way: five cases failed with an untouched clipboard
     * because the document was empty while the editor was not.
     */
    private fun run(text: String, handler: String): String {
        val a = activity()
        ed(a).setText(text)
        @Suppress("UNCHECKED_CAST") val docs = field(a, "docs") as List<Doc>
        val c = docs[0].content
        c.replace(0, c.length, text)
        call(a, handler)
        return ed(a).text.toString()
    }

    @Test fun theFullwidthCharactersFold() {
        assertEquals("a, b", run("a\uFF0C b", "foldFullwidth"))
    }

    @Test fun theSmartQuotesStraighten() {
        assertEquals("\"a\"", run("\u201Ca\u201D", "straightenQuotes"))
    }

    @Test fun theEmphasisGoes() {
        assertEquals("bold", run("**bold**", "stripEmphasis"))
    }

    @Test fun theInvisibleCharactersGo() {
        assertEquals("key", run("ke\u200By", "stripInvisibleChars"))
    }

    @Test fun theTrailingPunctuationGoes() {
        assertEquals("a\nb", run("a,\nb,", "trimTrailingPunctuation"))
    }

    @Test fun aTextWithNothingToChangeIsLeftExactlyAsItIs() {
        assertEquals("plain text", run("plain text", "foldFullwidth"))
        assertEquals("plain text", run("plain text", "straightenQuotes"))
        assertEquals("plain text", run("plain text", "stripEmphasis"))
        assertEquals("plain text", run("plain text", "stripInvisibleChars"))
        assertEquals("plain text", run("plain text", "trimTrailingPunctuation"))
    }
}

package app.keyport.ide

import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/**
 * THE TWO SNIPPET STRIPPERS, RUN ON ANDROID, ON THE PRODUCT'S OWN CODE, WITH A FIXED INPUT AND ITS EXPECTED OUTPUT.
 *
 * Why this is an instrumentation test and not a unit test. A `}` that closes no quantifier is a literal on OpenJDK and a
 * syntax error on Android's ICU-backed java.util.regex, so the whole class of defect is invisible to a host test: the
 * pre-fix code passed every JVM test and threw PatternSyntaxException on the device, which is how the snippet path was
 * down while the build was green. A test that re-implements the pattern in the test proves even less, so this calls
 * `LspFeatures.stripSnippet` and `stripSnippetText` themselves. Both build their Regex inside the call, so on the pre-fix
 * tree the first case throws rather than returning a wrong string - the test goes red there, which is the proof it can.
 *
 * The expected strings are the contract, not a transcript of what the code currently returns: `${1:alpha}` is a snippet
 * placeholder and the committed text is `alpha`; `alpha` is plain text and must come back untouched. That second case is
 * the control - a stripper that returns "" or eats the text passes the first case only if it also destroys the second.
 */
@RunWith(AndroidJUnit4::class)
class SnippetStripAndroidTest {

    /** The LSP path: a server item with insertTextFormat=Snippet, and the same item as plain text. */
    @Test
    fun lspStripperTurnsAPlaceholderIntoItsDefaultAndLeavesPlainTextAlone() {
        assertEquals("a single placeholder carries its default", "alpha", LspFeatures.stripSnippet("\${1:alpha}"))
        assertEquals("a choice placeholder takes its first alternative", "one", LspFeatures.stripSnippet("\${1|one,two|}"))
        assertEquals("the final caret stop is removed too", "alpha", LspFeatures.stripSnippet("\${1:alpha}\$0"))
        assertEquals(
            "nested placeholders are stripped innermost first",
            "foo(bar)",
            LspFeatures.stripSnippet("\${1:foo(\${2:bar})}"),
        )
        assertEquals("CONTROL: plain text is not a snippet and must come back unchanged", "alpha", LspFeatures.stripSnippet("alpha"))
    }

    /** The remote path: the same two inputs through the function the remote completion publisher calls. */
    @Test
    fun remoteStripperTurnsAPlaceholderIntoItsDefaultAndLeavesPlainTextAlone() {
        assertEquals("a single placeholder carries its default", "alpha", stripSnippetText("\${1:alpha}", true))
        assertEquals("a textEdit's newText may carry a tail stop", "alpha", stripSnippetText("\${1:alpha}\$0", true))
        assertEquals("CONTROL: an item that is not a snippet is returned as it arrived", "alpha", stripSnippetText("alpha", false))
        assertEquals(
            "CONTROL: the flag decides, not the text - the same snippet-looking string with isSnippet=false is untouched",
            "\${1:alpha}",
            stripSnippetText("\${1:alpha}", false),
        )
    }
}

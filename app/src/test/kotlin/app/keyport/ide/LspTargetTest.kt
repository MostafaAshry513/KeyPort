package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * A DOCUMENT WITH NO LANGUAGE SERVER IS NOT A PYTHON DOCUMENT.
 *
 * `clientFor` spelled Python as `null` and spelled "no server at all" as `null` too, then ran the Python server for
 * anything null - so every local document that was not Python was served by pylsp: completion asked a Python language
 * server about a Markdown or JavaScript buffer, and every language that is not Python got Python's answers. The two
 * questions are separate now, and `LspTarget.forDoc` is where they are separated, so this test holds the rule without a
 * device and without a server.
 *
 * The cases are the whole decision: Python is served by the bundled pylsp wherever the file lives (a remote .py file is
 * Python before it is remote, which is what hasLspFor already said), a remote document is served by its language's server
 * on the host, and a local document that is neither gets nothing.
 */
class LspTargetTest {

    @Test fun aLocalPythonDocumentIsServedByPylsp() {
        assertEquals("a local .py tab is Python", LspTarget.PYTHON, LspTarget.forDoc("source.python", false, null))
    }

    @Test fun aLocalDocumentThatIsNotPythonHasNoServer() {
        // The defect: these returned the Python server, so the buffer was asked about in the wrong language.
        assertNull("a local Markdown tab has no language server",
            LspTarget.forDoc("text.html.markdown", false, null))
        assertNull("a local JavaScript tab has no local server",
            LspTarget.forDoc("source.js", false, null))
        assertNull("a scope nothing recognises has no server", LspTarget.forDoc("source.unknown", false, null))
        assertNull("a document with no scope at all has no server", LspTarget.forDoc(null, false, null))
    }

    @Test fun aRemoteDocumentIsServedByItsLanguagesServer() {
        assertEquals("a remote .ts tab is served by the TypeScript server", "ts",
            LspTarget.forDoc("source.ts", true, "ts"))
        assertEquals("a remote .go tab is served by the Go server", "go",
            LspTarget.forDoc("source.go", true, "go"))
    }

    @Test fun aRemoteDocumentWhoseLanguageHasNoServerHasNone() {
        // A remote file of a language the host cannot serve must not fall back to pylsp either - that was the other half
        // of the same null.
        assertNull("a remote scope with no server-side language server gets nothing",
            LspTarget.forDoc("text.html.markdown", true, null))
    }

    @Test fun aRemotePythonDocumentIsStillPython() {
        // Python is Python before it is remote: the bundled pylsp serves it, which is what hasLspFor has always said.
        assertEquals("a remote .py tab is still Python", LspTarget.PYTHON,
            LspTarget.forDoc("source.python", true, null))
    }
}

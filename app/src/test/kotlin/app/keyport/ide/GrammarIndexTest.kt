package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The load half of F13: what the app reports when a grammar index does not load.
 *
 * Before this, Syntax.init wrapped the extra index in a bare runCatching and threw the failure away, so a build
 * whose languages-extra.json did not parse lost all fourteen grammars and logged nothing at all - the same visible
 * state as a build that works, until you open a C file and it comes up plain. These methods pin the other behaviour:
 * the failure becomes a line that names the index and carries the exception.
 *
 * The two failure shapes and their messages are the ones the real loader produces, measured by
 * tools/qa/grammar-probe/load/run.sh on a JDK 17 against deliberately broken asset trees - not invented here. What
 * this test cannot do is run that loader: it needs the assets tree and Java 17 bytecode, so the loader is the
 * injected function and the real-file cases stay with the probe.
 */
class GrammarIndexTest {
    private val extra = "textmate/languages-extra.json"

    @Test fun theCountIsWhatTheLoaderRegistered() {
        val load = loadGrammarIndex(extra) { List(14) { Any() } }
        assertNull("a clean load has no error", load.error)
        assertEquals(14, load.grammars)
        assertEquals("tm: textmate/languages-extra.json -> 14 grammars", load.line)
    }

    @Test fun theCountIsNotAConstant() {
        // the same index, a different registry answer: the line follows the loader, not a number in the source
        assertEquals("tm: textmate/languages-extra.json -> 3 grammars", loadGrammarIndex(extra) { List(3) { Any() } }.line)
        assertEquals("tm: textmate/languages-extra.json -> 0 grammars", loadGrammarIndex(extra) { emptyList<Any>() }.line)
    }

    @Test fun aMissingGrammarFileIsReportedNotSwallowed() {
        // what the loader throws when an index entry points at a grammar file that is gone (probe: broken tree A)
        val load = loadGrammarIndex(extra) { throw IllegalArgumentException("grammar file can not be opened") }
        assertNotNull("the failure has to survive as a value", load.error)
        assertEquals(0, load.grammars)
        assertEquals(
            "tm: textmate/languages-extra.json -> unreadable: IllegalArgumentException: grammar file can not be opened",
            load.line,
        )
    }

    @Test fun aScopeMismatchIsReportedTheSameWay() {
        // what the loader throws when a grammar file declares a scopeName the index disagrees with (broken tree B)
        val load = loadGrammarIndex(extra) { throw IllegalStateException("The scope name loaded by the grammar file does not match the declared scope name, it should be source.yaml instead of source.yaml.wrong") }
        assertEquals(
            "tm: textmate/languages-extra.json -> unreadable: IllegalStateException: The scope name loaded by the grammar file does not match the declared scope name, it should be source.yaml instead of source.yaml.wrong",
            load.line,
        )
    }

    @Test fun theLineNamesTheIndexTheCallerAskedFor() {
        // the built-in index fails the same way, and the line must name it rather than the extra one
        val load = loadGrammarIndex("textmate/languages.json") { throw java.io.IOException("stream closed") }
        assertEquals("tm: textmate/languages.json -> unreadable: IOException: stream closed", load.line)
    }
}

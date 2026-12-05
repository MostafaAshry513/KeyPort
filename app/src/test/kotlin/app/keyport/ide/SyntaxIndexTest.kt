package app.keyport.ide

import io.github.rosemoe.sora.langs.textmate.registry.FileProviderRegistry
import io.github.rosemoe.sora.langs.textmate.registry.provider.FileResolver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLog
import java.io.InputStream

/**
 * A grammar index that does not load has to leave a line in the log, and it has to say what actually
 * went wrong.
 *
 * Before this, [Syntax.loadGrammarIndex] built a failure object and init threw it away with
 * `runCatching { }`: a deleted or truncated languages-extra.json lost every language with nothing in
 * logcat, and a corrupt index reported "index has no languages list", which sends whoever reads the
 * log looking for a missing key instead of a parse error.
 *
 * A missing languageConfiguration was silent in the same way: the grammar loaded, so nothing failed,
 * and folding quietly went away because the analyzer needs that file for folding ranges.
 *
 * Every case here runs against a virtual path served by [MapResolver], so nothing depends on the
 * real assets or on what another test already loaded into the registry.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class SyntaxIndexTest {

    private class MapResolver : FileResolver {
        val files = HashMap<String, String>()
        override fun resolveStreamByPath(path: String): InputStream? =
            files[path]?.toByteArray(Charsets.UTF_8)?.inputStream()
    }

    private val tag = "KeyPortSyntax"

    private fun logs() = ShadowLog.getLogsForTag(tag).map { it.msg }

    private fun serve() = files.files

    private val tinyGrammar =
        "{\"scopeName\":\"source.vtest\",\"name\":\"vtest\",\"patterns\":[{\"match\":\"x\",\"name\":\"keyword.other.vtest\"}]}"

    @Before
    fun setUp() {
        ShadowLog.clear()
        if (!registered) {
            FileProviderRegistry.getInstance().addFileProvider(files)
            registered = true
        }
        files.files.clear()
    }

    @Test
    fun aMissingIndexIsLoggedWithItsReason() {
        val result = Syntax.loadGrammarIndex("v/not-here.json")
        assertEquals("index file not found", result.failures.single().reason)
        assertTrue(
            "a missing index has to reach the log: ${logs()}",
            logs().any { it.contains("v/not-here.json") && it.contains("index file not found") },
        )
    }

    @Test
    fun aCorruptIndexReportsTheParseError() {
        serve()["v/broken.json"] = "{\"languages\": [ {\"name\": "
        val result = Syntax.loadGrammarIndex("v/broken.json")
        val reason = result.failures.single().reason
        assertTrue("the parse error has to survive: $reason", reason.contains("not valid JSON"))
        assertTrue("and it has to reach the log: ${logs()}", logs().any { it.contains("v/broken.json") })
    }

    @Test
    fun anIndexWithoutLanguagesSaysWhatItFoundInstead() {
        serve()["v/nolangs.json"] = "{\"foo\": 1}"
        val result = Syntax.loadGrammarIndex("v/nolangs.json")
        val reason = result.failures.single().reason
        assertTrue(reason.contains("no languages list"))
        assertTrue("the top-level key is the useful part: $reason", reason.contains("foo"))
        assertTrue(logs().any { it.contains("v/nolangs.json") })
    }

    @Test
    fun aMissingLanguageConfigurationIsReportedAndTheGrammarStillLoads() {
        serve()["v/vtest.tmLanguage.json"] = tinyGrammar
        serve()["v/noconfig.json"] =
            "{\"languages\":[{\"grammar\":\"v/vtest.tmLanguage.json\",\"name\":\"vtest\"," +
                "\"scopeName\":\"source.vtest\",\"languageConfiguration\":\"v/missing-config.json\"}]}"
        val result = Syntax.loadGrammarIndex("v/noconfig.json")
        assertEquals(listOf("source.vtest"), result.loaded)
        assertEquals(0, result.failures.size)
        assertTrue("the missing configuration has to be reported", result.warnings.single().contains("v/missing-config.json"))
        assertTrue(logs().any { it.contains("v/missing-config.json") })
    }

    @Test
    fun aPresentLanguageConfigurationIsNotReported() {
        serve()["v/vtest2.tmLanguage.json"] =
            "{\"scopeName\":\"source.vtest2\",\"name\":\"vtest2\",\"patterns\":[{\"match\":\"y\",\"name\":\"keyword.other.vtest2\"}]}"
        serve()["v/present-config.json"] = "{\"brackets\":[[\"{\",\"}\"]]}"
        serve()["v/withconfig.json"] =
            "{\"languages\":[{\"grammar\":\"v/vtest2.tmLanguage.json\",\"name\":\"vtest2\"," +
                "\"scopeName\":\"source.vtest2\",\"languageConfiguration\":\"v/present-config.json\"}]}"
        val result = Syntax.loadGrammarIndex("v/withconfig.json")
        assertEquals(listOf("source.vtest2"), result.loaded)
        assertEquals(emptyList<String>(), result.warnings)
        assertEquals(emptyList<String>(), logs())
    }

    @Test
    fun theInitPathLogsBothTheLossAndTheHealthyIndex() {
        serve()["v/broken.json"] = "{\"languages\": ["
        serve()["v/empty.json"] = "{\"languages\": []}"
        Syntax.loadAllIndexes(listOf("v/broken.json", "v/empty.json"))
        assertTrue(
            "the index init loses has to be logged: ${logs()}",
            logs().any { it.contains("v/broken.json") && it.contains("did not load") },
        )
        assertTrue(
            "and the one that worked has to say so: ${logs()}",
            logs().any { it.contains("v/empty.json") && it.contains("grammars loaded") },
        )
    }

    companion object {
        private val files = MapResolver()
        private var registered = false
    }
}

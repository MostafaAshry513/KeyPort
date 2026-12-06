/*
 * Grammar load probe: runs the REAL grammar loader (language-textmate 0.24.4 + tm4e 0.24.4 + joni)
 * against any assets/textmate tree, so a deliberately broken index can be tested.
 *
 * For every probe scope it reports three things:
 *   registration  - did the loader end up with a grammar for that scope
 *   tokenizing    - does that grammar tokenize a one-line sample without throwing
 * The second one matters because tm4e compiles a rule's regex when the rule is reached, so a grammar
 * can load cleanly and still throw on real content (that is how the old YAML family died).
 *
 * Usage: GrammarLoadProbeKt <assetsRoot> <indexPath> <scope>...
 *   e.g. GrammarLoadProbeKt app/src/main/assets textmate/languages-extra.json source.c source.yaml
 */
import io.github.rosemoe.sora.langs.textmate.registry.FileProviderRegistry
import io.github.rosemoe.sora.langs.textmate.registry.GrammarRegistry
import org.eclipse.tm4e.core.grammar.IGrammar
import org.eclipse.tm4e.core.grammar.IStateStack
import java.io.File

private val SAMPLES = mapOf(
    "source.c" to "int main(void) { return 0; }",
    "source.cpp" to "std::vector<int> v;",
    "source.go" to "func main() {}",
    "source.rust" to "fn main() {}",
    "source.ts" to "const x: number = 1;",
    "source.yaml" to "a: 1",
    "source.toml" to "[x]",
    "source.sql" to "select 1;",
    "source.dockerfile" to "FROM alpine",
    "text.html.markdown" to "# heading",
    "source.kotlin" to "val x = 1",
    "source.java" to "class A {}",
    "source.python" to "x = 1",
    "source.json" to "{\"a\": 1}",
    "source.js" to "const x = 1;",
    "source.css" to "a { color: red; }",
    "text.html.basic" to "<p>hi</p>",
    "text.xml" to "<a/>",
    "source.shell" to "echo hi",
)

private fun tokenizes(g: IGrammar, sample: String): String {
    return try {
        var state: IStateStack? = null
        var tokens = 0
        for (line in sample.split('\n')) {
            val r = g.tokenizeLine(line, state, null)
            state = r.ruleStack
            tokens += r.tokens.size
        }
        "ok ($tokens tokens)"
    } catch (t: Throwable) {
        "THREW ${t.javaClass.simpleName}: ${t.message}"
    }
}

fun main(args: Array<String>) {
    if (args.size < 2) {
        println("usage: GrammarLoadProbeKt <assetsRoot> <indexPath> <scope>...")
        return
    }
    val root = File(args[0])
    val index = args[1]
    val probes = if (args.size > 2) args.drop(2) else SAMPLES.keys.toList()

    // read every "textmate/..." path relative to the tree under test instead of the JVM working directory
    FileProviderRegistry.getInstance().addFileProvider { path ->
        val f = File(root, path)
        if (f.isFile) f.inputStream() else null
    }

    val reg = GrammarRegistry.getInstance()
    var thrown: Throwable? = null
    // the returned list is the registry's own answer to "how many grammars did this index register", which is the
    // number Syntax logs in "tm: <index> -> N grammars". -1 means the call threw before returning a list.
    var loaded = -1
    try {
        loaded = reg.loadGrammars(index).size
    } catch (t: Throwable) {
        thrown = t
    }
    println("tree:   ${root.absolutePath}")
    println("index:  $index")
    println("loaded: $loaded grammars")
    println("result: " + (thrown?.let { "${it.javaClass.name}: ${it.message}" } ?: "no exception"))
    var lost = 0
    for (scope in probes) {
        val g = reg.findGrammar(scope)
        if (g == null) {
            lost++
            println("  %-22s MISSING".format(scope))
        } else {
            val sample = SAMPLES[scope] ?: ""
            println("  %-22s registered, tokenizes %s".format(scope, if (sample.isEmpty()) "skipped" else tokenizes(g, sample)))
        }
    }
    println("scopes lost: $lost of ${probes.size}")
}

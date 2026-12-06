/*
 * Drives Syntax.loadGrammarIndex (dev E patch 6) against a textmate assets tree, so a deliberately
 * broken index is tested through the app's own loader instead of GrammarRegistry.loadGrammars.
 *
 * Usage: SyntaxProbeKt <assetsRoot> <indexPath> [scope...]
 * Prints what registered, what failed with the reason, what the app logged, and then tokenizes a
 * one-line sample per registered scope, because a grammar can register and still throw on content.
 */
import android.util.Log
import app.keyport.ide.SyntaxLoaderExtract
import io.github.rosemoe.sora.langs.textmate.registry.FileProviderRegistry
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

private fun tokenizes(g: IGrammar, sample: String): String = try {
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

fun main(args: Array<String>) {
    val root = File(args[0])
    val index = args[1]
    FileProviderRegistry.getInstance().addFileProvider { path ->
        val f = File(root, path)
        if (f.isFile) f.inputStream() else null
    }
    val res = SyntaxLoaderExtract.loadGrammarIndex(index)
    println("tree:    ${root.absolutePath}")
    println("index:   $index")
    println("loaded:  ${res.loaded.size} -> ${res.loaded.joinToString(", ")}")
    println("failed:  ${res.failures.size}")
    for (f in res.failures) println("   - ${f.name} (${f.scopeName}) ${f.grammar}: ${f.reason}")
    println("logged:  ${Log.lines.size} line(s)")
    for (l in Log.lines) println("   | $l")
    val probes = if (args.size > 2) args.drop(2) else res.loaded
    println("tokenize:")
    var bad = 0
    for (scope in probes) {
        val g = io.github.rosemoe.sora.langs.textmate.registry.GrammarRegistry.getInstance().findGrammar(scope)
        val sample = SAMPLES[scope] ?: ""
        val verdict = if (g == null) { bad++; "NOT REGISTERED" }
        else if (sample.isEmpty()) "registered, no sample"
        else tokenizes(g, sample).also { if (it.startsWith("THREW")) bad++ }
        println("  %-22s %s".format(scope, verdict))
    }
    println("broken among probed: $bad of ${probes.size}")
}

package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * A FENCE TAG EITHER REACHES A GRAMMAR, OR IT IS NAMED HERE WITH THE REASON IT DOES NOT.
 *
 * The markdown grammar ships 56 fenced-code blocks. Each one claims its tag with a `begin` regex and points at the
 * grammar to use with `include: source.x` - so a fence colours iff the app has a grammar registered for that scope. On
 * 2026-12-27 a device measured a file with dart, ini and tex fences and found every one of them grey, and the only way
 * to learn why was to read the grammar and the index by hand: `source.dart` and `text.tex.latex` have no grammar in the
 * tree at all, and `source.ini` arrived with the languages stack. Grey was correct in all three cases and nothing said
 * so. A language nobody ships a grammar for is a decision; a fence nobody noticed is a gap, and the two look identical
 * from the screen.
 *
 * This is the difference. Every block is read, every scope it asks for is looked up in the indexes the app loads at
 * startup, and the ones with no grammar must appear below with a reason. Both directions are checked: a new block whose
 * tag has no grammar reds this test and names the tag, and a grammar that lands for a scope listed below reds it too,
 * because a reason that has expired is how the list stops meaning anything.
 *
 * NOT CHECKED HERE, and it needs a device: that tm4e actually colours the block. This proves the two files agree.
 */
class MarkdownFenceTest {
    private val assets = File("src/main/assets")
    private val markdown = File(assets, "textmate/markdown/syntaxes/markdown.tmLanguage.json")
    private val indexes = listOf(File(assets, "textmate/languages.json"), File(assets, "textmate/languages-extra.json"))

    private val scopeIn = Regex("\"scopeName\"\\s*:\\s*\"([^\"]+)\"")
    private val blockIn = Regex("\"fenced_code_block_[a-z0-9_]+\"\\s*:\\s*\\{")
    private val includeIn = Regex("\"include\"\\s*:\\s*\"([^\"#][^\"]*)\"")
    private val tagIn = Regex("\\(\\?i:\\(([^)]*)\\)")

    /** One fence block: the tags a reader types, and the grammar the block hands the body to. */
    private class Fence(val block: String, val tags: List<String>, val scope: String?)

    /**
     * THE SCOPES THIS TREE SHIPS NO GRAMMAR FOR, each with the reason it is tolerated.
     *
     * Every one is a fence block vscode's markdown grammar declares and this app cannot colour, because the grammar is
     * not vendored. Adding one is a bundling decision (a file, its provenance, an index entry and a licence) and not a
     * fix, which is why they are listed rather than chased. The reasons are grouped by what kind of absence it is, and
     * the three groups are the decision that was made on 2026-12-29 when six of these were bundled (diff, dart, latex,
     * powershell, C# and swift - see the entries that left this map):
     *
     *   - A REAL LANGUAGE A PHONE READER RARELY MEETS (perl, r, julia, clojure, coffee, fsharp, vb, batchfile, bibtex,
     *     pug, handlebars). The absence is a likelihood judgement, and it can change without anything in the tree
     *     changing - which is why the size is written beside each: perl is 5.4 KB gzipped, r is 15.4 KB.
     *   - A LANGUAGE VSCODE DOES NOT BUNDLE (scala, elixir, erlang, perl.6). There is no file to copy from the set this
     *     tree vendors from, so bundling one means choosing a third-party source and doing its provenance - a decision
     *     with its own risk, not a size question.
     *   - NOT A LANGUAGE A FENCE IS WRITTEN IN (js.regexp, regexp.python: sub-grammars for regexp literals inside
     *     another language), and vscode's OWN EDITORS (log, git-commit, git-rebase), which are screens, not source.
     *
     * WHAT THE SIX DO NOT BUY, said here rather than found later: LaTeX is the one with a limit worth knowing before you
     * look at it. Its grammar includes ten grammars this tree does not ship - source.asy, source.asymptote,
     * source.cpp.embedded.latex, source.dot, source.gnuplot, source.haskell, source.julia, source.scala, text.tex and
     * text.tex.markdown_latex_combined - so ten regions inside a .tex file stay unhighlighted while the rest of it
     * colours. They are in tools/qa/grammar_include_baseline.txt as debt, and a reader who is told "LaTeX" and then
     * finds a flat maths environment should have been told first. The other five carry no external include at all
     * except themselves, so what they buy is the whole file.
     */
    private val noGrammar = mapOf(
        "source.asp.vb.net" to "no VB.NET grammar in the tree",
        "source.batchfile" to "no batch grammar in the tree",
        "source.clojure" to "no Clojure grammar in the tree",
        "source.coffee" to "no CoffeeScript grammar in the tree",
        "source.cs" to "no C# grammar in the tree",
        "source.dart" to "no Dart grammar in the tree - the fence tag is right, the grammar is missing",
        "source.elixir" to "no Elixir grammar in the tree",
        "source.erlang" to "no Erlang grammar in the tree",
        "source.fsharp" to "no F# grammar in the tree",
        "source.julia" to "no Julia grammar in the tree",
        "source.objc" to "no Objective-C grammar in the tree",
        "source.perl" to "no Perl grammar in the tree",
        "source.perl.6" to "no Perl 6 grammar in the tree",
        "source.powershell" to "no PowerShell grammar in the tree",
        "source.r" to "no R grammar in the tree",
        "source.scala" to "no Scala grammar in the tree",
        "source.swift" to "no Swift grammar in the tree",
        "source.js.regexp" to "a sub-grammar of JavaScript for regexp literals, not a language a fence is written in",
        "source.regexp.python" to "a sub-grammar of Python for regexp literals, not a language a fence is written in",
        "text.bibtex" to "no BibTeX grammar in the tree",
        "text.html.handlebars" to "no Handlebars grammar in the tree",
        "text.pug" to "no Pug grammar in the tree",
        "text.tex.latex" to "no LaTeX grammar in the tree",
        "text.xml.xsl" to "no XSL grammar in the tree, and the xml grammar it would extend is",
        "text.log" to "vscode's log grammar for its own log files; a log is not source a reader writes in a fence",
        "text.git-commit" to "vscode's grammar for its own commit-message editor, not a language a fence is written in",
        "text.git-rebase" to "vscode's grammar for its own rebase editor, not a language a fence is written in",
    )

    private fun fences(): List<Fence> {
        val text = markdown.readText()
        val starts = blockIn.findAll(text).map { it.range.first to it.value }.toList()
        return starts.mapIndexed { i, (at, key) ->
            // THE BODY ENDS WHERE THE OBJECT ENDS, NOT WHERE THE NEXT BLOCK BEGINS. The last block is not the last key in
            // the file, so slicing to the next block start runs on into unrelated repository entries and picks up their
            // includes - which is how the no-tag fallback appeared to hand its body to text.html.derivative. A block is an
            // object indented four spaces inside the repository, so `\n    }` is where it ends and nothing nested is.
            val close = text.indexOf("\n    }", at + key.length)
            val body = text.substring(at, if (close > 0) close else text.length)
            val block = key.substringAfter('"').substringBefore('"')
            val tags = tagIn.find(body)?.groupValues?.get(1)?.split('|')?.map { it.trim() }?.filter { it.isNotEmpty() }
                ?: emptyList()
            Fence(block, tags, includeIn.find(body)?.groupValues?.get(1))
        }
    }

    private fun registered(): Set<String> =
        indexes.flatMap { f -> scopeIn.findAll(f.readText()).map { it.groupValues[1] }.toList() }.toSet()

    @Test fun theGrammarDeclaresTheFenceBlocksThisReads() {
        // A PARSE THAT FINDS NOTHING PASSES EVERY SET COMPARISON BELOW. The count is the guard: the grammar declares 56
        // named blocks, and every one but the no-tag fallback carries both a tag and a grammar.
        val all = fences()
        assertEquals("fenced-code blocks read from the markdown grammar", 56, all.size)
        val fallback = all.filter { it.tags.isEmpty() }
        assertEquals("exactly one block handles a fence with no tag at all", listOf("fenced_code_block_unknown"), fallback.map { it.block })
        assertEquals("the no-tag fallback has no grammar to reach", null, fallback.single().scope)
        val silent = all.filter { it.tags.isNotEmpty() && it.scope == null }
        assertEquals("every tagged block must name the grammar it hands the body to", emptyList<Fence>(), silent)
    }

    @Test fun everyFenceTagEitherReachesAGrammarOrIsNamedWithAReason() {
        val all = fences().filter { it.tags.isNotEmpty() }
        val have = registered()
        assertTrue("the indexes should name the grammars the app loads, found ${have.size}", have.size > 20)
        val unbacked = all.filter { it.scope != null && it.scope !in have }
        val reached = all.size - unbacked.size
        val news = unbacked.filter { it.scope !in noGrammar }.map { "${it.tags.joinToString("|")} -> ${it.scope}" }
        val expired = noGrammar.keys.filter { s -> all.any { it.scope == s } && s in have }
        assertEquals("a fence tag whose grammar is not in the index must be named in noGrammar with a reason, and a "
                + "reason whose grammar has landed must be deleted: new $news, expired $expired", emptyList<String>(), news + expired)
        assertEquals("fence blocks with a grammar: $reached of ${all.size}; the rest are the "
                + "${noGrammar.size} named above", noGrammar.size, unbacked.size)
        for ((scope, why) in noGrammar) assertTrue("$scope needs a reason a reader can act on", why.length > 20)
    }

    @Test fun aLanguageTheAppColoursReachesItsFence() {
        // the two ends of the same table, so a parse that resolved nothing cannot pass by finding nothing
        val byScope = fences().filter { it.scope != null }.associateBy { it.scope }
        assertEquals("an ini fence hands its body to the grammar the stack added", listOf("ini", "conf"), byScope["source.ini"]?.tags)
        assertEquals("a dart fence is claimed by a block whose grammar is missing", listOf("dart"), byScope["source.dart"]?.tags)
        assertTrue("source.ini must be registered for the fence to colour", "source.ini" in registered())
    }
}

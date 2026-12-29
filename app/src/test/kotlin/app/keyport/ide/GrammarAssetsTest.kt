package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The index and the assets are two files that have to agree, and until now nothing checked that they did: a typo in a
 * grammar's path, or a grammar file whose scopeName disagrees with its entry, makes the loader throw and that language
 * open as plain text. 0068 turned that throw into a line, but the line is only read on a device, one language at a
 * time, by a row that has to open the file.
 *
 * This reads the tree as it ships and proves the two files agree. It is not the loader - that needs Android's asset
 * manager and a registry - so it does not prove tm4e compiles the grammar; the F13 rows are what say the app resolved
 * the scope on a build.
 */
class GrammarAssetsTest {
    private val assets = File("src/main/assets")
    private val index = File(assets, "textmate/languages-extra.json")
    private val entry = Regex(
        "\\{\\s*\"grammar\"\\s*:\\s*\"([^\"]+)\"\\s*,\\s*\"name\"\\s*:\\s*\"([^\"]+)\"\\s*,\\s*\"scopeName\"\\s*:\\s*\"([^\"]+)\"\\s*}"
    )
    private val scopeIn = Regex("\"scopeName\"\\s*:\\s*\"([^\"]+)\"")

    private fun entries() = entry.findAll(index.readText()).map { it.groupValues }.toList()

    @Test fun everyIndexedGrammarIsInTheTreeAndDeclaresTheScopeTheIndexNames() {
        val all = entries()
        assertTrue("the index should list grammars, found ${all.size}", all.isNotEmpty())
        for (v in all) {
            val (_, path, name, scope) = v
            val f = File(assets, path)
            assertTrue("$name: the index names $path and the tree has no such file", f.exists())
            assertEquals("$name: the grammar's own scopeName and the index's must agree", scope, scopeIn.find(f.readText())?.groupValues?.get(1))
        }
    }

    /**
     * EVERY GRAMMAR IN THE INDEX HAS TO BE ONE A FILE CAN REACH.
     *
     * This is the assertion that was missing when six grammars landed tonight: languages-extra.json listed diff, dart,
     * LaTeX, PowerShell, C# and Swift, the loader registered all six, and the test above proved each file exists and
     * declares the scope the index names - while no extension in Syntax's table named any of them. scopeFor answered
     * null, the app fell back to plain text, and the grammar was loaded, registered and never asked for. Six grammars,
     * a green CI, and not one of them usable by opening a file.
     *
     * "The index parses" and "the files are there" are statements about files. This one is about a user opening one:
     * the scope the index registers must be a scope the colouring can produce, from the tables that decide the
     * colouring rather than from a copy of them.
     *
     * THE EXCEPTIONS ARE NAMED WITH THEIR REASONS, and each is a grammar no file should reach - a variant another
     * grammar embeds, or an alias a fenced code block asks for. The second assertion fails if one of them becomes
     * reachable, so this list cannot quietly become a place a forgotten language hides.
     */
    @Test fun everyGrammarInTheIndexCanBeReachedByAFile() {
        val reachable = Syntax.scopes() + ConfigNames.scopes()
        val notALanguageAFileOpens = mapOf(
            // THE FIVE YAML SCOPES ARE EMBEDDED, TRANSITIVELY, AND THAT WAS MEASURED RATHER THAN ASSUMED. source.yaml
            // includes source.yaml.1.2 twice and source.yaml.embedded once; source.yaml.1.2 in turn includes
            // source.yaml.1.3#directive-YAML, source.yaml.1.1#directive-YAML and source.yaml.1.0#directive-YAML. So all
            // five are reachable as fragments of the grammar a .yaml file gets, and none of them is a file type.
            //
            // THE FIRST VERSION OF THIS COMMENT SAID THREE OF THEM WERE FORGOTTEN REGISTRATIONS, and removing them from
            // the index turned grammar_include_check.py red with three dangling includes (1.2 -> 1.0, 1.1, 1.3). The
            // reason that check exists is that an include is a dependency: a scope listed here has to be one something
            // embeds, not one nobody got round to wiring.
            "source.yaml.embedded" to "a fragment the yaml grammar embeds, not a file type",
            "source.yaml.1.2" to "the yaml dialect source.yaml embeds",
            "source.yaml.1.0" to "embedded by source.yaml.1.2, which source.yaml embeds",
            "source.yaml.1.1" to "embedded by source.yaml.1.2, which source.yaml embeds",
            "source.yaml.1.3" to "embedded by source.yaml.1.2, which source.yaml embeds",
            "source.ini" to "the alias markdown's fenced ini blocks ask for; a .ini file is coloured by the TOML grammar on purpose",
        )
        val unreachable = entries().map { it[3] }.filter { it !in reachable && it !in notALanguageAFileOpens }.sorted()
        assertEquals("these grammars are in the index and no file can reach them, so they are files and not features: " +
            unreachable.joinToString(", "), emptyList<String>(), unreachable)
        val live = notALanguageAFileOpens.keys.filter { it in reachable }
        assertEquals("these scopes are named as ones no file opens and a file reaches them now: " +
            live.joinToString(", "), emptySet<String>(), live.toSet())
    }

    /**
     * AND THE EXTENSIONS, ONE BY ONE. The walk above proves a grammar can be reached by SOME file; this pins WHICH files,
     * because "reachable" is satisfied by one extension while a reader opens the other two and gets plain text. Every
     * pair here is from the language's own package.json in vscode at ad79150, the commit the grammars came from.
     */
    @Test fun theSixNewGrammarsAreReachedByTheExtensionsTheirLanguagesDeclare() {
        val expected = mapOf(
            "diff" to "source.diff", "patch" to "source.diff", "rej" to "source.diff",
            "dart" to "source.dart",
            "ps1" to "source.powershell", "psm1" to "source.powershell", "psd1" to "source.powershell",
            "pssc" to "source.powershell", "psrc" to "source.powershell",
            "cs" to "source.cs", "csx" to "source.cs", "cake" to "source.cs",
            "swift" to "source.swift",
            "tex" to "text.tex.latex", "ltx" to "text.tex.latex", "ctx" to "text.tex.latex",
            // the four vscode gives to its "tex" language, which this tree does not ship: TeX source, coloured by the
            // LaTeX grammar on purpose rather than left plain
            "sty" to "text.tex.latex", "cls" to "text.tex.latex", "bbx" to "text.tex.latex", "cbx" to "text.tex.latex",
        )
        val wrong = expected.filter { (ext, scope) -> Syntax.scopeFor("probe.$ext") != scope }
            .map { (ext, scope) -> "$ext -> ${Syntax.scopeFor("probe.$ext")}, expected $scope" }
        assertEquals("these extensions do not resolve to the scope their language declares: " + wrong.joinToString(", "),
            emptyList<String>(), wrong)
    }

    @Test fun groovyIsIndexedUnderTheScopeThatMakesGradleAColouredFile() {
        // build.gradle is a Groovy build script and the app had no grammar for it: the extension table named neither
        // .gradle nor .groovy, so the file came up plain and Ctrl+/ did nothing in it. Three things have to agree for it
        // to stop being plain - the index entry, the grammar file's own scopeName (checked above for every entry), and
        // the scope CommentSyntax answers for - so this pins the third and names the scope by the one the table uses.
        val scopes = entries().map { it[3] }.toSet()
        assertTrue("groovy must be indexed as source.groovy", "source.groovy" in scopes)
        assertEquals("// ", CommentSyntax.linePrefix("source.groovy"))
        assertEquals("/*" to "*/", CommentSyntax.block("source.groovy"))
    }

    @Test fun phpIsIndexedUnderTheScopeThatMakesAPhpFileAColouredFile() {
        // .php opened as plain text: the extension table named it nowhere, the status line said no grammar, and Ctrl+/
        // did nothing. The grammar embeds six scopes this tree already ships, so the file is HTML with PHP inside it
        // rather than a language of its own - which is why the index entry carries a dependsOn and this test asks the
        // one thing that matters for the chord and the status line.
        val scopes = entries().map { it[3] }.toSet()
        assertTrue("php must be indexed as source.php", "source.php" in scopes)
        assertEquals("// ", CommentSyntax.linePrefix("source.php"))
        assertEquals("/*" to "*/", CommentSyntax.block("source.php"))
    }

    @Test fun theIgnoreGrammarIsIndexedUnderTheScopeConfigNamesAnswers() {
        // A .gitignore is recognised by its whole name, so the scope has to match the one ConfigNames answers and the
        // comment table has to answer for it: a grammar registered under another scope colours the file and leaves
        // Ctrl+/ dead, which is the state the Ruby grammar was in before it was reachable.
        val scopes = entries().map { it[3] }.toSet()
        assertTrue("the ignore grammar must be indexed as source.ignore", "source.ignore" in scopes)
        assertEquals("# ", CommentSyntax.linePrefix("source.ignore"))
        assertEquals("an ignore file has no block comment", null, CommentSyntax.block("source.ignore"))
    }

    @Test fun theMakeGrammarIsIndexedUnderTheScopeConfigNamesAnswers() {
        // A Makefile has no extension either, so the same three things have to agree: the index entry, the grammar's own
        // scopeName (checked above for every entry), and the comment table the chord reads.
        val scopes = entries().map { it[3] }.toSet()
        assertTrue("the make grammar must be indexed as source.makefile", "source.makefile" in scopes)
        assertEquals("# ", CommentSyntax.linePrefix("source.makefile"))
        assertEquals("a Makefile has no block comment", null, CommentSyntax.block("source.makefile"))
    }

    @Test fun theTwoCssPreprocessorsAreIndexedUnderTheScopesTheAppAnswers() {
        // Both take `//` AND `/* */`, which is what separates them from the plain CSS grammar they embed: a chord that
        // answered only the block comment would be half the language.
        val scopes = entries().map { it[3] }.toSet()
        assertTrue("scss must be indexed as source.css.scss", "source.css.scss" in scopes)
        assertTrue("less must be indexed as source.css.less", "source.css.less" in scopes)
        assertEquals("// ", CommentSyntax.linePrefix("source.css.scss"))
        assertEquals("// ", CommentSyntax.linePrefix("source.css.less"))
        assertEquals("/*" to "*/", CommentSyntax.block("source.css.scss"))
        assertEquals("/*" to "*/", CommentSyntax.block("source.css.less"))
    }

    @Test fun theIniAliasIsIndexedAndPointsAtTheGrammarTheAppUsesForIniFiles() {
        // markdown's fenced-code rules ask for source.ini and nothing declared it, so a ```ini block was uncoloured while
        // a .ini file was coloured by the TOML grammar. The alias is the one asset in the tree that is written here
        // rather than vendored, and it carries no rules of its own: it includes source.toml, so INI's syntax stays in
        // the one grammar that already parses it.
        val scopes = entries().map { it[3] }.toSet()
        assertTrue("the ini alias must be indexed as source.ini", "source.ini" in scopes)
        val file = File(assets, "textmate/languages-extra/ini/ini.tmLanguage.json").readText()
        assertTrue("the alias must include the toml grammar rather than carry rules", "source.toml" in file)
    }

    @Test fun rubyIsIndexedUnderTheScopeTheRestOfTheAppUses() {
        // the scope is the key CommentSyntax answers " # " for and the name Syntax.extToScope maps the extension to; a
        // grammar registered under any other scope would colour the file and leave Ctrl+/ dead
        assertTrue("ruby must be indexed as source.ruby", "source.ruby" in entries().map { it[3] }.toSet())
        assertEquals("# ", CommentSyntax.linePrefix("source.ruby"))
    }
}

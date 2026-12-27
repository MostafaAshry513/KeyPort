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

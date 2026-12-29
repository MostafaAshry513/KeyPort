package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A .gradle and a .php file were not on the snippet path at all: languageForFile answered "gradle" and "php", forLanguage
 * answered an empty list for both, and Syntax.language() only wraps a file in SnippetLanguage when the pack is not empty -
 * so the popup in those files had no snippet rows and never could have.
 *
 * WHAT A PACK IS FOR, which is why the Gradle one is five lines. A snippet earns its place when the same thing is written
 * many times in one file; a block written once per file is a template, and offering it in the popup is noise in front of
 * the names the user is typing. `plugins { }`, `dependencies { }` and `android { }` are therefore absent, and the last
 * test fails if one of them is ever added.
 */
class SnippetGroovyPhpTest {
    private fun pack(name: String) = Snippets.forLanguage(Snippets.languageForFile(name))

    @Test fun everyNameOfTheTwoLanguagesSelectsOneLanguage() {
        for (n in listOf("build.gradle", "app/build.gradle", "settings.gradle", "x.gvy", "Deploy.Groovy")) {
            assertEquals("wrong language for $n", "groovy", Snippets.languageForFile(n))
        }
        for (n in listOf("index.php", "/sdcard/kpproj/app/Http/Controller.php", "template.phtml", "INDEX.PHP")) {
            assertEquals("wrong language for $n", "php", Snippets.languageForFile(n))
        }
    }

    @Test fun bothLanguagesAreOnTheSnippetPath() {
        // THIS IS THE CONDITION Syntax.language() APPLIES before it wraps a document in SnippetLanguage: an empty pack
        // means the file never reaches the snippet path, which is the state both were in.
        assertTrue("a .gradle file has no pack", pack("build.gradle").isNotEmpty())
        assertTrue("a .php file has no pack", pack("index.php").isNotEmpty())
    }

    @Test fun theGradlePackIsDependencyLinesAndAPluginId() {
        val rows = SnippetEngine.publishPlan("impl", Snippets.languageForFile("build.gradle"), emptyList()).rows
        // THE PREFIX HIT LEADS. That is the claim, and it is not the same claim as "it is the only row": this asserted
        // the exact list ["impl"] until the subsequence tier landed, and `impl` is a subsequence of both `testImpl` and
        // `androidTestImpl` - two rows this pack declares on purpose. A popup of one row would mean the ranker had lost
        // the related rows; a popup whose first row was not `impl` would mean a subsequence hit had outranked an exact
        // prefix, and a snippet row inserts text, so that one is the dangerous direction and it is what is asserted.
        assertEquals("the exact prefix hit leads", "impl", rows.first().label)
        assertEquals("implementation 'group:artifact:version'", SnippetEngine.plainBody(rows.first().body))
        val declared = pack("build.gradle").map { it.prefix }.toSet()
        assertTrue("every row is a row of this pack: ${rows.map { it.label }}", rows.all { it.label in declared })
        assertEquals("and no row is offered twice", rows.size, rows.map { it.label }.toSet().size)
        val id = pack("build.gradle").first { it.prefix == "id" }
        assertEquals("id 'com.android.application'", SnippetEngine.plainBody(id.body))
        // A MODULE DEPENDENCY IS THE SAME LINE IN ANOTHER SHAPE, and a multi-module build repeats it as often as a
        // coordinate: `implementation project(':core')` names a module instead of a coordinate.
        val proj = pack("build.gradle").first { it.prefix == "proj" }
        assertEquals("implementation project(':core')", SnippetEngine.plainBody(proj.body))
        for (p in listOf("testImpl", "androidTestImpl", "kapt")) {
            assertTrue("$p is a dependency line", SnippetEngine.plainBody(pack("build.gradle").first { it.prefix == p }.body).contains("Implementation '") || SnippetEngine.plainBody(pack("build.gradle").first { it.prefix == p }.body).startsWith("kapt '"))
        }
    }

    @Test fun theGradlePackHasNoBlockTemplates() {
        // A block written once per file is a template, not a snippet: the popup exists for the names being typed, and a
        // row that inserts six lines of scaffolding buries them. This test is the rule, so the pack cannot grow one.
        val blocks = listOf("plugins", "dependencies", "android", "buildscript", "repositories", "allprojects")
        // THE PACK IS ASSERTED NON-EMPTY FIRST: an empty pack satisfies every "no block template" loop without a rule
        // ever being held, which is a test that passes on a tree where the pack does not exist at all.
        assertTrue("the gradle pack is empty, so this test would pass without checking anything", pack("build.gradle").isNotEmpty())
        for (sn in pack("build.gradle")) {
            assertFalse("${sn.prefix} is a block template, not a snippet", sn.prefix in blocks)
            val first = SnippetEngine.plainBody(sn.body).lineSequence().first()
            assertFalse("${sn.prefix} inserts a block", blocks.any { first.trim() == "$it {" })
        }
    }

    @Test fun thePhpPackIsTheDefinitionsThatRepeat() {
        val prefixes = pack("index.php").map { it.prefix }
        for (p in listOf("php", "fn", "pubfn", "foreach", "try", "nullsafe")) {
            assertTrue("$p is missing from the php pack", p in prefixes)
        }
        val fn = pack("index.php").first { it.prefix == "fn" }
        assertEquals("function name(\$arg) {\n\t\n}", SnippetEngine.plainBody(fn.body))
        assertTrue("the nullsafe call is what a reader reaches for", SnippetEngine.plainBody(pack("index.php").first { it.prefix == "nullsafe" }.body).contains("?->"))
    }
}

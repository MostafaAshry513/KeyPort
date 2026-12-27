package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/**
 * THE STATUS LINE IS THE ONLY PLACE THE APP SAYS WHICH LANGUAGE A FILE IS. It is built from the scope the extension
 * table answered, and it had no case for a scope that table could produce: a .rb file with the Ruby grammar loaded, the
 * file coloured and Ctrl+/ inserting "# " still read "Plain text, no grammar for .rb", which is a statement about the
 * file that the same tree contradicts.
 *
 * The general case is the one worth keeping. A name missing for a scope is invisible - nothing fails, one line of the
 * status bar is wrong - so the second test walks every scope scopeFor() can answer and requires a name for each: the
 * next grammar added without one reds here instead of on a device.
 */
class SyntaxLanguageNameTest {
    @Test fun rubyIsNamedByItsScope() {
        assertEquals("Ruby", Syntax.languageName("source.ruby", "a.rb"))
    }

    @Test fun everyScopeTheExtensionTableCanAnswerHasAName() {
        val names = listOf(
            "a.py", "a.kt", "a.java", "a.js", "a.json", "a.xml", "a.html", "a.css", "a.md", "a.sh",
            "a.c", "a.cpp", "a.go", "a.rs", "a.ts", "a.yaml", "a.toml", "a.sql", "Dockerfile", "a.rb",
            "build.gradle", "a.groovy", "a.php", "a.phtml", ".gitignore", ".dockerignore",
            "Makefile", "rules.mk", "Gemfile", "a.scss", "a.less",
            ".bashrc", ".env", "setup.ini",
        )
        for (n in names) {
            val scope = Syntax.scopeFor(n)
            assertFalse(
                "$n maps to $scope and the status line has no name for it",
                Syntax.languageName(scope, n).startsWith("Plain text"),
            )
        }
    }
}

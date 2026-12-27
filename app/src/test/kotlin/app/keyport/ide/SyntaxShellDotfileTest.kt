package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * A shell script is often a name rather than an extension, and the table was keyed on extensions only: .bashrc,
 * .profile and .zshrc opened with no language at all while a .sh file next to them was coloured. extOf() has always
 * said a dotfile has no extension - these take the shell grammar by name, like Dockerfile and Cargo.lock do.
 *
 * The negative case is half the point: a dotfile that is not a shell script must still come back with no language, or
 * the fix would have been "give every dotfile the shell grammar", which is a different and wrong claim.
 */
class SyntaxShellDotfileTest {
    @Test fun shellDotfilesTakeTheShellGrammar() {
        for (name in listOf(".bashrc", ".bash_profile", ".profile", ".zshrc", ".zshenv", ".zprofile", ".kshrc")) {
            assertEquals("$name is a shell script", "source.shell", Syntax.scopeFor(name))
        }
    }

    @Test fun aDotfileThatIsNotAShellScriptStaysWithoutALanguage() {
        assertNull("a dotfile the table does not name must not be given a language", Syntax.scopeFor(".prettierrc"))
        assertNull(Syntax.scopeFor(".npmrc"))
    }

    @Test fun extensionsStillResolveTheWayTheyDid() {
        assertEquals("source.shell", Syntax.scopeFor("deploy.sh"))
        assertEquals("source.python", Syntax.scopeFor("a.py"))
        assertEquals("source.dockerfile", Syntax.scopeFor("Dockerfile"))
        assertEquals("source.toml", Syntax.scopeFor("Cargo.lock"))
        assertNull(Syntax.scopeFor("notes.zzz"))
    }
}

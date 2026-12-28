package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TWO TABLES THAT HAVE TO AGREE, AND NOTHING COMPARED THEM. ConfigNames answers a scope for a file that has no extension;
 * SymbolOutline decides what that scope's outline is. The decision used to be a `when` with an `else -> null`, so a name
 * rule that produced a scope the when did not list was coloured, named in the status line, and had an empty breadcrumb -
 * found by hand tonight, for make and for ruby, after the names had already been added.
 *
 * The map is total by construction now, and this test is what keeps it total: a scope ConfigNames can answer and the
 * outline cannot is a file that looks supported and is not.
 */
class SymbolOutlineNameScopeTest {
    private val answers = SymbolOutline.nameScopeOutline()

    @Test fun everyScopeTheNameRuleCanProduceHasAnAnswerInTheOutline() {
        val unanswered = ConfigNames.scopes().filter { it !in answers.keys }.sorted()
        assertTrue(
            "these scopes come from a file name and the outline has no answer for them: $unanswered",
            unanswered.isEmpty(),
        )
    }

    @Test fun everyAnswerBelongsToAScopeTheNameRuleCanProduce() {
        // the other direction: a key nobody can produce is a decision about a file that cannot exist, and it hides the
        // fact that the scope it was meant for is missing.
        val producible = ConfigNames.scopes()
        val stray = answers.keys.filter { it !in producible }.sorted()
        assertTrue("the outline answers scopes ConfigNames cannot produce: $stray", stray.isEmpty())
    }

    @Test fun anIgnoreFileIsDeclaredSymbolLessRatherThanForgotten() {
        // A NULL IS A DECISION: a .gitignore is a list of globs, so there is no name in it to jump to. The point of the
        // test is that the entry exists - an absent one reads the same as a forgotten one.
        assertTrue("source.ignore must be an explicit entry", "source.ignore" in answers.keys)
        assertNull("and its answer is no outline", answers["source.ignore"])
        assertNull(SymbolOutline.languageFor(".gitignore"))
    }

    @Test fun aDockerfileWithASuffixHasAnOutline() {
        // the one extension the colouring knew that the outline's switch did not: app.dockerfile is source.dockerfile to
        // the extension table and answered null here.
        assertEquals("docker", SymbolOutline.languageFor("app.dockerfile"))
        assertEquals("docker", SymbolOutline.languageFor("Dockerfile"))
        assertEquals("docker", SymbolOutline.languageFor("Dockerfile.dev"))
    }
}

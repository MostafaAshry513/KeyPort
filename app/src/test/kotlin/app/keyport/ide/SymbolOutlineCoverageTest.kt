package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * EVERY FILE THE EDITOR CAN COLOUR GETS AN OUTLINE, AND EVERY OUTLINE IT CAN PRODUCE IS ONE A FILE ASKS FOR.
 *
 * The outline decides what to do with a file in two steps: languageFor answers an id from the name, and extract
 * dispatches on that id. Both steps were tables that could drift from the ones the colouring uses - the extension
 * switch in languageFor has already been behind the colouring seven times (pyx, pxd, svg, ino, .dockerfile, cargo.lock,
 * .bashrc are each recorded in its own comments as a file that was coloured with an empty breadcrumb), and the dispatch
 * ended in `else -> docker`, so an id with no branch was outlined with a DOCKERFILE's rules - a breadcrumb that looks
 * like an answer about a file it never read.
 *
 * THE FALLBACK IS NOTHING NOW, AND THIS TEST IS WHY THAT IS SAFE. An empty breadcrumb is a visible absence; a Docker
 * breadcrumb in a Kotlin file is a wrong answer that looks like an answer. Choosing the empty one is only right because
 * an id with no branch now reds here instead of borrowing another language's rules - without the walk it would have
 * swapped a loud wrong answer for a silent one.
 *
 * Measured on the tree this landed on: 61 extensions and 36 recognised names all answer a language, and the 23 ids the
 * switch can return are exactly the 23 the dispatch knows. So there was no gap to repair - what was missing was anything
 * that would notice when one appeared.
 */
class SymbolOutlineCoverageTest {

    /** Every file the editor can colour, from the tables that decide the colouring rather than a copy of them. */
    private fun probes(): List<String> = Syntax.extensions().map { "probe.$it" } + ConfigNames.fileNames()

    /**
     * Files that are coloured and deliberately have no outline, with the reason.
     *
     * THE IGNORE FILES ARE THE FOUR, and they are a decision the code already made: NAME_SCOPE_OUTLINE answers null for
     * source.ignore on purpose, because a .gitignore is a list of globs and there is no name in it to jump to
     * (SymbolOutlineNameScopeTest pins that entry). What was missing was this test knowing it: the first run of the walk
     * failed on exactly these four, which is the walk doing its job on its first use - it found a decision the code had
     * made and no coverage test had recorded. A language added without an outline arrives here with its reason instead.
     */
    private val NO_OUTLINE = mapOf(
        ".gitignore" to "a list of globs, so there is no name in it to jump to",
        ".dockerignore" to "a list of globs, so there is no name in it to jump to",
        ".npmignore" to "a list of globs, so there is no name in it to jump to",
        ".eslintignore" to "a list of globs, so there is no name in it to jump to",
    )

    @Test fun everyFileTheEditorColoursGetsAnOutline() {
        val missing = probes().filter { SymbolOutline.languageFor(it) == null && it !in NO_OUTLINE }
        assertEquals("these files can be opened, are coloured, and have an empty breadcrumb with no reason recorded: " +
            missing.joinToString(", "), emptyList<String>(), missing)
        // The list may only name files that really have no outline, or it is a place a regression can hide.
        val wrong = NO_OUTLINE.keys.filter { SymbolOutline.languageFor(it) != null }
        assertEquals("these files are named as having no outline and have one: " + wrong.joinToString(", "),
            emptyList<String>(), wrong)
    }

    @Test fun everyOutlineLanguageIsOneAFileAsksForAndTheDispatchKnows() {
        val asked = probes().mapNotNull { SymbolOutline.languageFor(it) }.toSet()
        // AN ID THE DISPATCH KNOWS AND NO FILE ASKS FOR is either a branch left behind or a colouring the outline has
        // not caught up with; both are worth failing on rather than carrying.
        assertEquals("these ids can be outlined and no file the editor can colour asks for them: " +
            (SymbolOutline.languages() - asked).joinToString(", "), emptySet<String>(), SymbolOutline.languages() - asked)
        // AND AN ID A FILE ASKS FOR THAT THE DISPATCH DOES NOT KNOW is the branch that would fall through to the empty
        // default in the app - the case this whole test exists for.
        assertEquals("these ids are asked for by a file and the dispatch does not know them: " +
            (asked - SymbolOutline.languages()).joinToString(", "), emptySet<String>(), asked - SymbolOutline.languages())
    }
}

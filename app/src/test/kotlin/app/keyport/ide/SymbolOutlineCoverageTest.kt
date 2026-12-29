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
 * MEASURED ON THIS TREE (2026-12-29): 62 extensions from the colouring's two tables and 38 recognised names - 100 files
 * the editor can open - all answer a language, the 24 ids the switch can return are exactly the 24 the dispatch knows,
 * and the only files with no outline are the four ignore files, whose null is a decision. So there is no gap to repair
 * here either; what the walk buys is that the next one cannot appear quietly. The counts are in the tests below as
 * numbers, not in this sentence, so they cannot go stale the way the previous line did (it said 61, 36 and 23).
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
    /** The one reason the six new languages share, kept as one string so it cannot drift into six different sentences. */
    private val NO_EXTRACTOR = "the grammar is reachable now and no outline extractor reads it yet"

    private val NO_OUTLINE = mapOf(
        ".gitignore" to "a list of globs, so there is no name in it to jump to",
        ".dockerignore" to "a list of globs, so there is no name in it to jump to",
        ".npmignore" to "a list of globs, so there is no name in it to jump to",
        ".eslintignore" to "a list of globs, so there is no name in it to jump to",
        // SIX GRAMMARS BECAME REACHABLE AND HAVE NO OUTLINE EXTRACTOR YET. The colouring, the comment chord, the brace
        // indent and the no-pack decision arrived with them; the outline is the next table, and every file below is a
        // VISIBLE empty breadcrumb rather than a silent one - which is the choice this test was written to make.
        "probe.diff" to NO_EXTRACTOR, "probe.patch" to NO_EXTRACTOR, "probe.rej" to NO_EXTRACTOR,
        "probe.dart" to NO_EXTRACTOR,
        "probe.ps1" to NO_EXTRACTOR, "probe.psm1" to NO_EXTRACTOR, "probe.psd1" to NO_EXTRACTOR,
        "probe.pssc" to NO_EXTRACTOR, "probe.psrc" to NO_EXTRACTOR,
        "probe.cs" to NO_EXTRACTOR, "probe.csx" to NO_EXTRACTOR, "probe.cake" to NO_EXTRACTOR,
        "probe.swift" to NO_EXTRACTOR,
        "probe.tex" to NO_EXTRACTOR, "probe.ltx" to NO_EXTRACTOR, "probe.ctx" to NO_EXTRACTOR,
        "probe.sty" to NO_EXTRACTOR, "probe.cls" to NO_EXTRACTOR, "probe.bbx" to NO_EXTRACTOR,
        "probe.cbx" to NO_EXTRACTOR,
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

    /**
     * THE SIZE OF THE PLAIN-TEXT GAP, AS A NUMBER. The walk above says which files have no outline; this says how many
     * there are and that they are exactly the ones the code decided about, so "the fallback is small" is a measurement
     * and a fifth file arriving there is a red with the file named.
     */
    @Test fun thePlainTextFallbackCoversTheseFilesAndNoOthers() {
        val plain = probes().filter { SymbolOutline.languageFor(it) == null }
        assertEquals("the number of files with no outline changed - these are they: " + plain.joinToString(", "),
            NO_OUTLINE.size, plain.size)
        // AND THEY ARE THE FILES THE CODE DECIDED ABOUT, which is the half that says the unknown-id fallback covers
        // NOTHING today: every extension the colouring can open answers a language, so the branch that used to hand an
        // unknown id a Dockerfile's rules is not reached by any file in this tree.
        assertEquals("and they are the files the code decided about", NO_OUTLINE.keys, plain.toSet())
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

package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * A Makefile had no outline: languageFor answered nothing for "makefile", so Alt+O and the breadcrumb were empty in a
 * file that is otherwise plain - and the file was plain because it has no extension for the extension table to read.
 *
 * A Makefile is navigated by its targets, so `build: clean` is the symbol and `VAR := value` is not: an assignment can
 * contain a colon (`PATH := $(PATH):/opt/bin`) and a rule that took the first colon would list it as a target.
 */
class SymbolOutlineMakeTest {
    private fun outline(text: String, file: String = "Makefile") = SymbolOutline.extract(text.trimIndent(), file)

    @Test fun aMakefileIsALanguageTheOutlineKnows() {
        assertEquals("make", SymbolOutline.languageFor("Makefile"))
        assertEquals("make", SymbolOutline.languageFor("makefile"))
        assertEquals("make", SymbolOutline.languageFor("build/GNUmakefile"))
        assertEquals("make", SymbolOutline.languageFor("rules.mk"))
    }

    @Test fun targetsAreSymbolsAndAssignmentsAreNot() {
        val syms = outline(
            """
            CC := gcc
            PATH := $(PATH):/opt/bin

            all: build test

            build: clean
            	$(CC) -o app main.c

            clean:
            	rm -f app
            """
        )
        assertEquals(listOf("all", "build", "clean"), syms.map { it.name })
        assertEquals(listOf("target", "target", "target"), syms.map { it.kind })
    }

    @Test fun aCommentedOutTargetIsNotASymbol() {
        val syms = outline(
            """
            # old: build
            all: build
            """
        )
        assertEquals(listOf("all"), syms.map { it.name })
    }
}

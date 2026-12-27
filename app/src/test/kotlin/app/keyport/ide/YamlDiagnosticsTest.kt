package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TAB INDENTATION IN YAML, and the boundary of what this checker will and will not say.
 *
 * The rule is one YAML states: indentation may not contain a tab. The finding is narrower than the rule on purpose -
 * only a line that STARTS with a tab - because a tab inside a quoted or block scalar is legal and this checker keeps no
 * block context to tell them apart. The tests below pin both halves: the case it must catch, and the legal tabs it must
 * stay quiet about, since a checker that reds a correct file is worse than no checker.
 */
class YamlDiagnosticsTest {
    @Test fun aLineThatStartsWithATabIsAnErrorOnThatLine() {
        val d = Diagnostics.checkYaml("key:\n\tvalue: 1\n")
        assertEquals(1, d.size)
        assertEquals(1, d.single().line)
        assertEquals(0, d.single().col)
        assertEquals(1, d.single().severity)
        assertEquals("yaml", d.single().source)
        assertEquals("TAB", d.single().code)
    }

    @Test fun spaceIndentedYamlIsClean() {
        assertTrue(Diagnostics.checkYaml("key:\n  nested:\n    - a\n    - b\n").isEmpty())
        assertEquals(0, Diagnostics.checkYaml("").size)
        assertEquals(0, Diagnostics.checkYaml("key: value").size)
    }

    /**
     * THE OTHER HALF OF THE RULE, AND THE REASON IT NEEDS STATE. A tab after some spaces is indentation when a mapping key
     * or a sequence entry follows it, and content when it is inside a scalar or a flow collection. Each legal case is a
     * test first, because a checker that reds a correct file is worse than no checker.
     */
    @Test fun aTabAfterSpacesBeforeAKeyOrADashIsAnError() {
        val key = Diagnostics.checkYaml("key:\n  \tname: value\n")
        assertEquals(1, key.single().line)
        assertEquals("TAB", key.single().code)
        assertEquals(1, Diagnostics.checkYaml("key:\n  \t- item\n").single().line)
    }

    @Test fun aBlockScalarBodyKeepsItsTabs() {
        // The tab is past the indentation the header established, so it is content.
        assertTrue(Diagnostics.checkYaml("key: |\n  \ttext\n").isEmpty())
        assertTrue(Diagnostics.checkYaml("key: >-\n    \tmore\n").isEmpty())
        assertTrue(Diagnostics.checkYaml("- |2\n  \ttext\n").isEmpty())
    }

    @Test fun theBodyEndsWhereTheIndentationDoes() {
        // The scalar stops at the first line that is not indented past its header, and that line is judged again - so the
        // tab caught here is exactly the one the body rule must not have excused.
        val d = Diagnostics.checkYaml("key: |\n  text\n\tname: value\n")
        assertEquals(2, d.single().line)
    }

    @Test fun aFlowCollectionIsNotIndentedAtAll() {
        assertTrue(Diagnostics.checkYaml("list: [\n\t1,\n\t2\n]\n").isEmpty())
        assertTrue(Diagnostics.checkYaml("map: {\n\t'a': 1\n}\n").isEmpty())
        // ... and once it closes, a tab before structure is an error again.
        assertEquals(3, Diagnostics.checkYaml("list: [\n  1\n]\n\tname: value\n").single().line)
    }

    @Test fun aQuotedScalarContinuesOverLines() {
        assertTrue(Diagnostics.checkYaml("key: \"line one\n  \tcontinued\"\n").isEmpty())
        assertTrue(Diagnostics.checkYaml("key: 'line one\n  \tcontinued'\n").isEmpty())
    }

    @Test fun anApostropheInAPlainScalarDoesNotSwallowTheRestOfTheFile() {
        // "it's" is not the start of a quoted scalar: a scanner that opened one here would stop judging every later line.
        assertTrue(Diagnostics.checkYaml("note: it's fine\n").isEmpty())
        assertEquals(1, Diagnostics.checkYaml("note: it's fine\n\tname: value\n").single().line)
    }

    @Test fun aPlainScalarContinuingOnTheNextLineKeepsItsTab() {
        // `key: first` has a value, so the next more-indented line is its continuation and the tab there is content. The
        // same shape with a colon in it is structure, which the test above covers.
        assertTrue(Diagnostics.checkYaml("key: first\n  \tsecond\n").isEmpty())
    }

    @Test fun aTabIndentedCommentIsNotAnError() {
        // Comment indentation is not significant in YAML; judging it would red files that are correct.
        assertTrue(Diagnostics.checkYaml("\t# note\nkey: 1\n").isEmpty())
    }

    @Test fun aTabInsideAContentLineIsNotAnError() {
        // The indentation is spaces; the tab is the first character of the scalar's content. YAML allows that where the
        // indentation is already established, and the checker has no block context to prove it is one - so it says
        // nothing rather than guessing.
        assertTrue(Diagnostics.checkYaml("key:\n  \tvalue\n").isEmpty())
        // A tab inside a quoted scalar is content too.
        assertTrue(Diagnostics.checkYaml("key: \"a\\tb\"\n").isEmpty())
    }

    @Test fun everyBadLineIsReportedAndTheGoodOnesAroundItAreNot() {
        val d = Diagnostics.checkYaml("a:\n\tb: 1\n  c: 2\n\t\td: 3\n")
        assertEquals(listOf(1, 3), d.map { it.line })
        assertTrue(d.all { it.severity == 1 })
    }

    @Test fun lineEndingsDoNotShiftTheLineNumbers() {
        val d = Diagnostics.checkYaml("a: 1\r\n\tb: 2\r\n")
        assertEquals(1, d.single().line)
    }

    @Test fun theCheckerIsReachedThroughTheScopeTheEditorProduces() {
        // The dispatch, not just the function: every real .yaml/.yml file arrives as textmate's scope, and a checker
        // wired only to the bare id would never run in the app - the defect Diagnostics.check had for every language.
        assertEquals("yaml", Diagnostics.checkerFor("source.yaml"))
        assertEquals("yaml", Diagnostics.checkerFor("yaml"))
        assertEquals(1, Diagnostics.check("a:\n\tb: 1\n", "source.yaml").size)
        assertEquals(0, Diagnostics.check("a:\n  b: 1\n", "source.yaml").size)
    }
}

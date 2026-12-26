package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Which links go nowhere: fragments against the document's own anchors, relative paths resolved against the document's
 * own folder, definitions and reference uses, and the targets that are somebody else's document.
 */
class MdLinkCheckTest {

    private fun check(src: String, docPath: String? = "/notes/readme.md", files: Set<String> = emptySet()) =
        MdLinkCheck.check(src, docPath) { it in files }

    @Test fun aFragmentThatNamesAHeadingResolves() {
        val r = check("## First part\n\nsee [it](#first-part)\n")
        assertEquals(1, r.checked)
        assertTrue(r.ok)
    }

    @Test fun aFragmentThatNamesNothingIsBrokenAndSaysWhichLine() {
        val r = check("## First part\n\nsee [it](#no-such-part)\n")
        assertEquals(1, r.broken.size)
        assertEquals(3, r.broken[0].line)
        assertEquals("#no-such-part", r.broken[0].target)
        assertTrue("the reason names the anchor: ${r.broken[0].reason}", r.broken[0].reason.contains("#no-such-part"))
    }

    @Test fun theRepeatedHeadingAnchorsAreThePreviewsOnes() {
        val src = "## Notes\n\ntext\n\n## Notes\n\nsee [second](#notes-1) and [third](#notes-2)\n"
        val r = check(src)
        assertEquals("the -1 resolves, the -2 does not exist", 1, r.broken.size)
        assertEquals("#notes-2", r.broken[0].target)
    }

    @Test fun aFragmentIsMatchedTheWayThePreviewMatchesIt() {
        // the author wrote the anchor with capitals; the preview slugs the fragment before matching, so this resolves
        val r = check("## First Part!\n\nsee [it](#First-Part)\n")
        assertTrue("case is the reader's: ${r.broken}", r.ok)
    }

    @Test fun aRelativeFileIsResolvedAgainstTheDocumentsOwnFolder() {
        // THE POINT OF THE INJECTED TEST: it must be asked about /notes/pics/a.png, not about pics/a.png and not about
        // the process's working directory. A check that asked the wrong path would call every image in every note dead.
        val asked = ArrayList<String>()
        MdLinkCheck.check("![shot](pics/a.png)\n", "/notes/readme.md") { asked.add(it); true }
        assertEquals(listOf("/notes/pics/a.png"), asked)
    }

    @Test fun aRelativeFileThatIsNotThereIsBrokenAndNamesWhereItLooked() {
        val src = "![shot](pics/a.png)\n\n[doc](notes.md)\n"
        assertEquals(1, check(src, files = setOf("/notes/pics/a.png")).broken.size)
        val r = check(src, files = setOf("/notes/pics/a.png"))
        assertEquals("/notes/notes.md", r.broken[0].reason.substringAfter("nothing at "))
        assertTrue(check(src, files = setOf("/notes/pics/a.png", "/notes/notes.md")).ok)
    }

    @Test fun aDocumentWithNoPathDoesNotGuessABaseForRelativeLinks() {
        val r = check("[doc](notes.md)\n", docPath = null)
        assertEquals(1, r.broken.size)
        assertTrue("the reason says why: ${r.broken[0].reason}", r.broken[0].reason.contains("no path"))
    }

    @Test fun aLinkThatClimbsOutOfTheFolderIsItsOwnAnswer() {
        val r = check("[up](../elsewhere.md)\n")
        assertEquals(1, r.broken.size)
        assertTrue("the reason names the climb: ${r.broken[0].reason}", r.broken[0].reason.contains("leaves"))
    }

    @Test fun urlsAreCountedAsSkippedNotAsCheckedAndNotAsBroken() {
        val r = check("[a](https://x.test) [b](mailto:a@b.test) [c](tel:+1234)\n")
        assertEquals(0, r.checked)
        assertEquals(3, r.skipped)
        assertTrue(r.ok)
        assertEquals("No local links to check (3 url(s) not fetched)", MdLinkCheck.summary(r))
    }

    @Test fun theSkippedCountIsSaidWhenThereIsNothingBroken() {
        // "no dead links" said by a check that looked at nothing is the sentence this feature exists to delete: a document
        // of urls and one good file must say both numbers, so the reader knows what was and was not looked at.
        val r = check("## A\n\n[a](#a)\n\n[b](https://x.test) [c](https://y.test)\n")
        assertEquals("All 1 link(s) resolve (2 url(s) not fetched)", MdLinkCheck.summary(r))
    }

    @Test fun aDefinitionIsALinkAndIsChecked() {
        assertEquals(1, check("[docs]: ./docs.md\n").checked)
        val r = check("[docs]: ./docs.md\n")
        assertEquals("./docs.md", r.broken.single().target)
        assertTrue(check("[docs]: ./docs.md\n", files = setOf("/notes/docs.md")).ok)
    }

    @Test fun aReferenceUseWithNoDefinitionIsBroken() {
        val r = check("[the docs][docs]\n")
        assertEquals(1, r.broken.size)
        assertTrue("the reason names the label: ${r.broken[0].reason}", r.broken[0].reason.contains("[docs]"))
    }

    @Test fun aReferenceUseWhoseDefinitionExistsIsNotBroken() {
        val r = check("[the docs][docs]\n\n[docs]: ./docs.md\n", files = setOf("/notes/docs.md"))
        assertEquals(2, r.checked) // the use and the definition
        assertTrue(r.broken.toString(), r.ok)
    }

    @Test fun anImageIsALinkForThisPurpose() {
        val r = check("![shot](missing.png)\n")
        assertFalse(r.ok)
        assertEquals("missing.png", r.broken[0].target)
    }

    @Test fun aTitledLinkIsReadWithoutItsTitle() {
        val r = check("[a](notes.md \"the notes\")\n")
        assertEquals(1, r.checked)
        assertEquals("notes.md", r.broken.single().target)
    }

    @Test fun aDocumentWithNoLinksSaysSoRatherThanClaimingEverythingResolves() {
        val r = check("just prose\n")
        assertEquals(0, r.checked)
        assertEquals("No links to check", MdLinkCheck.summary(r))
    }

    @Test fun theSummaryNamesEveryDeadLinkByItsLineAndNotAsACount() {
        val one = check("[a](#nope)\n")
        assertEquals("1 broken link: line 1 #nope - no heading in this document has the anchor '#nope'", MdLinkCheck.summary(one))
        // a count of dead links is not something a reader can act on, so the second one is named too
        val two = check("[a](#nope)\n\n[b](#also-nope)\n")
        assertEquals(
            "2 broken links: line 1 #nope - no heading in this document has the anchor '#nope'; line 3 #also-nope",
            MdLinkCheck.summary(two)
        )
        assertTrue(MdLinkCheck.summary(check("## A\n\n[a](#a)\n")).startsWith("All 1 link(s) resolve"))
    }

    @Test fun pastThreeDeadLinksTheLineSaysHowManyMoreRatherThanGrowingForever() {
        val five = (1..5).joinToString("\n\n") { "[a$it](#nope$it)" } + "\n"
        val s = MdLinkCheck.summary(check(five))
        assertTrue(s, s.startsWith("5 broken links: line 1 #nope1"))
        assertTrue("the next two are named: $s", s.contains("line 3 #nope2; line 5 #nope3"))
        assertTrue("and the rest are counted: $s", s.contains("and 2 more"))
    }
}

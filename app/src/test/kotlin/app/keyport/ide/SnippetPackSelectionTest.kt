package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Which pack a document gets, and whether the prefix a user types finds it.
 *
 * These are the two things run 51073685453 could not tell apart on the device: in probe.kt, "fun" plus Ctrl+Space
 * produced no popup at all. The pack and the plan are pure, so they can be settled here before anything is typed on
 * a device - if these are green, the missing piece is the language the editor was handed, not the pack.
 */
class SnippetPackSelectionTest {

    @Test fun everyShapeOfAKotlinDocumentNameSelectsTheKotlinPack() {
        // the tab name, a plain path, a case variant, and the content URI the tree route produces, which keeps the
        // file name percent-encoded after the last slash
        val names = listOf(
            "probe.kt",
            "/sdcard/Documents/kpproj/probe.kt",
            "Probe.KT",
            "content://com.android.externalstorage.documents/tree/primary%3ADocuments/document/primary%3ADocuments%2Fprobe.kt",
        )
        for (n in names) {
            val lang = Snippets.languageForFile(n)
            assertEquals("wrong language for $n", "kotlin", lang)
            assertTrue("no pack for $n", Snippets.forLanguage(lang).isNotEmpty())
        }
    }

    @Test fun theCssPreprocessorsTakeTheCssPack() {
        // They are CSS with nesting on top, and every row in the css pack is valid in both. Before this line a .scss file
        // answered "scss" to languageForFile and forLanguage answered an empty list - coloured, and with no snippets.
        for (n in listOf("theme.scss", "theme.less", "theme.css")) {
            assertEquals("wrong language for $n", "css", Snippets.languageForFile(n))
            assertTrue("no pack for $n", Snippets.forLanguage(Snippets.languageForFile(n)).isNotEmpty())
        }
        // ASKED WITH A PREFIX THE PACK ITSELF CARRIES, so the case cannot pass by matching nothing and cannot fail
        // because a row was renamed: what it proves is that a .scss file reaches the same pack a .css file does.
        val pack = Snippets.forLanguage(Snippets.languageForFile("theme.scss"))
        val plan = SnippetEngine.publishPlan(pack.first().prefix, Snippets.languageForFile("theme.scss"), emptyList())
        assertEquals("the first css row is the one a .scss file finds", listOf(pack.first().prefix), plan.rows.map { it.label })
    }

    @Test fun theTypedPrefixFunFindsTheKotlinSnippet() {
        val plan = SnippetEngine.publishPlan("fun", Snippets.languageForFile("probe.kt"), emptyList())
        assertEquals(listOf("fun"), plan.rows.map { it.label })
        assertTrue(plan.covered.isEmpty())
    }

    @Test fun aPrefixWithNoSnippetAndNoBufferWordIsEmpty() {
        // the control: this is what the device saw. "zzz" matches no pack prefix, so a plan built from the pack alone
        // is empty - which is why a file whose language was never wrapped showed no popup for "fun" either.
        val plan = SnippetEngine.publishPlan("zzz", Snippets.languageForFile("probe.kt"), emptyList())
        assertTrue(plan.rows.isEmpty())
    }
}

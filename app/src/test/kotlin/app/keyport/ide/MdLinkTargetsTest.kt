package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: COPY LINK TARGETS - every inline link/image target and reference definition, in order, deduped, with fenced
 * code skipped; a note with no links is refused.
 */
class MdLinkTargetsTest {
    @Test fun inlineLinksAndImagesAreCollectedInOrder() {
        val note = "see [a](https://a.example) and ![b](img/b.png)"
        assertEquals(listOf("https://a.example", "img/b.png"), MdLinkTargets.targets(note))
    }

    @Test fun referenceDefinitionsCountToo() {
        val note = "[one][x]\n\n[x]: https://x.example\n[y]: https://y.example"
        assertEquals(listOf("https://x.example", "https://y.example"), MdLinkTargets.targets(note))
    }

    @Test fun duplicatesAreDroppedAndAFencedBlockIsNotALink() {
        val note = "[a](u1)\n[b](u1)\n```\n[c](u2)\n```"
        assertEquals("the same target once, and the fenced one never", listOf("u1"), MdLinkTargets.targets(note))
    }

    @Test fun aTitleAfterTheTargetIsNotPartOfIt() {
        assertEquals(listOf("https://a.example"), MdLinkTargets.targets("[a](https://a.example \"the title\")"))
    }

    @Test fun aNoteWithNoLinksIsRefused() {
        assertNull(MdLinkTargets.targets("just prose"))
        assertNull(MdLinkTargets.targets(""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Copy Link Targets\", \"\") { copyMarkdownLinkTargets() }"))
        assertTrue(act.contains("\"markdown.copyLinks\" to { copyMarkdownLinkTargets() }"))
        val helper = Regex("private fun copyMarkdownLinkTargets\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (doc.scope != \"text.html.markdown\")"))
        assertTrue(helper.contains("MdLinkTargets.targets(doc.content.toString())"))
        assertTrue(helper.contains("setClipboard(targets.joinToString(\"\\n\"))"))
        assertTrue(helper.contains("\"No links in this note\""))
    }
}

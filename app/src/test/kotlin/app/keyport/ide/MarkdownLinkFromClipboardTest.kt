package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: LINK SELECTION TO CLIPBOARD URL - the phone's route to a link: the selection is the label, the clipboard is
 * the URL, and `MdInline.link` (the builder Insert Link uses) shapes the answer. No selection or an empty clipboard is
 * refused. Reading the focused app's clipboard is a device leg in BLOCKED.md, as it is for the other from-clipboard
 * commands.
 */
class MarkdownLinkFromClipboardTest {
    @Test fun theBuilderIsTheOneInsertLinkUses() {
        val inline = File("src/main/kotlin/app/keyport/ide/MdInline.kt").readText()
        assertTrue(inline.contains("fun link(label: String, url: String): String? = build(label, url, \"link text\")"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Link Selection to Clipboard URL\", \"\") { linkSelectionToClipboard() }"))
        assertTrue(act.contains("\"markdown.linkFromClipboard\" to { linkSelectionToClipboard() }"))
    }

    @Test fun theHandlerRefusesNoSelectionAndAnEmptyClipboard() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun linkSelectionToClipboard\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"markdown.linkFromClipboard\", \"Select the link text first\"); return }"))
        assertTrue(helper.contains("val url = clipboardText().replace('\\r', ' ').replace('\\n', ' ').trim()"))
        assertTrue(helper.contains("if (url.isEmpty()) { say(\"markdown.linkFromClipboard\", \"The clipboard is empty\"); return }"))
        assertTrue(helper.contains("MdInline.link(label, url)"))
        assertTrue(helper.contains("doc.dirty = true"))
    }
}

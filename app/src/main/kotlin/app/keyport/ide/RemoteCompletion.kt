package app.keyport.ide

import android.os.Bundle
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.lang.completion.CompletionHelper
import io.github.rosemoe.sora.lang.completion.CompletionItemKind
import io.github.rosemoe.sora.lang.completion.CompletionPublisher
import io.github.rosemoe.sora.lang.completion.SimpleCompletionItem
import io.github.rosemoe.sora.langs.textmate.TextMateLanguage
import io.github.rosemoe.sora.text.CharPosition
import io.github.rosemoe.sora.text.ContentReference
import io.github.rosemoe.sora.util.MyCharacter

/**
 * TextMate highlighting plus LSP member completion for remote TypeScript/JavaScript/Go/Kotlin files
 * (the server-side language server started by MainActivity.ensureRemoteLsp). Falls back to word
 * completion when the server is not running or does not answer in time.
 */
class RemoteCompletionLanguage(
    private val base: TextMateLanguage,
    private val client: () -> LspClient?,
    private val uri: String,
    private val sync: (String) -> Unit,
) : Language by base {

    private companion object { const val MAX_SOURCE = 500_000 }

    // Diagnostics sync (lintTask) is debounced 800 ms, so the server's copy can lag the keystroke that
    // triggered completion; send the current text first. Requests and notifications share one stream,
    // so the completion below always sees this text. Deduped so normal typing does not resend.
    @Volatile private var lastSynced: String? = null
    @Volatile private var lastClient: LspClient? = null   // a restarted server needs a fresh didOpen even for unchanged text

    override fun requireAutoComplete(
        content: ContentReference,
        position: CharPosition,
        publisher: CompletionPublisher,
        extraArguments: Bundle,
    ) {
        val c = runCatching { client() }.getOrNull()
        if (c == null || !c.isRunning) { base.requireAutoComplete(content, position, publisher, extraArguments); return }
        val txt = content.reference.toString()
        if (txt.length > MAX_SOURCE) { base.requireAutoComplete(content, position, publisher, extraArguments); return }
        try {
            if (c !== lastClient || txt != lastSynced) { sync(txt); lastSynced = txt; lastClient = c }
            val prefix = CompletionHelper.computePrefix(content, position, MyCharacter::isJavaIdentifierPart)
            // LSP servers return the whole member/global list and expect the client to filter by the
            // typed prefix, and sora shows provider items unfiltered - publishing the raw list lets
            // Enter commit an unrelated item over what was typed (e.g. "alpha" over "z"). Keep prefix
            // matches (label or filterText, case-insensitive) first, then subsequence matches, both in
            // server order, and cap after filtering so unrelated globals cannot push real hits past 50.
            // Subsequence matching only kicks in from two typed characters: a single char is a
            // subsequence of half the default lib (z is in ResizeObserver), so the popup would still
            // hold unrelated items for Enter to commit over the typed char. An empty result publishes
            // nothing (the popup closes) rather than the unfiltered list.
            val p = prefix.toString()
            val items = c.completionBlocking(uri, position.line, position.column)
            val pref = items.filter { matchesPrefix(it, p) }
            val sub = if (p.length >= 2) items.filter { !matchesPrefix(it, p) && matchesSubsequence(it, p) } else emptyList()
            for (i in (pref + sub).take(50)) {
                // LSP: a textEdit is the authoritative commit - it names the range to replace. typescript-
                // language-server covers the trigger dot itself (range "." -> newText ".alpha"), so using
                // insertText alone double-inserts the dot ("foo..alpha"). Translate the edit into sora's
                // prefixLength/commitText at the request position; an edit that does not line up with it
                // is skipped rather than committed as wrong text.
                val te = i.textEdit
                if (te != null) {
                    val r = te.first
                    if (r.start.line != position.line || r.end.line != position.line || r.end.character != position.column || r.start.character > position.column) continue
                    publisher.addItem(SimpleCompletionItem(i.label, i.kindName, position.column - r.start.character, stripSnippet(te.second, i.isSnippet)).kind(kindOf(i.kind)))
                } else {
                    publisher.addItem(SimpleCompletionItem(i.label, i.kindName, prefix.length, stripSnippet(i.insertText, i.isSnippet)).kind(kindOf(i.kind)))
                }
            }
        } catch (_: Exception) {
            base.requireAutoComplete(content, position, publisher, extraArguments)
        }
    }

    private fun matchesPrefix(i: app.keyport.ide.CompletionItem, p: String): Boolean =
        p.isEmpty() || i.label.startsWith(p, true) || i.filterText?.startsWith(p, true) == true

    private fun matchesSubsequence(i: app.keyport.ide.CompletionItem, p: String): Boolean {
        if (p.isEmpty()) return true
        val t = i.filterText ?: i.label
        var k = 0
        for (ch in t) if (k < p.length && ch.lowercaseChar() == p[k].lowercaseChar()) k++
        return k == p.length
    }

    private fun stripSnippet(text: String, isSnippet: Boolean): String {
        if (!isSnippet) return text
        return text.replace(Regex("""\$\{\d+:([^}]*)}|\$\d+"""), "$1")
    }

    private fun kindOf(k: Int): CompletionItemKind = when (k) {
        2, 3 -> CompletionItemKind.Function
        7 -> CompletionItemKind.Class
        8, 9 -> CompletionItemKind.Module
        14 -> CompletionItemKind.Keyword
        5, 6, 10 -> CompletionItemKind.Variable
        else -> CompletionItemKind.Text
    }
}

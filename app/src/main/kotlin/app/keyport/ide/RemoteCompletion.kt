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
) : Language by base {

    override fun requireAutoComplete(
        content: ContentReference,
        position: CharPosition,
        publisher: CompletionPublisher,
        extraArguments: Bundle,
    ) {
        val c = runCatching { client() }.getOrNull()
        if (c == null || !c.isRunning) { base.requireAutoComplete(content, position, publisher, extraArguments); return }
        val prefix = CompletionHelper.computePrefix(content, position, MyCharacter::isJavaIdentifierPart)
        try {
            for (i in c.completionBlocking(uri, position.line, position.column).take(50)) {
                publisher.addItem(SimpleCompletionItem(i.label, i.kindName, prefix.length, plainInsert(i)).kind(kindOf(i.kind)))
            }
        } catch (_: Exception) {
            base.requireAutoComplete(content, position, publisher, extraArguments)
        }
    }

    private fun plainInsert(i: app.keyport.ide.CompletionItem): String {
        if (!i.isSnippet) return i.insertText
        return i.insertText.replace(Regex("""\$\{\d+:([^}]*)}|\$\d+"""), "$1")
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

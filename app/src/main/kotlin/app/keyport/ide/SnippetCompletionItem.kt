package app.keyport.ide

import io.github.rosemoe.sora.lang.completion.CompletionItem
import io.github.rosemoe.sora.lang.completion.CompletionItemKind
import io.github.rosemoe.sora.text.Content
import io.github.rosemoe.sora.widget.CodeEditor

/**
 * A completion row that inserts a snippet's BODY and leaves its placeholders live.
 *
 * Until now every snippet row in the popup carried `row.plain` - the body with its placeholders flattened to defaults -
 * so picking "fun" gave the user `fun name(args): Unit {` and three defaults to delete by hand. The Tab trigger already
 * did it properly (MainActivity.snippetTab expands the body and starts a SnippetSession); the popup did not, because
 * Sora's SimpleCompletionItem only knows how to replace the typed prefix with a string.
 *
 * Sora's hook is performCompletion(editor, text, line, column): this item replaces the prefix with the expanded body,
 * moves the selection onto the first stop, and hands the session to the editor so Tab walks the rest on the same
 * snippetSession path the Tab trigger uses - one mechanism, two ways in.
 */
class SnippetCompletionItem(
    label: CharSequence,
    desc: CharSequence,
    private val prefixLength: Int,
    private val body: String,
) : CompletionItem(label, desc, null) {

    init { kind(CompletionItemKind.Text) }

    override fun performCompletion(editor: CodeEditor, text: Content, line: Int, column: Int) {
        val ex = SnippetEngine.expand(body)
        val startColumn = (column - prefixLength).coerceAtLeast(0)
        text.replace(line, startColumn, line, column, ex.text)
        val base = text.indexer.getCharIndex(line, startColumn)
        val stops = SnippetEngine.placeStops(ex, base)
        val first = stops.firstOrNull()
        if (first != null) {
            val a = text.indexer.getCharPosition(first.start)
            val b = text.indexer.getCharPosition(first.end)
            editor.setSelectionRegion(a.line, a.column, b.line, b.column)
        }
        (editor as? KpEditor)?.onSnippetInserted?.invoke(SnippetSession(stops))
    }
}

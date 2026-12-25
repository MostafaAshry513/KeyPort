package app.keyport.ide

import io.github.rosemoe.sora.lang.completion.SimpleCompletionItem
import io.github.rosemoe.sora.text.Content
import io.github.rosemoe.sora.widget.CodeEditor

/**
 * A completion row that commits text and leaves the caret inside it, which is what a call needs: the text is "join()"
 * and the caret belongs between the brackets, not after them.
 *
 * Sora's SimpleCompletionItem replaces the typed prefix and puts the caret at the end of what it inserted. The hook used
 * here is the same performCompletion(editor, text, line, column) that SnippetCompletionItem and KpTailCompletionItem
 * already override, so this adds no new mechanism to the editor.
 */
class CallCompletionItem(
    label: String,
    desc: String,
    private val prefixLength: Int,
    private val commit: String,
    private val caretFromEnd: Int,
) : SimpleCompletionItem(label, desc, prefixLength, commit) {

    override fun performCompletion(editor: CodeEditor, text: Content, line: Int, column: Int) {
        val startColumn = (column - prefixLength).coerceAtLeast(0)
        text.replace(line, startColumn, line, column, commit)
        val caret = (startColumn + commit.length - caretFromEnd).coerceIn(startColumn, startColumn + commit.length)
        editor.setSelectionRegion(line, caret, line, caret)
    }
}

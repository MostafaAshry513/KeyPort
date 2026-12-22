package app.keyport.ide

import android.os.Bundle
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.lang.completion.CompletionHelper
import io.github.rosemoe.sora.lang.completion.CompletionPublisher
import io.github.rosemoe.sora.langs.textmate.TextMateLanguage
import io.github.rosemoe.sora.text.CharPosition
import io.github.rosemoe.sora.text.ContentReference
import io.github.rosemoe.sora.util.MyCharacter

/**
 * The one place a snippet row becomes a popup item.
 *
 * There were two copies of this before - PythonCompletion and RemoteCompletion - and the copies are why both of them
 * published every server word twice: each published its own words and then the whole merged list, which still carried
 * them. The merge is [SnippetEngine.publishPlan]'s and the publish is this function's, so a third path (the TextMate
 * wrapper below) cannot drift from the other two.
 */
fun publishSnippetRows(
    publisher: CompletionPublisher,
    prefixLength: Int,
    rows: List<SnippetEngine.SnippetRow>,
) {
    for (row in rows) {
        // THE BODY, NOT THE FLATTENED TEXT: the item expands it and starts a tab-stop session, so the placeholders the
        // pack wrote are still there to tab through. row.plain is kept for callers that cannot start a session.
        publisher.addItem(
            SnippetCompletionItem(row.label, "snippet: " + row.detail, prefixLength, row.body),
        )
    }
}

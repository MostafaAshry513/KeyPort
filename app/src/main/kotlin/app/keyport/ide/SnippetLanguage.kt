package app.keyport.ide

import android.os.Bundle
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.lang.completion.CompletionHelper
import io.github.rosemoe.sora.lang.completion.CompletionPublisher
import io.github.rosemoe.sora.lang.completion.CompletionItemKind
import io.github.rosemoe.sora.lang.completion.SimpleCompletionItem
import io.github.rosemoe.sora.langs.textmate.TextMateLanguage
import io.github.rosemoe.sora.text.CharPosition
import io.github.rosemoe.sora.text.ContentReference
import io.github.rosemoe.sora.util.MyCharacter

/**
 * TextMate highlighting plus the language's own snippet pack in the popup.
 *
 * The popup in a kotlin, javascript, shell, sql, go, rust, java, c or dockerfile file already offers the identifiers the
 * buffer holds - TextMateLanguage owns an IdentifierAutoComplete with collectIdentifiers true (Syntax.kt:173), which the
 * IDENT-COMPLETE rows measured on a device. What it never offered was the snippet pack: SnippetEngine.publishPlan had
 * two callers, both of them the jedi and tsserver paths, so the packs existed for Python and for a file over ssh and
 * were invisible in the nine languages that take this path.
 *
 * Snippets are published BEFORE the language's own words: a prefix typed in full is a deliberate request for the
 * snippet, and the identifiers are the wider list. A buffer identifier that happens to equal a snippet prefix is still
 * offered twice - the base language publishes into the same publisher and there is no way to read back what it added -
 * which is a known limitation rather than an oversight.
 */
class SnippetLanguage(private val base: TextMateLanguage, private val filePath: String?) : Language by base {

    override fun requireAutoComplete(
        content: ContentReference,
        position: CharPosition,
        publisher: CompletionPublisher,
        extraArguments: Bundle,
    ) {
        val prefix = CompletionHelper.computePrefix(content, position, MyCharacter::isJavaIdentifierPart)
        // THE THIRD PUBLISHER, AND THE ONLY ONE THAT WAS NOT GATED. PythonCompletion asks snippetsAllowedFor before it
        // builds a plan, and the comment there records why: after `os.` the prefix is empty, an empty prefix matches
        // every snippet, and the popup that should have carried the object's members carried 12 snippets instead. This
        // path published the pack unconditionally, so the same defect was live in the nine languages that take it -
        // 62 rows measured for `foo.` across those scopes, none of them a member.
        //
        // The predicate is the shared one, not a second way to ask the same question; what this file adds is the
        // after-dot read, SnippetDot, which touches one character of the document instead of copying it.
        if (snippetsAllowedFor(SnippetDot.afterDot(position.column) { content.charAt(position.line, it) })) {
            val plan = SnippetEngine.publishPlan(prefix.toString(), Snippets.languageForFile(filePath ?: ""), emptyList())
            publishSnippetRows(publisher, prefix.length, plan.rows)
        }
        // THE BASE'S WORD LIST IS THE WHOLE BUFFER, AND THIS REPLACES IT. TextMateLanguage's identifier completion
        // collects every word in the file: measured on a 35-line Java file it offered getName()'s own `name` inside
        // hostCount, and every local of every method everywhere. What replaces it is ScopedWords, and the whole
        // decision - which words are in scope, which keywords the language has, what the prefix matches, what the cap
        // allows - is a pure function there with JVM tests, because a class that needs an editor to run cannot be
        // tested at all.
        //
        // Two properties that hold by construction and are tested there rather than here: the scoped list is a subset
        // of the buffer's words, so this can only ever remove a buffer word; and keywords are added on top and are not
        // counted against the cap, so the only way the list grows is by keywords. An empty prefix publishes nothing,
        // which is the rule for the popup after a dot.
        // THE DECISION IS IN ScopedWords.candidates, WHICH IS A PURE FUNCTION WITH JVM TESTS. This method only turns
        // its answer into items, because what a person sees after typing a character is not something to leave to a
        // class that cannot be tested without an editor.
        if (prefix.isNotEmpty()) {
            val scope = Syntax.scopeFor(filePath ?: "")
            for (c in ScopedWords.candidates(
                content.reference.toString(), position.line, position.column, scope, prefix.toString()
            )) {
                val kind = if (c.keyword) CompletionItemKind.Keyword else CompletionItemKind.Identifier
                val desc = if (c.keyword) "Keyword" else "Word"
                publisher.addItem(SimpleCompletionItem(c.word, desc, prefix.length, c.word).kind(kind))
            }
        }
    }
}

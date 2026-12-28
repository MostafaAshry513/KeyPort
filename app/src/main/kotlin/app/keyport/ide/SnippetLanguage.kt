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

    private companion object {
        /**
         * How many words this path will offer. The base had no cap of its own, so a large file could put every word it
         * contains into the popup; a suggestion list is not a search result page.
         */
        const val MAX_WORDS = 50

        /** [prefix] as a case-insensitive subsequence of [word], which is the match the base used as its second tier. */
        fun isSubsequence(prefix: String, word: String): Boolean {
            var j = 0
            for (c in word) if (j < prefix.length && c.equals(prefix[j], ignoreCase = true)) j++
            return j == prefix.length
        }
    }

    override fun requireAutoComplete(
        content: ContentReference,
        position: CharPosition,
        publisher: CompletionPublisher,
        extraArguments: Bundle,
    ) {
        val prefix = CompletionHelper.computePrefix(content, position, MyCharacter::isJavaIdentifierPart)
        val plan = SnippetEngine.publishPlan(prefix.toString(), Snippets.languageForFile(filePath ?: ""), emptyList())
        publishSnippetRows(publisher, prefix.length, plan.rows)
        // THE BASE'S WORD LIST IS THE WHOLE BUFFER, AND THAT IS WHAT THIS REPLACES.
        //
        // TextMateLanguage's identifier completion collects every word in the file: measured on a 35-line Java file it
        // offered getName()'s own `name` inside hostCount, and every local of every method everywhere. A completion list
        // that offers a name which is not in scope at the caret is worse than a shorter list, because the user has to
        // read it to find out it is wrong. ScopedWords keeps the block a person can see - the innermost brace pair for a
        // brace language, the enclosing function for shell, the caret's own level for yaml - and returns the whole
        // buffer for anything it cannot decide, so every language keeps the list it had except the three rules.
        //
        // IT CAN ONLY REMOVE WORDS. The scoped list is a subset of the buffer's words by construction, which is the
        // constraint this change was made under: fewer candidates, never more. The empty prefix keeps the base's answer
        // (nothing), because after a dot the prefix is empty and the whole-buffer list on every dot is the trap.
        //
        // WHAT A DEVICE RUN HAS TO CONFIRM, because this cannot be compiled here: that the popup still opens in a brace,
        // shell and yaml file, and that the words offered are the buffer's own minus the ones out of scope.
        if (prefix.isNotEmpty()) {
            val scope = Syntax.scopeFor(filePath ?: "")
            val typed = prefix.toString()
            val seen = HashSet<String>()
            // KEYWORDS FIRST, AND NOT COUNTED AGAINST THE CAP. A keyword is not a word the file taught, so it is the
            // one part of this list that must survive a large buffer: a caret in a 3000-line file still has to be
            // offered `switch`. Only the buffer's own words are capped, so nothing that was offered before is
            // pushed out by this loop - the list can grow by keywords and by nothing else.
            for (w in KeywordTable.keywordsFor(scope)) {
                if (w == typed || !seen.add(w)) continue
                if (!w.startsWith(typed, ignoreCase = true) && !isSubsequence(typed, w)) continue
                publisher.addItem(
                    SimpleCompletionItem(w, "Keyword", prefix.length, w).kind(CompletionItemKind.Keyword)
                )
            }
            var added = 0
            for (w in ScopedWords.inScope(content.reference.toString(), position.line, position.column, scope)) {
                if (added >= MAX_WORDS) break
                if (w == typed || !seen.add(w)) continue
                if (!w.startsWith(typed, ignoreCase = true) && !isSubsequence(typed, w)) continue
                publisher.addItem(
                    SimpleCompletionItem(w, "Word", prefix.length, w).kind(CompletionItemKind.Identifier)
                )
                added++
            }
        }
    }
}

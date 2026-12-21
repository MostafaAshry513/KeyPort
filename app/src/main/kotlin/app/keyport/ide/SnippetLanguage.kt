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
        val plan = SnippetEngine.publishPlan(prefix.toString(), Snippets.languageForFile(filePath ?: ""), emptyList())
        publishSnippetRows(publisher, prefix.length, plan.rows)
        base.requireAutoComplete(content, position, publisher, extraArguments)
    }
}

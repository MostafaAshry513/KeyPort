package app.keyport.ide

import android.content.Context
import android.os.Bundle
import com.chaquo.python.PyObject
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.lang.completion.CompletionHelper
import io.github.rosemoe.sora.lang.completion.CompletionItemKind
import io.github.rosemoe.sora.lang.completion.CompletionPublisher
import io.github.rosemoe.sora.lang.completion.SimpleCompletionItem
import io.github.rosemoe.sora.langs.textmate.TextMateLanguage
import io.github.rosemoe.sora.text.CharPosition
import io.github.rosemoe.sora.text.ContentReference
import io.github.rosemoe.sora.util.MyCharacter

/** Starts the embedded Python in the background and holds the jedi completer module. */
object PythonRuntime {
    @Volatile var module: PyObject? = null
    @Volatile var failed: String? = null
    private var started = false

    fun start(context: Context) {
        if (started) return
        started = true
        Thread {
            try {
                if (!Python.isStarted()) Python.start(AndroidPlatform(context.applicationContext))
                val m = Python.getInstance().getModule("completer")
                m.callAttr("warmup")
                module = m
                android.util.Log.i("KeyPort", "python: runtime ready")
            } catch (e: Throwable) {
                failed = e.toString()
                android.util.Log.e("KeyPort", "python: failed: ${e.javaClass.simpleName}")
            }
        }.start()
    }
}

/** TextMate highlighting plus jedi completion for Python. Falls back to word completion if jedi is not ready. */
class PythonLanguage(private val base: TextMateLanguage, private val filePath: String?) : Language by base {

    private companion object {
        const val MAX_SOURCE = 500_000

        /**
         * What this path did, in one line, because a popup that never opens cannot say whether jedi answered with
         * nothing or was never asked. Run 51073685453 could not tell those apart from the outside: the row saw no
         * placement line for the python arm, and every candidate cause - a slow jedi, an exception, an empty
         * answer, a cancelled request - looks identical from there.
         */
        fun log(s: String) { android.util.Log.i("KeyPort", "py-complete $s") }
    }

    override fun requireAutoComplete(
        content: ContentReference,
        position: CharPosition,
        publisher: CompletionPublisher,
        extraArguments: Bundle,
    ) {
        val m = PythonRuntime.module
        if (m == null) {
            log("fallback=no-runtime")
            base.requireAutoComplete(content, position, publisher, extraArguments)
            return
        }
        val t0 = System.nanoTime()
        val prefix = CompletionHelper.computePrefix(content, position, MyCharacter::isJavaIdentifierPart)
        try {
            val full = content.reference.toString()
            // jedi counts code points, not UTF-16 units: convert the column on the cursor line.
            var ls = 0; var ln = position.line
            while (ln > 0 && ls < full.length) { if (full[ls] == '\n') ln--; ls++ }
            val end = (ls + position.column).coerceAtMost(full.length)
            if (end > MAX_SOURCE) { base.requireAutoComplete(content, position, publisher, extraArguments); return }
            // jedi re-parses the whole file on every keystroke: cap what we send.
            val source = if (full.length > MAX_SOURCE) full.substring(0, MAX_SOURCE) else full
            val result = m.callAttr("complete", source, position.line + 1, full.codePointCount(ls, end), filePath)
            val items = result.asList().map { it.asList() }
            log("jedi items=${items.size} prefix='$prefix' ms=${(System.nanoTime() - t0) / 1_000_000}")
            // ONE PLAN FOR BOTH HALVES: which snippets to add, and which of jedi's own words the snippets already carry.
            // Publishing jedi's list and then the merged list offered every name twice - see SnippetPublishTest.
            val plan = SnippetEngine.publishPlan(prefix.toString(), Snippets.languageForFile(filePath ?: ""), items.map { it[0].toString() })
            for (t in items) {
                val name = t[0].toString()
                if (name in plan.covered) continue
                val type = t[1].toString()
                val desc = t[2].toString()
                publisher.addItem(
                    SimpleCompletionItem(name, desc, prefix.length, name).kind(kindOf(type)),
                )
            }
            // SNIPPETS BESIDE JEDI'S WORDS. Until now the popup only ever showed what the analysis engine
            // returned, so a snippet existed only for a user who already knew its prefix and pressed Tab.
            // The plan above drops a jedi word that a snippet also carries - that text is offered once, as the
            // snippet - and what is published here is snippets only, so nothing is listed twice. The row commits
            // its plain text, not its body: the popup cannot start a tab-stop session yet, and a body carrying
            // ${1:name} would land in the file verbatim. The detail marks it as a snippet.
            publishSnippetRows(publisher, prefix.length, plan.rows)
            log("published jedi=${items.count { it[0].toString() !in plan.covered }} snippets=${plan.rows.size} prefix='$prefix' ms=${(System.nanoTime() - t0) / 1_000_000}")
        } catch (e: Exception) {
            log("fallback=exception:${e.javaClass.simpleName} prefix='$prefix' ms=${(System.nanoTime() - t0) / 1_000_000}")
            base.requireAutoComplete(content, position, publisher, extraArguments)
        }
    }

    private fun kindOf(type: String): CompletionItemKind = when (type) {
        "function" -> CompletionItemKind.Function
        "class" -> CompletionItemKind.Class
        "module" -> CompletionItemKind.Module
        "keyword" -> CompletionItemKind.Keyword
        "instance", "statement", "param", "property" -> CompletionItemKind.Variable
        else -> CompletionItemKind.Text
    }
}

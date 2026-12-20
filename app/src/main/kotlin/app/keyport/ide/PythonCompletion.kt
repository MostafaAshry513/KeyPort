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

    private companion object { const val MAX_SOURCE = 500_000 }

    override fun requireAutoComplete(
        content: ContentReference,
        position: CharPosition,
        publisher: CompletionPublisher,
        extraArguments: Bundle,
    ) {
        val m = PythonRuntime.module
        if (m == null) {
            base.requireAutoComplete(content, position, publisher, extraArguments)
            return
        }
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
            for (item in result.asList()) {
                val t = item.asList()
                val name = t[0].toString()
                val type = t[1].toString()
                val desc = t[2].toString()
                publisher.addItem(
                    SimpleCompletionItem(name, desc, prefix.length, name).kind(kindOf(type)),
                )
            }
            // SNIPPETS BESIDE JEDI'S WORDS. Until now the popup only ever showed what the analysis engine
            // returned, so a snippet existed only for a user who already knew its prefix and pressed Tab.
            // SnippetEngine.completionRows drops a server word that is also a snippet prefix, so the same
            // text is offered once and as the snippet. The row commits its plain text, not its body: the
            // popup cannot start a tab-stop session yet, and a body carrying ${1:name} would land in the
            // file verbatim. The detail marks it as a snippet so it is not mistaken for a jedi result.
            val words = result.asList().map { it.asList()[0].toString() }
            for (row in SnippetEngine.completionRows(prefix, Snippets.languageForFile(filePath ?: ""), words)) {
                publisher.addItem(
                    SimpleCompletionItem(row.label, "snippet: " + row.detail, prefix.length, row.plain).kind(CompletionItemKind.Text),
                )
            }
        } catch (_: Exception) {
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

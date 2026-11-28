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
            val source = content.reference.toString()
            val result = m.callAttr("complete", source, position.line + 1, position.column, filePath)
            for (item in result.asList()) {
                val t = item.asList()
                val name = t[0].toString()
                val type = t[1].toString()
                val desc = t[2].toString()
                publisher.addItem(
                    SimpleCompletionItem(name, desc, prefix.length, name).kind(kindOf(type)),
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

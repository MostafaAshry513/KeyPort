package app.keyport.ide

import io.github.rosemoe.sora.lang.completion.CompletionItemKind

/**
 * WHAT A COMPLETION ROW DOES WHEN THE USER PICKS IT. The decision lives here, away from the publisher, because it is the
 * part that can be proved without a device: which jedi types are callable, what text replaces the typed prefix, and how
 * far back from the end of that text the caret belongs.
 *
 * A callable is committed WITH ITS BRACKETS AND THE CARET INSIDE THEM. Until now every row committed its bare name, so
 * "os.path.jo" + Enter gave "os.path.join" and left the user to type "(" and ")" on a phone keyboard - two taps on the
 * two characters a software keyboard hides furthest away, for the completion that is most often the reason the popup was
 * opened. A class is NOT given brackets: a class name is used as a type at least as often as it is called.
 *
 * jedi answers "method" for a method, and kindOf() had no case for it, so a method's row carried the generic Text icon
 * next to a function's row that carried Function. Both are Function now.
 */
data class CompletionStyle(val kind: CompletionItemKind, val commit: String, val caretFromEnd: Int)

object PythonCompletionStyle {
    fun forJedi(name: String, type: String): CompletionStyle = when (type) {
        "function", "method" -> CompletionStyle(CompletionItemKind.Function, "$name()", 1)
        "class" -> CompletionStyle(CompletionItemKind.Class, name, 0)
        "module" -> CompletionStyle(CompletionItemKind.Module, name, 0)
        "keyword" -> CompletionStyle(CompletionItemKind.Keyword, name, 0)
        "instance", "statement", "param", "property" -> CompletionStyle(CompletionItemKind.Variable, name, 0)
        else -> CompletionStyle(CompletionItemKind.Text, name, 0)
    }
}

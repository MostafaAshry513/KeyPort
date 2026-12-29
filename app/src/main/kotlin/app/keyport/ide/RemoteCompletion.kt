package app.keyport.ide

import android.os.Bundle
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.lang.completion.CompletionHelper
import io.github.rosemoe.sora.lang.completion.CompletionItemKind
import io.github.rosemoe.sora.lang.completion.CompletionPublisher
import io.github.rosemoe.sora.lang.completion.SimpleCompletionItem
import io.github.rosemoe.sora.langs.textmate.TextMateLanguage
import io.github.rosemoe.sora.text.CharPosition
import io.github.rosemoe.sora.text.ContentReference
import io.github.rosemoe.sora.util.MyCharacter

/**
 * TextMate highlighting plus LSP member completion for remote TypeScript/JavaScript/Go/Kotlin files
 * (the server-side language server started by MainActivity.ensureRemoteLsp). Falls back to word
 * completion when the server is not running or does not answer in time.
 */
class RemoteCompletionLanguage(
    private val base: TextMateLanguage,
    private val client: () -> LspClient?,
    private val uri: String,
    private val sync: (String) -> Unit,
) : Language by base {

    private companion object { const val MAX_SOURCE = 500_000 }

    // Diagnostics sync (lintTask) is debounced 800 ms, so the server's copy can lag the keystroke that
    // triggered completion; send the current text first. Requests and notifications share one stream,
    // so the completion below always sees this text. Deduped so normal typing does not resend.
    @Volatile private var lastSynced: String? = null
    @Volatile private var lastClient: LspClient? = null   // a restarted server needs a fresh didOpen even for unchanged text

    override fun requireAutoComplete(
        content: ContentReference,
        position: CharPosition,
        publisher: CompletionPublisher,
        extraArguments: Bundle,
    ) {
        val c = runCatching { client() }.getOrNull()
        if (c == null || !c.isRunning) {
            // NO SERVER AND A SERVER THAT ANSWERED NOTHING LOOK THE SAME IN THE POPUP. LspClient writes a line when a
            // completion request fails, and nothing wrote one for the case where no request is made at all - so a
            // window could not tell "the client was never started", "it exited" and "it is running but this file has no
            // language server" apart. The two states are named rather than one "no server", because the fixes differ:
            // one is a lifecycle question and the other is a routing one.
            android.util.Log.i("KeyPortLsp", "completion skipped: client=" + (if (c == null) "none" else "not-running") +
                " uri=$uri line=${position.line} col=${position.column}")
            base.requireAutoComplete(content, position, publisher, extraArguments); return
        }
        // THE CAP IS ASKED BEFORE THE COPY. content.length() is O(1) - TextReference's `end - start` - while txt.length
        // was the length of a string that had to be built first, so a 1 MB buffer copied 2 MB per keystroke to discover
        // that it was over a 500k cap. The decision still needs the text, so the copy stays, below the check: only a
        // buffer that passes pays for it.
        if (content.length() > MAX_SOURCE) {
            // A REFUSAL THAT SAYS NOTHING IS THE SAME READING AS A SERVER WITH NO ANSWER. The local python path caps its
            // source and answers from a prefix, and its line now says so with cut=. This path refuses outright past the
            // cap, so on a large file over ssh the popup silently becomes the base language's identifiers and nothing
            // anywhere says the server was never asked. The two numbers are the whole fact.
            android.util.Log.i("KeyPortLsp", "completion skipped: text=${content.length()} over max=$MAX_SOURCE, server not asked")
            base.requireAutoComplete(content, position, publisher, extraArguments); return
        }
        val txt = content.reference.toString()
        try {
            if (c !== lastClient || txt != lastSynced) { sync(txt); lastSynced = txt; lastClient = c }
            val prefix = CompletionHelper.computePrefix(content, position, MyCharacter::isJavaIdentifierPart)
            // LSP servers return the whole member/global list and expect the client to filter by the
            // typed prefix, and sora shows provider items unfiltered - publishing the raw list lets
            // Enter commit an unrelated item over what was typed (e.g. "alpha" over "z"). Keep prefix
            // matches (label or filterText, case-insensitive) first, then subsequence matches, both in
            // server order, and cap after filtering so unrelated globals cannot push real hits past 50.
            // Subsequence matching only kicks in from two typed characters: a single char is a
            // subsequence of half the default lib (z is in ResizeObserver), so the popup would still
            // hold unrelated items for Enter to commit over the typed char. An empty result publishes
            // nothing (the popup closes) rather than the unfiltered list.
            val p = prefix.toString()
            val t0 = android.os.SystemClock.uptimeMillis()
            val items = c.completionBlocking(uri, position.line, position.column)
            // the same plan the local path uses: snippets to add, and the words they already carry. It needs the
            // server's list, so it is built after the request and before anything is published.
            // AFTER A DOT THE ANSWER IS THE OBJECT'S MEMBERS, NOT THE PACK - the same rule the local python path
            // applies, through the same predicate, because the two paths answered one question two ways: typing os.
            // locally published the members, while the same keystroke over ssh published twelve snippets where the
            // server had members to offer. It is worse here than there: this path has a server that could have
            // answered, and the pack buried it.
            //
            // GATED AT THE PLAN, NOT ONLY AT THE PUBLISH. The plan's covered set is what suppresses a server word that
            // is also a snippet prefix (the loop below skips those), so publishing nothing while still building the
            // plan would drop the server's own member and leave the popup emptier than either list.
            val memberAccess = position.column > 0 &&
                lineStart(txt, position.line) + position.column - 1 < txt.length &&
                txt[lineStart(txt, position.line) + position.column - 1] == '.'
            val plan0 = if (!snippetsAllowedFor(memberAccess)) null else
                SnippetEngine.publishPlan(p, Snippets.languageForFile(uri), items.map { it.label })
            // THE PREFIX BAND IS ORDERED, NOT LEFT IN THE SERVER ORDER. A language server answers sorted by name, so
            // inside the band the tightest prefix sits wherever the alphabet puts it: pth answers defpath, fpathconf
            // and fspath above path, and Enter commits the first row. That is the failure FuzzyCompletionRank was
            // written for and the python path already asks it; this was the one place the ranker was not consulted.
            // The subsequence band below stays in server order - it is already the second band, and the ranker's job
            // here is which prefix match comes first.
            val prefRows = items.filter { matchesPrefix(it, p) }
            val pref = FuzzyCompletionRank.order(p, prefRows.map { it.label }).map { prefRows[it] }
            val sub = if (p.length >= 2) items.filter { !matchesPrefix(it, p) && matchesSubsequence(it, p) } else emptyList()
            android.util.Log.i("KeyPortLsp", "completion: ${position.line}:${position.column} prefix='$p' raw=${items.size} prefixHits=${pref.size} subseqHits=${sub.size} textLen=${txt.length} ms=${android.os.SystemClock.uptimeMillis() - t0}")
            for (i in (pref + sub).take(50)) {
                if (plan0 != null && i.label in plan0.covered) continue   // the snippet carries this text; publishing both lists it twice
                // LSP: a textEdit is the authoritative commit - it names the range to replace. typescript-
                // language-server covers the trigger dot itself (range "." -> newText ".alpha"), so using
                // insertText alone double-inserts the dot ("foo..alpha"). Translate the edit into sora's
                // prefixLength/commitText at the request position; an edit that does not line up with it
                // is skipped rather than committed as wrong text.
                val te = i.textEdit
                if (te != null) {
                    val r = te.first
                    if (r.start.line != position.line || r.end.line != position.line || r.end.character != position.column || r.start.character > position.column) continue
                    val ct = stripSnippet(te.second, i.isSnippet)
                    val pl = position.column - r.start.character
                    val tail = i.replaceEndCol
                    if (tail != null && tail > position.column) {
                        publisher.addItem(KpTailCompletionItem(i.label, i.kindName, pl, ct, tail).kind(kindOf(i.kind)))
                    } else {
                        publisher.addItem(SimpleCompletionItem(i.label, i.kindName, pl, ct).kind(kindOf(i.kind)))
                    }
                } else {
                    publisher.addItem(SimpleCompletionItem(i.label, i.kindName, prefix.length, stripSnippet(i.insertText, i.isSnippet)).kind(kindOf(i.kind)))
                }
            }
            // SNIPPETS BESIDE TSSERVER'S WORDS. The local python path publishes these (PythonCompletion);
            // this path did not, so a .ts or .js file opened over ssh got a popup that never mentioned the
            // snippets its own language has - same editor, same pack, different popup. Same merge, so both
            // paths answer one question: the language's snippets for the typed prefix first, a server word
            // that is also a snippet prefix offered once as the snippet, the cap applied after the merge.
            //
            // THE LANGUAGE COMES FROM THE FILE'S EXTENSION, not from the server's languageId. The local path
            // derives its pack from the name it is editing, and taking languageId here would give a .ts over
            // ssh a different pack from the same .ts locally - the same defect one layer down. The row
            // commits plain text because the popup cannot start a tab-stop session yet.
            if (plan0 != null) publishSnippetRows(publisher, prefix.length, plan0.rows)
        } catch (_: Exception) {
            base.requireAutoComplete(content, position, publisher, extraArguments)
        }
    }

    /** The index of the first character of [line] in [text], for reading the character before the caret. */
    private fun lineStart(text: String, line: Int): Int {
        var i = 0; var n = line
        while (n > 0 && i < text.length) { if (text[i] == '\n') n--; i++ }
        return i
    }

    private fun matchesPrefix(i: app.keyport.ide.CompletionItem, p: String): Boolean =
        p.isEmpty() || i.label.startsWith(p, true) || i.filterText?.startsWith(p, true) == true

    private fun matchesSubsequence(i: app.keyport.ide.CompletionItem, p: String): Boolean {
        if (p.isEmpty()) return true
        val t = i.filterText ?: i.label
        var k = 0
        for (ch in t) if (k < p.length && ch.lowercaseChar() == p[k].lowercaseChar()) k++
        return k == p.length
    }

    private fun stripSnippet(text: String, isSnippet: Boolean): String = stripSnippetText(text, isSnippet)

    private fun kindOf(k: Int): CompletionItemKind = when (k) {
        2, 3 -> CompletionItemKind.Function
        7 -> CompletionItemKind.Class
        8, 9 -> CompletionItemKind.Module
        14 -> CompletionItemKind.Keyword
        5, 6, 10 -> CompletionItemKind.Variable
        else -> CompletionItemKind.Text
    }
}

/** SimpleCompletionItem that also overtypes the identifier tail after the caret when it already matches
 *  the rest of the commit text (LSP insert/replace edit, e.g. foo.al|pha -> alpha), so accepting a
 *  completion mid-identifier never doubles letters. [tailEnd] is the replace range's end column. */
private class KpTailCompletionItem(
    label: String, desc: String, prefixLength: Int, commit: String, private val tailEnd: Int,
) : SimpleCompletionItem(label, desc, prefixLength, commit) {
    override fun performCompletion(editor: io.github.rosemoe.sora.widget.CodeEditor, text: io.github.rosemoe.sora.text.Content, line: Int, column: Int) {
        val commit = commitText ?: return
        var endCol = column
        if (tailEnd > column) {
            val tail = commit.substring(prefixLength.coerceAtMost(commit.length))
            val lineText = text.getLine(line).toString()
            val want = tail.length.coerceAtMost(lineText.length - column).coerceAtMost(tailEnd - column)
            if (want > 0 && lineText.regionMatches(column, tail, 0, want)) endCol = column + want
        }
        text.replace(line, column - prefixLength, line, endCol, commit)
    }
}

/**
 * [RemoteCompletionLanguage.stripSnippet]'s body, at file scope so an instrumentation test can run THIS code on Android
 * rather than a copy of the pattern: a `}` that closes no quantifier is a literal on the JVM and a syntax error on
 * Android's ICU-backed regex, so a host test proves nothing here. The private method delegates - one implementation.
 */
internal fun stripSnippetText(text: String, isSnippet: Boolean): String {
    if (!isSnippet) return text
    // THE CLOSING BRACE IS ESCAPED: see the note in LspFeatures.stripSnippet. Same defect, same fix, both engines agree.
    return text.replace(Regex("""\$\{\d+:([^}]*)\}|\$\d+"""), "$1")
}

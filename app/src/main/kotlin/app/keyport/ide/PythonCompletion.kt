package app.keyport.ide

import android.content.Context
import android.os.Bundle
import com.chaquo.python.PyObject
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.github.rosemoe.sora.lang.Language
import io.github.rosemoe.sora.lang.completion.CompletionHelper
import io.github.rosemoe.sora.lang.completion.CompletionPublisher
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

/**
 * A provider that wants a member list asked for when a '.' is typed.
 *
 * THE DOT TRIGGER IS GATED ON THIS, not on the file being Python: the editor asks any language that declares it, so
 * turning it on for another provider is a decision somebody makes here rather than a side effect of the handler
 * existing. The remote/LSP provider does not declare it - its member-access answer is unmeasured - so nothing about it
 * changes when this lands.
 */
interface AsksOnDot {
    val asksOnDot: Boolean
}

/** TextMate highlighting plus jedi completion for Python. Falls back to word completion if jedi is not ready. */
class PythonLanguage(
    private val base: TextMateLanguage,
    private val filePath: String?,
    /** The folder the file lives in, so jedi can resolve a sibling module: see completer.complete. */
    private val projectRoot: String? = null,
    /**
     * The real path of the file, so jedi resolves imports from the folder the file is actually in. The root above covers
     * a module at the project root; this covers a module beside the file in a subfolder, which the root does not.
     */
    private val jediPath: String? = null,
) : Language by base, AsksOnDot {

    override val asksOnDot: Boolean get() = true

    /** What jedi is told the file is: its real path when the app can name one, else the tab's name, as before. */
    private val pathForJedi: String? get() = jediPath ?: filePath

    private companion object {
        const val MAX_SOURCE = 500_000

        /**
         * What this path did, in one line, because a popup that never opens cannot say whether jedi answered with
         * nothing or was never asked. Run 51073685453 could not tell those apart from the outside: the row saw no
         * placement line for the python arm, and every candidate cause - a slow jedi, an exception, an empty
         * answer, a cancelled request - looks identical from there.
         */
        fun log(s: String) { android.util.Log.i("KeyPort", "py-complete $s") }

        /**
         * WHEN THE PREVIOUS REQUEST STARTED, so a publish line can say how far apart two keystrokes were.
         *
         * The throttle drops nothing but it does defer: requireCompletion() defers a keystroke that arrives within
         * cancelCompletionNs (70 ms, DirectAccessProps.java:180) of the previous request instead of starting a second
         * one. ACCEPT-PY-THROTTLE has to make that burst to measure it, and it could not say why it failed - "the two
         * characters reached it further apart than cancelCompletionNs" was an inference from logcat timestamps, which
         * are emission times and not request starts. gapMs names the interval the throttle actually compares, so a row
         * that fails to make a burst can print the distance it did make instead of guessing at one. -1 is the first
         * request in the process, not a gap of zero.
         */
        @Volatile private var previousRequestAtNs = 0L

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
        val previousAt = previousRequestAtNs
        previousRequestAtNs = t0
        val gapMs = if (previousAt == 0L) -1L else (t0 - previousAt) / 1_000_000L
        val prefix = CompletionHelper.computePrefix(content, position, MyCharacter::isJavaIdentifierPart)
        try {
            // THE CAP IS ASKED BEFORE THE COPY, and from the document's own index rather than from the text: a buffer
            // whose caret sits past 500k used to copy itself in full - 2 MB per keystroke on a 1 MB file - only to
            // return one line later. The truncation below still needs the text, so a buffer under the cap copies once,
            // exactly as before. A position the document refuses falls through to the old path rather than bailing out
            // on a guess.
            val caretAt = runCatching { content.getCharIndex(position.line, position.column) }.getOrNull()
            if (caretAt != null && caretAt > MAX_SOURCE) { base.requireAutoComplete(content, position, publisher, extraArguments); return }
            val full = content.reference.toString()
            // jedi counts code points, not UTF-16 units: convert the column on the cursor line.
            var ls = 0; var ln = position.line
            while (ln > 0 && ls < full.length) { if (full[ls] == '\n') ln--; ls++ }
            val end = (ls + position.column).coerceAtMost(full.length)
            // jedi re-parses the whole file on every keystroke: cap what we send.
            val source = if (full.length > MAX_SOURCE) full.substring(0, MAX_SOURCE) else full
            val col = full.codePointCount(ls, end)
            val result = m.callAttr("complete", source, position.line + 1, col, pathForJedi, false, projectRoot)
            var items = result.asList().map { it.asList() }
            log("jedi items=${items.size} prefix='$prefix' ms=${(System.nanoTime() - t0) / 1_000_000}")
            // A SKIPPED LETTER IS NOT A MISSING NAME. jedi matches a prefix, so "os.pth" answers nothing for a "path"
            // that is two rows down on the same screen; the second question asks it as a subsequence, and only when the
            // first came back empty and the prefix is long enough that the answer is not half the module. Measured on
            // the pinned jedi 0.19.2: "os.pth" exact 0, fuzzy 13 with path in it; "os.p" exact 50, fuzzy 146 - which is
            // why the floor is two characters and not one.
            if (items.isEmpty() && prefix.length >= 2) {
                val fuzzy = runCatching {
                    m.callAttr("complete", source, position.line + 1, col, pathForJedi, true, projectRoot).asList().map { it.asList() }
                }.getOrElse {
                    log("jedi fuzzy-failed:${it.javaClass.simpleName} message='${it.message?.take(160)}' prefix='$prefix'")
                    emptyList()
                }
                if (fuzzy.isNotEmpty()) {
                    // THE ORDER IS DECIDED HERE, NOT BY JEDI. jedi answers the second question sorted by name, so the
                    // member the user meant sat seventh of thirteen for "pth" - behind defpath, fpathconf, fspath,
                    // get_exec_path, O_PATH and P_DETACH - and Enter commits the first row. FuzzyCompletionRank orders
                    // the same names by how tightly each one holds the typed characters; see that file for the rules
                    // and FuzzyCompletionRankTest for jedi's own thirteen names in that order.
                    val ranked = FuzzyCompletionRank.order(prefix.toString(), fuzzy.map { it[0].toString() })
                    log("jedi fuzzy items=${fuzzy.size} prefix='$prefix'")
                    log("jedi fuzzy-rank kept=${ranked.size} of ${fuzzy.size} first='${fuzzy.getOrNull(ranked.firstOrNull() ?: -1)?.getOrNull(0) ?: "none"}' prefix='$prefix'")
                    items = ranked.map { fuzzy[it] }
                }
            }
            // ONE PLAN FOR BOTH HALVES: which snippets to add, and which of jedi's own words the snippets already carry.
            // Publishing jedi's list and then the merged list offered every name twice - see SnippetPublishTest.
            // ONE FAILING STEP MUST NOT DISCARD THE OTHERS' RESULTS. The plan runs a regex over every snippet body the
            // prefix matches, and with an empty prefix that is the whole pack; when it threw, the catch below sent the
            // request to the base language and 41 members that had already arrived were never published at all. The plan
            // is now optional: without it every member is published and no snippet is.
            // A DOT IS NOT A PREFIX. computePrefix walks back over identifier characters, and '.' is not one, so after
            // `os.` the prefix is empty - and an empty prefix matches EVERY snippet in the pack. Measured on d86b2c24:
            // typing `o`, `s`, `.` logged jedi items=6, items=1, items=0, and the popup that should have carried the
            // object's members carried 12 snippets instead. A member access therefore gets no snippet rows: the popup
            // carries what the engine answered. An explicit completion with nothing typed still gets the pack, which is
            // the case that makes an empty prefix legitimate.
            // A MEMBER ACCESS IS THE WHOLE RUN BACK TO THE DOT, NOT THE SINGLE CHARACTER BEFORE THE CARET. This read
            // `full[caret - 1] == '.'`, which is true only on the keystroke that types the dot: one character later the
            // caret sits after an identifier and the flag flipped to false, so `os.` reported member=true and `os.pa`
            // reported member=false for the same member access. Measured on the device at 0bbbd30c: "jedi=80 ... member=true"
            // for os. and then "jedi=6 ... prefix='pa' member=false" for the next keystroke. The list did not stop being
            // members - jedi answered the same object's six - but the request stopped SAYING it was one, which re-enabled
            // the snippet plan and made the log describe a word request. Walk back over the identifier run instead: the
            // character before the run is what says whether the run is a member.
            var runStart = end
            while (runStart > ls && (full[runStart - 1].isLetterOrDigit() || full[runStart - 1] == '_')) runStart--
            val memberAccess = runStart > ls && full[runStart - 1] == '.'
            val plan = if (!snippetsAllowedFor(memberAccess)) null else runCatching {
                SnippetEngine.publishPlan(prefix.toString(), Snippets.languageForFile(filePath ?: ""), items.map { it[0].toString() })
            }.getOrElse {
                log("snippets=plan-failed:${it.javaClass.simpleName} message='${it.message?.take(160)}' at=${it.stackTrace.firstOrNull { f -> !f.className.contains("regex") && !f.className.contains("icu") && f.lineNumber > 0 }?.let { f -> f.className.substringAfterLast('.') + ":" + f.lineNumber }} prefix='$prefix'")
                null
            }
            for (t in items) {
                val name = t[0].toString()
                if (plan != null && name in plan.covered) continue
                val type = t[1].toString()
                val desc = t[2].toString()
                // THE ROW'S BEHAVIOUR COMES FROM PythonCompletionStyle, which a JVM test can read: a callable commits
                // its brackets with the caret inside them, a class does not.
                val style = PythonCompletionStyle.forJedi(name, type)
                publisher.addItem(
                    CallCompletionItem(name, desc, prefix.length, style.commit, style.caretFromEnd).kind(style.kind),
                )
            }
            // SNIPPETS BESIDE JEDI'S WORDS. Until now the popup only ever showed what the analysis engine
            // returned, so a snippet existed only for a user who already knew its prefix and pressed Tab.
            // The plan above drops a jedi word that a snippet also carries - that text is offered once, as the
            // snippet - and what is published here is snippets only, so nothing is listed twice. The row commits
            // its plain text, not its body: the popup cannot start a tab-stop session yet, and a body carrying
            // ${1:name} would land in the file verbatim. The detail marks it as a snippet.
            if (plan != null) runCatching { publishSnippetRows(publisher, prefix.length, plan.rows) }
                .onFailure { log("snippets=publish-failed:${it.javaClass.simpleName} message='${it.message?.take(160)}' prefix='$prefix'") }
            // THE POSITION AND THE SOURCE GO WITH THE ANSWER, because a count on its own cannot say which of the three
            // inputs was wrong. Measured on 2026-12-28: jedi 0.19.2 answers 41 members for the row's own fixture at
            // line 13 col 2 and 11 globals at col 1, so a published count of 0 or 11 names a POSITION only when the
            // line, the column, the number of lines in the source and the character at the caret are all on the line
            // with it. `at=` is the character the app believed the caret sat before: a dot there is a member access,
            // and an identifier character there is a caret that is behind the text.
            val at = if (end < full.length) full[end].toString() else "eof"
            log("published jedi=${items.count { plan == null || it[0].toString() !in plan.covered }} snippets=${plan?.rows?.size ?: 0} prefix='$prefix' ms=${(System.nanoTime() - t0) / 1_000_000} line=${position.line + 1} col=$col lines=${full.count { it == '\n' } + 1} at='$at' member=$memberAccess gapMs=$gapMs")
        } catch (e: Exception) {
            // A CATCH THAT TURNS A FAILURE INTO AN EMPTY LIST AND DOES NOT SAY WHY IS A SWALLOWED ACTION. The class name
            // alone named nothing: a PatternSyntaxException here cost an evening because the pattern and the input that
            // produced it were both thrown away. The message names them, and the first frame says which call threw.
            log("fallback=exception:${e.javaClass.simpleName} message='${e.message?.take(160)}' at=${e.stackTrace.firstOrNull { f -> !f.className.contains("regex") && !f.className.contains("icu") && f.lineNumber > 0 }?.let { f -> f.className.substringAfterLast('.') + ":" + f.lineNumber }} prefix='$prefix' ms=${(System.nanoTime() - t0) / 1_000_000}")
            base.requireAutoComplete(content, position, publisher, extraArguments)
        }
    }

}

/**
 * Whether the snippet pack may be offered beside the engine's answer. A member access (`os.`, where the caret sits right
 * after a dot) gets no snippets at all - the pack is a list of statement bodies, not of members, and the prefix there is
 * empty, which matched all of them. Everything else keeps the old behaviour, including an explicit completion with
 * nothing typed, which is exactly when the whole pack is the useful answer. Top-level and pure, so a JVM test can hold it.
 */
internal fun snippetsAllowedFor(memberAccess: Boolean): Boolean = !memberAccess

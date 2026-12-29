package app.keyport.ide

/** A language server that runs on the user's SSH server and talks LSP over the stdio of an exec channel. Pure data and string builders, JVM testable. */
data class RemoteLang(
    val id: String,
    val scopes: Set<String>,
    val bin: String,
    val args: String,
    /** Files that mark a project root, nearest parent folder wins. */
    val markers: List<String>,
    /** Shown to the user when the server binary is missing. */
    val install: String,
)

/**
 * How long a failed language-server attempt keeps the next passive one away, and why the answer is not one number.
 *
 * `remoteLspFailedAt` held a timestamp and the window was one constant, so a check that THREW - a timeout, a session that
 * dropped, a shell that could not start - locked the server out for the same minute as a check that answered "this binary
 * is not installed". Those are different facts with different lifetimes: a missing binary is missing until someone installs
 * it, and a timeout is a moment. The long window is right for the first and wrong for the second, because a flaky network
 * re-arms it on every attempt and completion stays off for a minute at a time over a server that is there.
 *
 * So the window is a function of which failure it was, and the caller stores the deadline it produced rather than a
 * timestamp plus a constant. Nothing here shortens the durable case: a binary that is not installed still waits the full
 * minute before a passive caller asks again.
 */
object RemoteLspPolicy {
    /** How long a passive caller stays away after [checkThrew]. */
    fun lockMs(checkThrew: Boolean, durableMs: Long = 60_000, transientMs: Long = 5_000): Long =
        if (checkThrew) transientMs else durableMs
}

/**
 * What the user is told when a language server is not there, which is not the same as "the check could not run".
 *
 * `ensureRemoteLsp` runs a check on the server and, when it does not find KP_OK, said "${bin} is not installed on the
 * server. Install it with: ..." - in both cases. A check that threw - a timeout, a dropped session, a shell that could not
 * start - is not a server without the language; it is a question that got no answer, and telling a user to install
 * something they already have sends them to fix the wrong machine. The log line already told the two apart
 * ("check-threw" against "check-missing"); the sentence the user reads now does too.
 */
object RemoteLangsHint {
    fun missing(isFailure: Boolean, bin: String, install: String, reason: String?): String =
        if (isFailure) "$bin: the check could not run on the server (" + (reason ?: "no answer") + "), so this says nothing about whether it is installed"
        else "$bin is not installed on the server. Install it with: $install"
}

/**
 * The nearest project root for a language, remembered per FOLDER and not per file.
 *
 * `Doc.lspRoot` held this on the document: one write, no clears. A renamed file kept the root of the folder it used to be
 * in, so its server key stayed the old one and the start command `cd`-ed into a folder that was not there - the editor went
 * quiet for that file until it was reopened. And because it was stored per document, two files in one folder each paid
 * their own round trip to find the same root.
 *
 * The root is a function of the folder, so it is remembered by the folder. A rename changes the folder and therefore the
 * key, and the entry is recomputed with no invalidation to remember; two files in one folder share the one answer. [peek]
 * is what a UI-thread caller uses: it never runs the command, so a tab close cannot block on a round trip.
 */
/**
 * Which client a closing tab's `didClose` belongs to.
 *
 * The close path picked with `if (key != null) remoteLsp[key] else lsp`, so a REMOTE tab whose key was not known yet fell
 * through to the DEVICE's client and told it that a server uri had closed. That is the wrong client by construction: a
 * remote tab's close belongs to the server's client, and when its key is unknown the honest answer is that there is nothing
 * to tell - not the other client.
 */
/**
 * Which server clients are no longer anybody's, so the sweep can stop them.
 *
 * 0002 stops the client whose key the closing tab belonged to. That covers a close, and it cannot cover a MOVE: a file
 * renamed into another project leaves a client on the old root, and no close will ever ask about that key, because no tab
 * belongs to it any more. The sweep asks the general question instead - which keys have no open document - so it covers the
 * move, and it needs no memory of which key a document used to have, which is the same stored fact that caused the bug in
 * the first place.
 */
object LspSweep {
    /** The keys among [clients] that no key in [live] belongs to. */
    fun dead(clients: Collection<String>, live: Set<String>): List<String> = clients.filter { it !in live }
}

object LspCloseTarget {
    enum class Pick { REMOTE, LOCAL, NONE }

    fun pick(isRemote: Boolean, hasKey: Boolean): Pick = when {
        !isRemote -> Pick.LOCAL
        hasKey -> Pick.REMOTE
        else -> Pick.NONE
    }
}

class RemoteRoots {
    private val byDir = HashMap<String, String>()

    /** The root for this language in this folder, computing it once per folder. */
    fun of(langId: String, dir: String, compute: (String) -> String): String =
        byDir.getOrPut(key(langId, dir)) { compute(dir) }

    /** The root already known for this folder, or null. Never computes: this is read from the UI thread. */
    fun peek(langId: String, dir: String): String? = byDir[key(langId, dir)]

    fun key(langId: String, dir: String): String = langId + "|" + dir

    fun size(): Int = byDir.size

    /**
     * The key a document belongs to, or null when nothing is known about its folder yet.
     *
     * This is the whole "is this client still used" question as a function of plain values, so it can be tested without a
     * session: a document whose folder has never been resolved answers null, which is the same answer as "not mine".
     */
    fun keyFor(langId: String, remotePath: String?): String? {
        val dir = remotePath?.substringBeforeLast('/', "/")?.ifEmpty { "/" } ?: return null
        return peek(langId, dir)?.let { langId + "|" + it }
    }
}

object RemoteLangs {
    val all = listOf(
        // THE REACT SCOPES ARE IN THIS SET because .tsx and .jsx have their own grammars now. Before that they resolved
        // to source.ts and source.js and matched these two entries by accident; a scope this set does not name starts no
        // server at all, so a remote .tsx file would have lost go-to-definition the day the grammar landed.
        RemoteLang("ts", setOf("source.ts", "source.js", "source.tsx", "source.js.jsx"), "typescript-language-server", "--stdio",
            listOf("tsconfig.json", "jsconfig.json", "package.json", ".git"), "npm install -g typescript typescript-language-server"),
        RemoteLang("go", setOf("source.go"), "gopls", "",
            listOf("go.work", "go.mod", ".git"), "go install golang.org/x/tools/gopls@latest"),
        RemoteLang("kotlin", setOf("source.kotlin"), "kotlin-language-server", "",
            listOf("settings.gradle.kts", "settings.gradle", "build.gradle.kts", "build.gradle", "pom.xml", ".git"),
            "download kotlin-language-server from https://github.com/fwcd/kotlin-language-server/releases, unzip it and put its bin folder on PATH"),
    )

    fun forScope(scope: String?): RemoteLang? = all.firstOrNull { scope in it.scopes }

    fun languageId(scope: String?): String = when (scope) {
        "source.ts" -> "typescript"; "source.js" -> "javascript"; "source.go" -> "go"; "source.kotlin" -> "kotlin"
        // vscode's own language ids for the two React languages; "plaintext" would tell the server to parse a component
        // as plain text, which answers nothing and looks like a server that is running and has no idea.
        "source.tsx" -> "typescriptreact"; "source.js.jsx" -> "javascriptreact"; else -> "plaintext"
    }

    private fun q(s: String) = "'" + s.replace("'", "'\\''") + "'"

    /** Non-interactive SSH shells often miss the folders where npm, go and cargo put binaries. */
    private const val PATH_PREFIX = "export PATH=\"\$PATH:\$HOME/go/bin:\$HOME/.local/bin:\$HOME/.npm-global/bin:\$HOME/.cargo/bin:/usr/local/go/bin:/usr/local/bin\"; "

    private fun login(script: String) = "bash -lc " + q(PATH_PREFIX + script)

    /** Prints KP_OK when the server binary is on the PATH, KP_MISSING otherwise. */
    fun checkCommand(l: RemoteLang) = login("command -v ${q(l.bin)} >/dev/null 2>&1 && echo KP_OK || echo KP_MISSING")

    /** Prints the nearest parent folder of [dir] (itself included) that holds one of the project markers, or [dir] when none does. */
    fun rootCommand(l: RemoteLang, dir: String): String {
        val markers = l.markers.joinToString(" ") { q(it) }
        return login("d=${q(dir)}; while [ \"\$d\" != / ] && [ -n \"\$d\" ]; do for m in $markers; do [ -e \"\$d/\$m\" ] && { echo \"\$d\"; exit 0; }; done; d=\$(dirname \"\$d\"); done; echo ${q(dir)}")
    }

    fun startCommand(l: RemoteLang, root: String) = login("cd ${q(root)} && exec ${l.bin} ${l.args}".trim())

    /**
     * typescript-language-server exits with "Could not find a valid TypeScript installation" when the project has no typescript of its own,
     * even if it is installed globally. Prints the global tsserver.js to hand over as initializationOptions.tsserver.path, and nothing when the
     * project resolves its own typescript (a copy hoisted into a parent node_modules counts) or none is installed globally.
     */
    fun tsserverPathCommand(root: String): String {
        // The typescript that was installed next to the language server is the best match (npm, nvm and custom prefixes all keep them side by side in node_modules); `npm root -g` is the fallback.
        val script = "cd ${q(root)} && { node -e \"require.resolve('typescript')\" >/dev/null 2>&1 && exit 0; " +
            "b=\"\$(readlink -f \"\$(command -v typescript-language-server)\" 2>/dev/null)\"; d=\"\$(dirname \"\$b\")\"; P=; " +
            "while [ -n \"\$b\" ] && [ \"\$d\" != / ] && [ \"\$d\" != . ]; do if [ \"\$(basename \"\$d\")\" = typescript-language-server ]; then P=\"\$(dirname \"\$d\")/typescript/lib/tsserver.js\"; break; fi; d=\"\$(dirname \"\$d\")\"; done; " +
            "[ -f \"\$P\" ] || P=\"\$(npm root -g 2>/dev/null)/typescript/lib/tsserver.js\"; " +
            "[ -f \"\$P\" ] && echo \"\$P\"; true; }"
        return login(script)
    }

    fun initializationOptions(l: RemoteLang, tsserverPath: String?): Map<String, Any?>? =
        if (l.id == "ts" && !tsserverPath.isNullOrBlank()) mapOf("tsserver" to mapOf("path" to tsserverPath)) else null

    /** file:// URI of a server path, percent-encoded per segment. */
    fun fileUri(path: String): String = "file://" + path.split("/").joinToString("/") {
        java.net.URLEncoder.encode(it, "UTF-8").replace("+", "%20")
    }

    fun pathFromUri(uri: String): String? =
        if (uri.startsWith("file://")) java.net.URLDecoder.decode(uri.removePrefix("file://").replace("+", "%2B"), "UTF-8") else null
}

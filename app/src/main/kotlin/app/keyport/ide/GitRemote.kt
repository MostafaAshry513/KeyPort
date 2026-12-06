package app.keyport.ide

/** One entry from `git status --porcelain`. [code] is the 2-char XY status, e.g. " M", "??", "A ". */
data class GitChange(val path: String, val code: String) {
    val isUntracked get() = code == "??"
    val isStaged get() = code.length == 2 && code[0] != ' ' && code[0] != '?'
    val isModified get() = code.length == 2 && (code[1] == 'M' || code[0] == 'M')
    val isDeleted get() = code.contains('D')
}

data class GitCommit(val hash: String, val author: String, val date: String, val subject: String)

/**
 * Thin git wrapper. [exec] runs a full shell command line (provided by the
 * owner, e.g. over SSH) and returns stdout. No SSH code here.
 */
class GitRemote(private val exec: (String) -> String) {

    private fun q(s: String) = "'" + s.replace("'", "'\\''") + "'"

    /** Output the user is shown as git's own words: stderr is folded in, so a refusal explains itself. */
    private fun git(dir: String, args: String) = exec("git -C ${q(dir)} $args 2>&1")

    /**
     * Output a parser reads. git's stderr is kept out of it: folded into stdout it becomes the first line of the
     * data, and the status parser then reads its status code and its file path out of a warning ("unable to access
     * .../.config/git/ignore", "LF will be replaced by CRLF"). The exit status comes back on its own marker, so a
     * command that failed is reported instead of being read as empty output.
     */
    private fun gitOut(dir: String, args: String): String {
        val r = exec("git -C ${q(dir)} $args 2>/dev/null; echo KPRC=$?")
        val i = r.lastIndexOf("KPRC=")
        if (i < 0) return r
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        if (code != "0") throw IllegalStateException("git $args exited ${code.ifEmpty { "?" }}")
        return r.substring(0, i)
    }

    fun status(dir: String, onSkipped: (List<String>) -> Unit = {}): List<GitChange> =
        parseStatus(gitOut(dir, "status --porcelain=v1 -z"), onSkipped)

    fun diffFile(dir: String, path: String): String =
        git(dir, "diff HEAD --no-color -U3 -- ${q(path)}")

    fun commit(dir: String, msg: String): String =
        git(dir, "commit -a -m ${q(msg)}")

    fun log(dir: String, n: Int): List<GitCommit> =
        parseLog(gitOut(dir, "log -n ${n.coerceIn(1, 1000)} --pretty=format:%h%x1f%an%x1f%ad%x1f%s%x1e --date=short"))

    fun stage(dir: String, path: String) = git(dir, "add -- ${q(path)}")
    fun unstage(dir: String, path: String) = git(dir, "reset -q HEAD -- ${q(path)}")
    fun commitStaged(dir: String, msg: String) = git(dir, "commit -m ${q(msg)}")
    fun stagedDiff(dir: String, path: String) = git(dir, "diff --cached --no-color -U3 -- ${q(path)}")
    /** [notInHead]: file is new (untracked, or staged but never committed): unstage it if needed, then delete it. */
    fun discard(dir: String, path: String, notInHead: Boolean) =
        if (notInHead) git(dir, "rm -f -q --cached -- ${q(path)}; git -C ${q(dir)} clean -f -q -- ${q(path)}")
        else git(dir, "checkout HEAD -- ${q(path)}")
    fun branches(dir: String): List<GitBranch> =
        GitParse.parseBranches(gitOut(dir, "branch -a --format=%(HEAD)%x1f%(refname:short)"))
    fun checkout(dir: String, name: String) = git(dir, "checkout ${q(name)}")
    fun checkoutTrack(dir: String, remoteName: String) = git(dir, "checkout --track ${q(remoteName)}")
    fun createBranch(dir: String, name: String) = git(dir, "checkout -b ${q(name)}")
    fun stageAll(dir: String) = git(dir, "add -A")
    fun unstageAll(dir: String) = git(dir, "reset -q")
    fun show(dir: String, hash: String) = git(dir, "show --stat --no-color -p ${q(hash)}")
    fun checkoutCommit(dir: String, hash: String) = git(dir, "checkout ${q(hash)}")
    fun stashList(dir: String) = git(dir, "stash list")
    fun stashPush(dir: String) = git(dir, "stash push -u")
    fun stashPop(dir: String) = git(dir, "stash pop")
    fun hunks(dir: String, path: String): List<GitHunk> =
        GitParse.parseHunks(gitOut(dir, "diff HEAD --no-color -U0 -- ${q(path)}"))
    fun blameLine(dir: String, path: String, line: Int): GitBlame? =
        GitParse.parseBlame(gitOut(dir, "blame --porcelain -L $line,$line -- ${q(path)}"))

    fun branch(dir: String): String {
        val out = gitOut(dir, "rev-parse --abbrev-ref HEAD").trim()
        return out
    }

    companion object {
        /** The characters a porcelain v1 XY status code can hold. Anything else is not an entry. */
        private const val PORCELAIN = " MADRCU?!T"

        /** A status code: two of [PORCELAIN] and not two spaces. "wa" and "fa" are git's words, not codes. */
        fun isStatusCode(c: String) = c.length == 2 && c[0] in PORCELAIN && c[1] in PORCELAIN && c != "  "

        /**
         * Parses NUL-separated porcelain v1 output (also tolerates newline-separated).
         *
         * A part that does not start with a status code is not an entry: it is git's own words that reached the
         * stream anyway (a warning, a `hint:`, `fatal: ...`). It goes to [onSkipped] instead of being shown as a
         * file with a nonsense path - and instead of being dropped in silence, which is the worse of the two.
         */
        fun parseStatus(raw: String, onSkipped: (List<String>) -> Unit = {}): List<GitChange> {
            if (raw.isEmpty()) return emptyList()
            val out = ArrayList<GitChange>()
            val skipped = ArrayList<String>()
            if (raw.contains('\u0000')) {
                val parts = raw.split('\u0000')
                var i = 0
                while (i < parts.size) {
                    val p = parts[i]
                    val code = if (p.length >= 4) p.substring(0, 2) else ""
                    if (isStatusCode(code)) {
                        out.add(GitChange(p.substring(3), code))
                        if (code[0] == 'R' || code[0] == 'C') i++ // skip origin path
                    } else if (p.isNotBlank()) skipped.add(p.lineSequence().first().take(160))
                    i++
                }
            } else {
                for (l in raw.lines()) {
                    val code = if (l.length >= 4) l.substring(0, 2) else ""
                    if (isStatusCode(code)) {
                        var path = l.substring(3)
                        if (" -> " in path) path = path.substringAfter(" -> ")
                        if (path.length >= 2 && path.startsWith("\"") && path.endsWith("\"")) path = path.substring(1, path.length - 1)
                        out.add(GitChange(path, code))
                    } else if (l.isNotBlank()) skipped.add(l.take(160))
                }
            }
            if (skipped.isNotEmpty()) onSkipped(skipped)
            return out
        }

        fun parseLog(raw: String): List<GitCommit> =
            raw.split('\u001e').mapNotNull {
                val f = it.trim('\n', '\r').split('\u001f')
                if (f.size >= 4 && f[0].isNotBlank()) GitCommit(f[0], f[1], f[2], f[3]) else null
            }
    }
}

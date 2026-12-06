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
    private fun git(dir: String, args: String) = exec("git -C ${q(dir)} $args 2>&1")

    fun status(dir: String): List<GitChange> =
        parseStatus(git(dir, "status --porcelain=v1 -z"))

    fun diffFile(dir: String, path: String): String =
        git(dir, "diff HEAD --no-color -U3 -- ${q(path)}")

    fun commit(dir: String, msg: String): String =
        git(dir, "commit -a -m ${q(msg)}")

    fun log(dir: String, n: Int): List<GitCommit> =
        parseLog(git(dir, "log -n ${n.coerceIn(1, 1000)} --pretty=format:%h%x1f%an%x1f%ad%x1f%s%x1e --date=short"))

    fun stage(dir: String, path: String) = git(dir, "add -- ${q(path)}")
    fun unstage(dir: String, path: String) = git(dir, "reset -q HEAD -- ${q(path)}")
    fun commitStaged(dir: String, msg: String) = git(dir, "commit -m ${q(msg)}")
    fun stagedDiff(dir: String, path: String) = git(dir, "diff --cached --no-color -U3 -- ${q(path)}")
    /** [notInHead]: file is new (untracked, or staged but never committed): unstage it if needed, then delete it. */
    fun discard(dir: String, path: String, notInHead: Boolean) =
        if (notInHead) git(dir, "rm -f -q --cached -- ${q(path)}; git -C ${q(dir)} clean -f -q -- ${q(path)}")
        else git(dir, "checkout HEAD -- ${q(path)}")
    fun branches(dir: String): List<GitBranch> =
        GitParse.parseBranches(git(dir, "branch -a --format=%(HEAD)%x1f%(refname:short)"))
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
        GitParse.parseHunks(git(dir, "diff HEAD --no-color -U0 -- ${q(path)}"))

    /**
     * Stage the hunks at [indices] of the file's unstaged diff.
     *
     * Not written yet: this stages the whole file, which is the bug the property in GitStageBlameTest describes.
     * The test is red on purpose until the hunk selection lands.
     */
    fun stageHunks(dir: String, path: String, indices: Set<Int>) = git(dir, "add -- ${q(path)}")

    /** Unstage the hunks at [indices] of the file's staged diff. Whole file for now, see [stageHunks]. */
    fun unstageHunks(dir: String, path: String, indices: Set<Int>) = git(dir, "reset -q HEAD -- ${q(path)}")

    /**
     * The hunks the working tree has and the index does not: what [stageHunks] numbers. [hunks] is the diff against
     * HEAD, which is what the pane draws, and the two differ as soon as a file is partly staged.
     */
    fun unstagedHunks(dir: String, path: String): List<GitHunk> =
        GitParse.parseHunks(git(dir, "diff --no-color -U0 -- ${q(path)}"))

    /** The hunks the index holds for [path], in the same shape as [hunks]. */
    fun stagedHunks(dir: String, path: String): List<GitHunk> =
        GitParse.parseHunks(git(dir, "diff --cached --no-color -U0 -- ${q(path)}"))

    fun blameLine(dir: String, path: String, line: Int): GitBlame? =
        GitParse.parseBlame(git(dir, "blame --porcelain -L $line,$line -- ${q(path)}"))

    fun branch(dir: String): String {
        val out = git(dir, "rev-parse --abbrev-ref HEAD").trim()
        return out
    }

    companion object {
        /** Parses NUL-separated porcelain v1 output (also tolerates newline-separated). */
        fun parseStatus(raw: String): List<GitChange> {
            if (raw.isEmpty()) return emptyList()
            val out = ArrayList<GitChange>()
            if (raw.contains('\u0000')) {
                val parts = raw.split('\u0000')
                var i = 0
                while (i < parts.size) {
                    val p = parts[i]
                    if (p.length >= 4) {
                        val code = p.substring(0, 2)
                        out.add(GitChange(p.substring(3), code))
                        if (code[0] == 'R' || code[0] == 'C') i++ // skip origin path
                    }
                    i++
                }
            } else {
                for (l in raw.lines()) {
                    if (l.length < 4) continue
                    val code = l.substring(0, 2)
                    var path = l.substring(3)
                    if (" -> " in path) path = path.substringAfter(" -> ")
                    if (path.length >= 2 && path.startsWith("\"") && path.endsWith("\"")) path = path.substring(1, path.length - 1)
                    out.add(GitChange(path, code))
                }
            }
            return out
        }

        fun parseLog(raw: String): List<GitCommit> =
            raw.split('\u001e').mapNotNull {
                val f = it.trim('\n', '\r').split('\u001f')
                if (f.size >= 4 && f[0].isNotBlank()) GitCommit(f[0], f[1], f[2], f[3]) else null
            }
    }
}

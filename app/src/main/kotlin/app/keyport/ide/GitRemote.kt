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
/**
 * A git command that exited non-zero, with git's own words.
 *
 * [words] is what git printed on stderr and stdout together, fetched once on the failure path because the parse path
 * discards stderr on purpose (see gitOut). Without it the message a caller can show is "git log exited 128", which tells
 * a user nothing they can act on: the sentence that says "not a git repository" or "index.lock exists" is in [words].
 */
class GitFailure(val args: String, val code: String, val words: String) :
    IllegalStateException("git $args exited ${code.ifEmpty { "?" }}")

/**
 * A command whose result nobody could read: the shell came back without an exit status, or with an empty one.
 *
 * THIS IS THE THIRD STATE, and it is not a failure. "It ran and refused" and "nobody knows whether it ran" are different
 * things to tell a user - the first is a sentence about git, the second is a sentence about this app's ability to ask -
 * and a command that cannot be read must not arrive as a document titled like a success. It is not a [GitFailure]
 * either: that class exists to carry git's own words about a refusal, and there are none here.
 */
class GitUnknown(val args: String, val out: String, val why: String) :
    IllegalStateException("git $args: $why")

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
        // AN UNREAD RESULT IS NOT AN EMPTY ONE. This used to return the text when the marker was missing, which made a
        // status nobody could read arrive as an empty change list: the panel then drew "Clean working tree" over a folder
        // with changes in it. The read side has the same three states as the write side, and the third one is an
        // exception the caller has to answer rather than a value that looks like data.
        if (i < 0) throw GitUnknown(args, r.trim(), "the shell returned no exit status")
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        if (code.isEmpty()) throw GitUnknown(args, r.substring(0, i).trim(), "the exit status came back empty")
        // git's own words, fetched once, only on the failure path: the call above keeps stderr out of the parsed stream on
        // purpose, and a failure the user cannot read is a failure they cannot act on.
        if (code != "0") {
            // A TIMED-OUT COMMAND IS NOT RE-RUN FOR ITS WORDS. The 124 comes from LocalGit, which stopped the process at
            // its timeout and left the sentence in the output; re-running the same command would spend the whole timeout
            // again to print the same sentence, so the panel would take two timeouts to say one thing. The words are what
            // the stopped run already left.
            if (code == TIMEOUT) throw GitFailure(args, code, r.substring(0, i).trim())
            throw GitFailure(args, code, git(dir, args).trim())
        }
        return r.substring(0, i)
    }

    /**
     * A command that changes the repository, judged by the status it exited with.
     *
     * [git] is the display path, where git's words are the answer and the status is never consulted - and that is what
     * made a refused commit silent: `git commit` with nothing staged exits 1 and prints "nothing to commit, working tree
     * clean", which carries none of the words the panel looks for, so the user tapped Commit and nothing happened and
     * nothing was said. A command that changes the repository asks the question the shell can answer.
     *
     * stderr is folded into the output rather than fetched again: on this path the words ARE the message, so one run
     * already holds both the sentence and the status. [gitOut] cannot do that, because a parser reading the stream would
     * read a warning as data - which is why the two contracts stay separate and this one is only for commands whose
     * output nobody parses.
     *
     * A result with no status marker is a failure too, not a success: it means the shell never ran the command, and its
     * own complaint is what came back.
     */
    private fun gitChecked(dir: String, args: String, timeoutSec: Int? = null): String {
        // A COMMAND THAT WAITS ON A NETWORK GETS A LEASH. `timeout` is the same one fetch uses, and it is the only thing
        // between a phone on a dead connection and a push that never returns.
        val prefix = if (timeoutSec != null) "timeout $timeoutSec " else ""
        val r = exec("${prefix}git -C ${q(dir)} $args 2>&1; echo KPRC=$?")
        val i = r.lastIndexOf("KPRC=")
        // NO STATUS IS NOT A STATUS OF ZERO. Without the marker the shell never reported, so what came back is all there
        // is to know - and calling that a success is the one thing it is not.
        if (i < 0) throw GitUnknown(args, r.trim(), "the shell returned no exit status")
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        val out = r.substring(0, i).trim()
        if (code.isEmpty()) throw GitUnknown(args, out, "the exit status came back empty")
        if (code == TIMEOUT && timeoutSec != null) {
            // WHAT A STOPPED COMMAND CHANGED IS NOT KNOWN, and for pull that is the whole point: it may have fetched,
            // merged halfway, or done nothing. The sentence says which of those it cannot rule out rather than claiming
            // nothing happened.
            throw GitFailure(args, "124 (no answer within ${timeoutSec}s)",
                out.ifBlank { "the network did not answer within ${timeoutSec}s and the command was stopped; what it changed before it stopped is not known" })
        }
        if (code != "0") throw GitFailure(args, code, out)
        return out
    }

    /**
     * True when [dir] is inside a work tree, asked of git instead of read off a sentence it printed.
     *
     * "not a git repository" is what git says, and matching that text would make the panel's answer depend on its
     * wording. `rev-parse --git-dir` exits non-zero when there is no repository and prints the git directory when there
     * is, so the exit status is the answer and the text is not consulted.
     */
    fun isRepo(dir: String): Boolean =
        try { gitOut(dir, "rev-parse --git-dir").isNotBlank() } catch (_: GitFailure) { false }

    /**
     * Make [dir] a repository.
     *
     * THE ONE ACTION THE PANEL COULD NOT OFFER. Every other command here assumes a repository already exists, and the
     * only thing the panel could say about a folder of files was that it was not one - so a user with a project on the
     * phone had no way to start versioning it at all. `-q` because the initialisation message ("Initialized empty Git
     * repository in ...") is not something a user asked to read; the document that opens afterwards is.
     *
     * It writes one thing: a `.git` directory in [dir]. Nothing in the working tree is touched, and running it in a
     * repository that already exists re-initialises it, which git allows and this does not special-case.
     */
    fun init(dir: String): String = gitChecked(dir, "init -q")

    fun status(dir: String, onSkipped: (List<String>) -> Unit = {}): List<GitChange> =
        parseStatus(gitOut(dir, "status --porcelain=v1 -z"), onSkipped)

    fun diffFile(dir: String, path: String): String =
        git(dir, "diff HEAD --no-color -U3 -- ${q(path)}")

    fun commit(dir: String, msg: String): String = gitChecked(dir, "commit -a -m ${q(msg)}")

    fun log(dir: String, n: Int): List<GitCommit> =
        parseLog(gitOut(dir, "log -n ${n.coerceIn(1, 1000)} --pretty=format:%h%x1f%an%x1f%ad%x1f%s%x1e --date=short"))

    fun stage(dir: String, path: String) = gitChecked(dir, "add -- ${q(path)}")
    fun unstage(dir: String, path: String) = gitChecked(dir, "reset -q HEAD -- ${q(path)}")
    fun commitStaged(dir: String, msg: String) = gitChecked(dir, "commit -m ${q(msg)}")

    /**
     * Rewrite the last commit's message, keeping the tree it recorded.
     *
     * `--amend` replaces HEAD, so on a branch whose HEAD is already on the server this rewrites published history and
     * the next plain `push` is refused. The caller says so in its own words (see MainActivity.amendLast); this function
     * only runs the command, because a git wrapper that hides a history rewrite behind a successful-looking message is
     * how a user loses a commit they thought they were editing.
     */
    fun amend(dir: String, msg: String) = gitChecked(dir, "commit --amend -m ${q(msg)}")

    /**
     * How many commits HEAD is ahead of its upstream, or null when the branch has no upstream at all.
     *
     * 0 means every commit on this branch is already published, which is the case where amending needs a force push.
     * `gitOut` throws on a non-zero exit, and `rev-list @{u}..HEAD` exits non-zero when there is no upstream, so the
     * null is that case rather than a guess: "no upstream" and "nothing to push" are different answers and the caller
     * must be able to tell them apart.
     */
    fun unpushedCount(dir: String): Int? =
        try { gitOut(dir, "rev-list --count @{u}..HEAD").trim().toIntOrNull() } catch (_: GitFailure) { null }
    fun stagedDiff(dir: String, path: String) = git(dir, "diff --cached --no-color -U3 -- ${q(path)}")
    /** [notInHead]: file is new (untracked, or staged but never committed): unstage it if needed, then delete it. */
    /**
     * Discard the hunks at [indices] of the file's unstaged diff, and only those: the other changes in the file stay
     * in the working tree. The indices are the ones [unstagedHunks] reports for the same file at the same moment, and
     * the patch is cut from the same `-U0` diff those indices are numbered on, exactly as [stageHunks] does.
     *
     * `git apply -R` without `--cached` changes the working tree and leaves the index alone, which is what discarding
     * means: the change is gone from the file, and a staged copy of it would still be committed.
     */
    fun discardHunks(dir: String, path: String, indices: Set<Int>): String {
        val patch = GitPatch.select(gitOut(dir, "diff --no-color -U0 -- ${q(path)}"), indices)
        return if (patch.isEmpty()) "no hunk $indices in $path" else applyToTree(dir, patch)
    }

    /**
     * `git add -N` - intent to add. An untracked file has no index entry, so `git diff` lists nothing for it and its
     * change blocks cannot be staged or discarded; with an intent-to-add entry it is a real one-hunk diff like any
     * other file. It changes the index, so [resetPath] is the way back when the action the user asked for fails.
     */
    fun addIntent(dir: String, path: String) = gitChecked(dir, "add -N -- ${q(path)}")

    /** Undo [addIntent]: drop the path from the index without touching the file on disk. */
    fun resetPath(dir: String, path: String) = git(dir, "reset -q -- ${q(path)}")

    fun discard(dir: String, path: String, notInHead: Boolean) =
        if (notInHead) git(dir, "rm -f -q --cached -- ${q(path)}; git -C ${q(dir)} clean -f -q -- ${q(path)}")
        else git(dir, "checkout HEAD -- ${q(path)}")
    /**
     * Every local and remote branch, the current one first.
     *
     * `for-each-ref` with `%1f`, not `branch --format` with `%x1f`: `git branch --format` does not expand `%x1f`, it
     * prints the literal text, so splitting on 0x1F yields one field and the list comes back empty with no error.
     */
    fun branches(dir: String): List<GitBranch> =
        GitParse.parseBranches(gitOut(dir, "for-each-ref --format='%(HEAD)%1f%(refname:short)' refs/heads refs/remotes"))
    fun checkout(dir: String, name: String) = gitChecked(dir, "checkout ${q(name)}")
    fun checkoutTrack(dir: String, remoteName: String) = gitChecked(dir, "checkout --track ${q(remoteName)}")
    fun createBranch(dir: String, name: String) = gitChecked(dir, "checkout -b ${q(name)}")

    /**
     * Delete a local branch. [force] is `-D`, which git allows on a branch whose commits are not merged anywhere.
     *
     * The refusal is not swallowed: `git()` folds stderr into what it returns, so "the branch is not fully merged" comes
     * back as git's own words. The caller decides what to do with it - here, warn, arm, and delete with -D on a second
     * run - because a wrapper that silently retried with -D would throw away commits nobody was shown.
     */
    fun deleteBranch(dir: String, name: String, force: Boolean = false) =
        git(dir, "branch ${if (force) "-D" else "-d"} ${q(name)}")

    /** True when refs/heads/[name] exists. Used after a delete to report what actually happened, not what was asked. */
    fun branchExists(dir: String, name: String): Boolean =
        try { gitOut(dir, "rev-parse --verify --quiet ${q("refs/heads/$name")}").isNotBlank() } catch (_: GitFailure) { false }

    /**
     * The commits [name] carries that HEAD does not, newest first: what `-D` would leave unreachable.
     *
     * `-d` refuses a branch in this state, and the refusal alone tells the user nothing about what they would lose. This
     * is that list, and it is also the arm's fingerprint: the same branch with the same commits is the state the warning
     * described (see Arm).
     */
    fun unmergedCommits(dir: String, name: String): List<GitCommit> =
        parseLog(gitOut(dir, "log --pretty=format:%h%x1f%an%x1f%ad%x1f%s%x1e --date=short ${q(name)} --not HEAD"))

    /**
     * Fetch the remote's refs and stop there: nothing in the working tree, nothing merged, nothing checked out.
     *
     * This is the command a user needs before deciding whether to pull at all, and the app had no way to run it - so the
     * only route to "is there anything new on the server" was a pull, which merges into the tree they are editing.
     */
    fun fetch(dir: String, timeoutSec: Int = 30): String {
        // `timeout` because this is the one command here that waits on a network, and a phone on a bad connection must
        // not sit in a fetch forever. The exit status comes back on its own marker so a failure is thrown rather than
        // returned as text: gitRun already has one failure surface - git <Title> (failed).txt - and a fetch that failed
        // must not arrive looking like a fetch that worked.
        val r = exec("timeout $timeoutSec git -C ${q(dir)} fetch --prune 2>&1; echo KPRC=$?")
        val i = r.lastIndexOf("KPRC=")
        if (i < 0) return r
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        val out = r.substring(0, i).trim()
        if (code == "0") return out
        if (code == "124") throw GitFailure("fetch --prune", "124 (no answer within ${timeoutSec}s)",
            out.ifBlank { "the network did not answer within ${timeoutSec}s; nothing was fetched and nothing in the working tree changed" })
        throw GitFailure("fetch --prune", code, out)
    }

    /**
     * Copy a repository onto this device, judged by the exit status and given a long leash.
     *
     * THE OTHER HALF OF "GET IT OFF THE DEVICE". Without this the only way a repository got onto a phone was to create
     * it there, so a user with a project on GitHub had no way to open it at all.
     *
     * It runs in [parentDir] and lets git derive the directory name, because that is the name the user was shown; the
     * clone itself is one network command, so it gets the longest leash here - a phone on a slow connection fetching a
     * repository is not the same wait as a status read. A stopped clone may have left a partial directory, and the
     * sentence says so instead of claiming nothing happened.
     */
    fun clone(url: String, parentDir: String, timeoutSec: Int = 120): String =
        gitChecked(parentDir, "clone -- ${q(url)}", timeoutSec)

    /**
     * The URL of this folder's upstream, or null when it has none or it could not be read.
     *
     * Read before credentials are chosen: a token belongs to a host, and the host is in here. It is never displayed
     * without [GitToken.redact], because a repository cloned with a password in its URL keeps it in .git/config.
     */
    /** Every remote as name to URL, read from git each time rather than remembered. */
    fun remotes(dir: String): List<Pair<String, String>> =
        gitOut(dir, "remote -v").lines().map { it.trim() }.filter { it.endsWith("(fetch)") }.mapNotNull { line ->
            val m = Regex("^(\\S+)\\s+(.+)\\s+\\(fetch\\)$").find(line) ?: return@mapNotNull null
            m.groupValues[1] to m.groupValues[2].trim()
        }

    /**
     * Point this folder at a server.
     *
     * THE COMMAND THAT MAKES init AND clone USEFUL. A repository created on the phone has no remote at all, and this app
     * could read one and not write one - so push was impossible on a repository that started here. It writes one line in
     * .git/config and touches nothing in the working tree.
     */
    fun addRemote(dir: String, name: String, url: String) = gitChecked(dir, "remote add ${q(name)} ${q(url)}")

    /** Change where a remote points, leaving the rest of .git/config alone. */
    fun setRemoteUrl(dir: String, name: String, url: String) = gitChecked(dir, "remote set-url ${q(name)} ${q(url)}")

    /** Forget a remote. The branches and the objects stay; only the name and its URL go. */
    fun removeRemote(dir: String, name: String) = gitChecked(dir, "remote remove ${q(name)}")

    fun remoteUrl(dir: String): String? =
        try { gitOut(dir, "remote get-url origin").trim().ifEmpty { null } } catch (_: GitFailure) { null }

    /**
     * Whether a stored token works for [url], answered as one of three things and never as git's words.
     *
     * A token that was saved and is wrong is worse than no token, because the user believes they fixed it. This asks the
     * remote whether it accepts the credentials - `ls-remote` authenticates and lists refs, and its exit status is the
     * answer - and the caller says "works", "the server refused it", or "could not check", with nothing else shown.
     *
     * It runs with whatever credentials the caller put in the environment, so the token is used and never printed: the
     * output of a successful ls-remote is refs and the output of a failed one is git's complaint about authentication,
     * and neither is returned here.
     */
    fun checkRemote(url: String, timeoutSec: Int = 30): RemoteCheck {
        val r = exec("timeout $timeoutSec git ls-remote ${q(url)} 2>&1; echo KPRC=${'$'}?")
        val i = r.lastIndexOf("KPRC=")
        if (i < 0) return RemoteCheck.Unknown
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        return when {
            code.isEmpty() -> RemoteCheck.Unknown
            code == "0" -> RemoteCheck.Valid
            code == TIMEOUT -> RemoteCheck.Unknown
            else -> RemoteCheck.Rejected
        }
    }

    /**
     * Send this branch's commits to its upstream, judged by the exit status.
     *
     * THIS USED TO BE A RAW COMMAND LINE IN THE APP. `gitExec("git -C ... push 2>&1")` returned git's output with no
     * status, so a refused push - non-fast-forward, no credentials, no upstream - arrived as a document titled like a
     * successful push: on the one command whose whole job is to move a user's work off the device. The status is the
     * answer to "did it go", and the leash is what keeps a phone on a dead connection from waiting forever.
     */
    fun push(dir: String, timeoutSec: Int = 60): String = gitChecked(dir, "push", timeoutSec)

    /**
     * Bring the upstream's commits into this branch, judged by the exit status.
     *
     * A pull that fails leaves the working tree in a state nobody can describe from its output - a conflict is half
     * applied, and a stopped one is worse - so the failure is thrown with git's own words and the caller says them.
     */
    fun pull(dir: String, timeoutSec: Int = 60): String = gitChecked(dir, "pull", timeoutSec)

    /**
     * How many commits HEAD is behind its upstream and ahead of it, or null when the branch has no upstream.
     *
     * `rev-list --count --left-right @{u}...HEAD` prints the left side first (reachable from the upstream and not from
     * HEAD: behind), then the right side (ahead). Both numbers come from one command so they describe one moment: two
     * calls can straddle a fetch and report a state that never existed.
     */
    fun aheadBehind(dir: String): Pair<Int, Int>? =
        try {
            val f = gitOut(dir, "rev-list --count --left-right @{u}...HEAD").trim().split(Regex("\\s+"))
            val behind = f.getOrNull(0)?.toIntOrNull()
            val ahead = f.getOrNull(1)?.toIntOrNull()
            if (behind != null && ahead != null) behind to ahead else null
        } catch (_: GitFailure) { null }

    /** The branch's upstream, or null when it has none: deleting the local ref leaves that remote branch alone. */
    /**
     * Take the last commit back and keep its content: `reset --soft HEAD~1` moves HEAD to the parent and leaves the
     * index exactly as the commit left it, so the change is still there and still staged.
     *
     * `--soft` is the whole point. A `--hard` here would discard the work the user was trying to keep, and the two are
     * one word apart in the command they read about; the row that covers this asserts the file's bytes are unchanged,
     * which is the fact that separates them.
     */
    fun undoLastCommit(dir: String): Pair<Boolean, String> {
        // The exit status is on its own marker, the same way gitOut takes it, because "the undo did not happen" has to be
        // told apart from "the undo happened and printed nothing". A refusal here is git's own words - a root commit, a
        // lock, an index git will not touch - and the caller reports it rather than a success it cannot vouch for.
        val r = exec("git -C ${q(dir)} reset --soft HEAD~1 2>&1; echo KPRC=$?")
        val i = r.lastIndexOf("KPRC=")
        if (i < 0) return false to r
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        return (code == "0") to r.substring(0, i)
    }

    /** False on a root commit, where HEAD~1 does not exist and git refuses the undo with its own words. */
    fun hasParent(dir: String): Boolean =
        try { gitOut(dir, "rev-parse --verify --quiet HEAD~1").isNotBlank() } catch (_: GitFailure) { false }

    fun branchUpstream(dir: String, name: String): String? =
        try { gitOut(dir, "rev-parse --abbrev-ref ${q("$name@{u}")}").trim().ifEmpty { null } } catch (_: GitFailure) { null }
    fun stageAll(dir: String) = gitChecked(dir, "add -A")
    fun unstageAll(dir: String) = gitChecked(dir, "reset -q")
    fun show(dir: String, hash: String) = git(dir, "show --stat --no-color -p ${q(hash)}")
    fun checkoutCommit(dir: String, hash: String) = gitChecked(dir, "checkout ${q(hash)}")
    fun stashList(dir: String) = git(dir, "stash list")

    /** The stash entries, one string per line of `stash list` ("stash@{0}: On master: message"), newest first. */
    fun stashEntries(dir: String): List<String> =
        gitOut(dir, "stash list").lines().map { it.trim() }.filter { it.isNotEmpty() }

    /** The ref part of an entry, which is what `stash apply` and `stash drop` take. */
    fun stashRef(entry: String): String = entry.substringBefore(':').trim()

    /**
     * Apply the newest stash and KEEP it, which is the whole difference from pop: the work comes back and the entry stays
     * for the next branch, or for the next try.
     *
     * The exit status comes back with the output because a conflict is not a refusal: `stash apply` exits non-zero with
     * CONFLICT when the change does not apply cleanly, and the work is then half-applied in the tree. Reporting that as
     * "failed" would tell the user nothing about the state they are in, so the caller names it.
     */
    /**
     * True when the index holds unmerged entries: what a conflict IS, as opposed to what git calls it.
     *
     * `stash apply` reports a conflict in prose ("CONFLICT (content): Merge conflict in x"), and the caller used to
     * classify by looking for that word - so a release that reworded it would turn a half-applied tree into "refused",
     * and a user resolving a conflict would be told there was none. The index is the state the conflict is in, and
     * `ls-files -u` lists it without reading any sentence.
     */
    fun hasConflicts(dir: String): Boolean =
        try { gitOut(dir, "ls-files -u").isNotBlank() } catch (_: GitFailure) { false }

    fun stashApply(dir: String, ref: String? = null): Pair<Boolean, String> {
        val args = if (ref == null) "stash apply" else "stash apply ${q(ref)}"
        val r = exec("git -C ${q(dir)} $args 2>&1; echo KPRC=$?")
        val i = r.lastIndexOf("KPRC=")
        if (i < 0) return false to r
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        return (code == "0") to r.substring(0, i)
    }

    /** Drop one stash entry by ref. `-q` because the output of a drop is a hash nobody reads; the caller reports the count. */
    fun stashDrop(dir: String, ref: String) = git(dir, "stash drop -q ${q(ref)}")
    fun stashPush(dir: String) = gitChecked(dir, "stash push -u")
    fun stashPop(dir: String) = gitChecked(dir, "stash pop")
    /**
     * Puts [content] in the index for [path] without touching the working tree, which is what stages a chosen set of
     * lines: `git hash-object -w --stdin` writes the blob and `git update-index --cacheinfo` points the entry at it.
     *
     * The mode is the one the index already holds, because a staged blob with the wrong mode is a file git reports as
     * modified when not one byte of it changed; a path git has never seen has no entry and takes 100644, which is what
     * `git add` gives it. `--add` is what lets the same call create the entry for that new path.
     *
     * The content travels as the argument of `printf '%s'`, quoted by [q], so a line ending in a backslash or holding a
     * quote arrives as itself. A file too large for one command line is refused by name rather than truncated: half a
     * file in the index is worse than a stage the reader has to do another way.
     */
    fun stageLines(dir: String, path: String, content: String): String {
        if (content.length > MAX_STAGE_CHARS) return "this file is too large to stage line by line (${content.length} chars); stage the block or the file"
        val mode = exec("git -C ${q(dir)} ls-files -s -- ${q(path)} 2>/dev/null")
            .lineSequence().firstOrNull()?.substringBefore(' ')
            ?.takeIf { it.length == 6 && it.all { c -> c in '0'..'7' } } ?: "100644"
        val sha = exec("printf '%s' ${q(content)} | git -C ${q(dir)} hash-object -w --stdin 2>/dev/null")
            .lineSequence().lastOrNull { it.length == 40 && it.all { c -> c in '0'..'9' || c in 'a'..'f' } }
            ?: return "git hash-object wrote no object"
        return markerOut(exec("git -C ${q(dir)} update-index --add --cacheinfo ${q("$mode,$sha,$path")} 2>/dev/null; echo KPRC=$?"), "git update-index")
    }

    fun hunks(dir: String, path: String): List<GitHunk> =
        GitParse.parseHunks(gitOut(dir, "diff HEAD --no-color -U0 -- ${q(path)}"))

    /**
     * Stage the hunks at [indices] of the file's unstaged diff, and only those: the diff is cut to the chosen hunks
     * and applied to the index, so the other hunks stay in the working tree. The indices are the ones [hunks] reports
     * for the same file at the same moment, so the caller has to re-read the diff after every stage or unstage.
     *
     * The patch is cut from `-U0`, the same diff the indices are numbered on. Cutting it from `-U3` would merge two
     * changes a few lines apart into one hunk, so index 0 would be both of them and the commit would take a change
     * nobody chose. A `-U0` patch only applies with `--unidiff-zero`, which is why [applyToIndex] passes it.
     */
    fun stageHunks(dir: String, path: String, indices: Set<Int>): String {
        val patch = GitPatch.select(git(dir, "diff --no-color -U0 -- ${q(path)}"), indices)
        return if (patch.isEmpty()) "no hunk $indices in $path" else applyToIndex(dir, patch, reverse = false)
    }

    /** Unstage the hunks at [indices] of the file's staged diff, leaving the rest of the index as it was. */
    fun unstageHunks(dir: String, path: String, indices: Set<Int>): String {
        val patch = GitPatch.select(git(dir, "diff --cached --no-color -U0 -- ${q(path)}"), indices)
        return if (patch.isEmpty()) "no staged hunk $indices in $path" else applyToIndex(dir, patch, reverse = true)
    }

    /**
     * The text the index holds for [path] - what a commit would take right now - or null when git has no entry for
     * it (an untracked file, or a path never added). A trailing `echo` carries the exit code, because `git show`
     * prints nothing at all for a missing entry and an empty string would read as an empty file.
     */
    fun indexText(dir: String, path: String): String? {
        val r = exec("git -C ${q(dir)} show ${q(":$path")} 2>/dev/null; echo KPRC=$?")
        val i = r.lastIndexOf("KPRC=")
        if (i < 0) return null
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        return if (code == "0") r.substring(0, i) else null
    }

    /**
     * Feeds a patch to `git apply --cached`, which changes the index and never the working tree.
     *
     * [patch] must end with a newline: `printf '%s'` does not add one, and git rejects a patch whose last line is
     * unterminated with "patch fragment without header" or "corrupt patch". The strings from [GitPatch] carry it.
     *
     * `--unidiff-zero` is required because the patch carries no context lines: without it git refuses a `-U0` hunk
     * ("patch does not apply") even though the text matches.
     */
    private fun applyToIndex(dir: String, patch: String, reverse: Boolean): String {
        // stdout only, with the exit status on its own marker. `git apply` prints nothing at all when it succeeds, so
        // with `2>&1` a success whose only output is a warning ("unable to access .../.config/git/attributes") hands
        // the pane footer that warning as its first line - and the footer shows git's first line instead of "staged".
        // The reader of this string is a person: a warning where the outcome belongs takes the confirmation away.
        return markerOut(exec("printf '%s' ${q(patch)} | git -C ${q(dir)} apply --cached --unidiff-zero --whitespace=nowarn ${if (reverse) "-R " else ""}- 2>/dev/null; echo KPRC=$?"), "git apply")
    }

    /** Reverse-applies [patch] to the working tree, leaving the index as it is. */
    private fun applyToTree(dir: String, patch: String): String =
        markerOut(exec("printf '%s' ${q(patch)} | git -C ${q(dir)} apply --unidiff-zero --whitespace=nowarn -R - 2>/dev/null; echo KPRC=$?"), "git apply")

    /**
     * The command's stdout, or its own words when it failed. The exit status arrives on a marker of its own because
     * `git apply` prints nothing when it succeeds: with stderr folded in, a success whose only output was a warning
     * would hand the caller that warning in place of the outcome, and an empty string cannot be told from a failure.
     */
    private fun markerOut(r: String, what: String): String {
        val i = r.lastIndexOf("KPRC=")
        if (i < 0) return r.trim()
        val code = r.substring(i + 5).trim().takeWhile { it.isDigit() }
        val out = r.substring(0, i).trim()
        if (code != "0") throw IllegalStateException(out.ifEmpty { "$what exited ${code.ifEmpty { "?" }}" })
        return out
    }

    /**
     * The hunks the working tree has and the index does not: what [stageHunks] numbers. [hunks] is the diff against
     * HEAD, which is what the pane draws, and the two differ as soon as a file is partly staged.
     */
    fun unstagedHunks(dir: String, path: String): List<GitHunk> =
        GitParse.parseHunks(gitOut(dir, "diff --no-color -U0 -- ${q(path)}"))

    /** The hunks the index holds for [path], in the same shape as [hunks]. */
    fun stagedHunks(dir: String, path: String): List<GitHunk> =
        GitParse.parseHunks(gitOut(dir, "diff --cached --no-color -U0 -- ${q(path)}"))
    fun blameLine(dir: String, path: String, line: Int): GitBlame? =
        GitParse.parseBlame(gitOut(dir, "blame --porcelain -L $line,$line -- ${q(path)}"))

    fun branch(dir: String): String {
        val out = gitOut(dir, "rev-parse --abbrev-ref HEAD").trim()
        return out
    }

    companion object {
        /** The status LocalGit leaves when it stopped a command at its timeout: a timed-out command carries 124. */
        const val TIMEOUT = "124"

        /**
         * The directory `git clone <url>` will create: the last path segment, without a trailing `.git`.
         *
         * The panel names the folder before the command runs, so this has to agree with git's own derivation - which it
         * does for both shapes a URL comes in, `https://host/me/proj.git` and `git@host:me/proj.git`. It lives here, not
         * on an instance, because it is a fact about the string and not about any repository.
         */
        /**
         * A remote name git will accept as one path component: no spaces, no slashes, no leading dot, no `.lock` ending.
         *
         * git validates this itself and refuses with its own words, and this is here so the panel can refuse before
         * anything is written - not to replace git's rule with a different one.
         */
        fun validRemoteName(name: String): Boolean =
            name.isNotBlank() && name.length <= 100 && !name.startsWith(".") && !name.endsWith(".lock") &&
                name.all { it.isLetterOrDigit() || it == '-' || it == '_' || it == '.' }

        /**
         * A URL git can fetch from: a scheme, an scp-like `user@host:path`, or a path on this device.
         *
         * Deliberately loose - git knows better than this does, and a new transport should not need a change here. What
         * it rejects is the shape a user gets wrong: a bare `github.com/me/proj`, which git reads as a local path and
         * then fails on with a message about a directory that does not exist.
         */
        fun looksLikeGitUrl(url: String): Boolean {
            val u = url.trim()
            if (u.isEmpty() || u.contains(' ')) return false
            if (u.contains("://")) return true
            if (u.startsWith("/") || u.startsWith("./") || u.startsWith("../") || u.startsWith("~/")) return true
            return Regex("^[^\\s@]+@[^\\s:]+:.+$").matches(u)
        }

        fun cloneDirName(url: String): String =
            url.trim().trimEnd('/').substringAfterLast('/').removeSuffix(".git")

        /**
         * The largest file [stageLines] will hand to one command line. The content travels as a shell argument, and a
         * command line is not a file transport: past this the press is refused by name, never truncated.
         */
        const val MAX_STAGE_CHARS = 100_000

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

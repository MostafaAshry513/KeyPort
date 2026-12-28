package app.keyport.ide

/**
 * When the file tree should re-read the folder, and how old its listing is.
 *
 * THE TREE IS A SNAPSHOT. Both trees - the local Storage Access Framework one and the SFTP one - list the folder when the
 * project opens and then hold that list: nothing tells them a file arrived afterwards. A file pushed to the server, a file
 * another app wrote into the folder, a file a git checkout just created: all of them stay invisible until the project is
 * reopened, and nothing on screen says the listing is older than the folder.
 *
 * WHICH CHANGES CAN CREATE A FILE, and they are not one defect:
 *  - an external write to a server folder (an upload, a git pull on the server, another editor) - the app cannot be told,
 *    there is no notification channel, so the only cure is to ask again when the user asks for the tree;
 *  - an external write to a local folder (another app, a git run in the terminal) - the same, and SAF observers are
 *    uneven across providers, so the same cure applies;
 *  - the app's own create/rename - already refreshed at the point it happens;
 *  - a git command that changes which files exist (pull, checkout, stash pop, undo, discard) - the app knows it ran one,
 *    so it can ask again without being asked.
 *
 * WHAT THIS DOES NOT DO IS POLL. A refresh on a timer or on every keystroke buys a live tree with a round trip per
 * keystroke, and a tree that is busy is worse than a tree that is old: it fights the selection, it can flash an empty
 * folder while a listing is in flight, and on a remote folder it spends the user's connection on nothing. So the refresh
 * runs where the cost is already paid once - entering the tree, and after a command whose whole point was to change files
 * - and the age of the listing is shown, so a tree that is behind says so instead of looking current.
 */
object TreeRefresh {
    /**
     * True when [title] names a git command whose result can add or remove files in the working tree.
     *
     * The titles are the ones the callers already pass, so this reads them the way the user reads the log line: a pull or
     * a checkout can bring files in, a stash pop restores them, an undo takes them back out. `fetch`, `push`, `log`,
     * `diff`, `stage`, `commit` and a new branch change the index, the history or the branch list and not which files
     * exist, so they do not refresh - and a command that is not named here does not refresh either, because the default
     * has to be the cheap one. The new-branch case is the one the first cut of this got wrong, and its own control caught
     * it: `checkout -b` moves HEAD and leaves the working tree alone.
     */
    fun afterGit(title: String): Boolean {
        val t = title.trim().lowercase()
        return t.startsWith("pull") || t.startsWith("checkout") || t.startsWith("stash pop") ||
            t.startsWith("stash apply") || t.startsWith("undo") || t.startsWith("discard")
    }

    /**
     * The age of a listing, in the words the tree header shows.
     *
     * A tree with no listing yet says nothing rather than "0 seconds old": a label that is wrong at the one moment it
     * matters (before anything is read) is worse than no label. Under a minute reads "just now", because a clock that
     * ticks every second on a line nobody needs to the second is noise.
     */
    fun ageLabel(listedAt: Long, now: Long): String {
        if (listedAt <= 0L) return ""
        val secs = ((now - listedAt) / 1000L).coerceAtLeast(0L)
        return when {
            secs < 60 -> "  listed just now"
            secs < 3600 -> "  listed ${secs / 60}m ago"
            else -> "  listed ${secs / 3600}h ago"
        }
    }
}

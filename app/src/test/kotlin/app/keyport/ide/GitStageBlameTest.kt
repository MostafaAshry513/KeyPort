package app.keyport.ide

import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * R11 tail: staging one hunk of a file, blame, and branches, proven on real repositories.
 *
 * Every property here has a control beside it that runs the same scenario against a stubbed implementation and
 * asserts the property FAILS there. A property that cannot go red on the bug it describes proves nothing, so the
 * control is part of the test set, not a note: if hunk staging is ever replaced by `git add -- file`, or blame by
 * "the file's last commit", the control still passes and the property beside it goes red.
 */
class GitStageBlameTest {
    private val scratch = ArrayList<File>()

    @After fun cleanUp() {
        for (d in scratch) d.deleteRecursively()
    }

    /** A throwaway repository with a real git, so the code under test runs the commands it will run on a device. */
    private inner class Repo(name: String = "repo") {
        val root: File

        init {
            root = Files.createTempDirectory("kp-$name-").toFile()
            scratch.add(root)
            git("init -q")
            git("checkout -q -b main")
            git("config user.name 'Mostafa Ashry'")
            git("config user.email 'MostafaAshry513@users.noreply.github.com'")
            git("config commit.gpgsign false")
            git("config core.autocrlf false")
        }

        /** Runs a whole shell line in the repository and returns its combined output, whatever the exit code. */
        fun sh(cmd: String): String {
            val p = ProcessBuilder("sh", "-c", cmd).directory(root).redirectErrorStream(true).start()
            val out = p.inputStream.bufferedReader().readText()
            p.waitFor()
            return out
        }

        /** A git command for the fixture itself: a failure here is a broken test, so it throws. */
        fun git(args: String): String {
            val p = ProcessBuilder("sh", "-c", "git -C '${root.path}' $args 2>&1").directory(root).redirectErrorStream(true).start()
            val out = p.inputStream.bufferedReader().readText()
            val code = p.waitFor()
            if (code != 0) throw IllegalStateException("git $args failed ($code):\n$out")
            return out
        }

        /** The wrapper under test, wired to this repository exactly as the app wires it to a remote shell. */
        fun remote() = GitRemote { cmd -> sh(cmd) }
        fun write(name: String, text: String) = File(root, name).writeText(text)
        fun read(name: String) = File(root, name).readText()
        /** Fixture commit: stages everything first, for setting a repository up. */
        fun commitAll(msg: String) {
            git("add -A")
            git("commit -q -m '$msg'")
        }

        /** Commits only what the index already holds, which is what the staging properties are about. */
        fun commitStaged(msg: String) = git("commit -q -m '$msg'")
        fun head(back: Int = 0) = git("rev-parse HEAD~$back").trim().take(8)
        fun fileAt(rev: String, name: String) = git("show $rev:$name")
    }

    private fun lines(n: Int) = (1..n).joinToString("") { "line $it\n" }

    // The stubs the controls run against. They live here, not in the app: they are the wrong implementations the
    // properties have to be able to catch.

    /** Staging stubbed out to the whole file, the bug the hunk property describes. */
    private fun stageWholeFile(repo: Repo, path: String) { repo.git("add -- '$path'") }

    /** Blame stubbed out to the file's HEAD commit, the bug the blame property describes. */
    private fun blameHeadFallback(repo: Repo, path: String, line: Int): GitBlame? =
        repo.remote().blameLine(repo.root.path, path, 1)?.copy(hash = repo.head(), summary = "HEAD")

    /** A branch list stubbed out to the current branch only, the bug the branch property describes. */
    private fun branchesCurrentOnly(repo: Repo): List<GitBranch> =
        listOf(GitBranch(repo.git("rev-parse --abbrev-ref HEAD").trim(), true, false))

    // ---- stage one hunk ------------------------------------------------------------------------------------

    /** The property: two hunks in one file, one staged, one not, and the commit carries only the staged one. */
    @Test fun aCommitTakesOnlyTheStagedHunkOfAFile() {
        val repo = Repo("stage")
        repo.write("f.txt", lines(20))
        repo.commitAll("base")
        repo.write("f.txt", lines(20).replace("line 3\n", "line 3 STAGED\n").replace("line 17\n", "line 17 UNSTAGED\n"))
        val git = repo.remote()
        assertEquals("the file has to offer two separate hunks or this case means nothing",
            2, git.hunks(repo.root.path, "f.txt").size)
        git.stageHunks(repo.root.path, "f.txt", setOf(0))
        repo.commitStaged("only the staged hunk")

        val inCommit = repo.fileAt("HEAD", "f.txt")
        assertTrue("the staged hunk has to be in the commit", inCommit.contains("line 3 STAGED"))
        assertFalse("the unstaged hunk must not be in the commit", inCommit.contains("line 17 UNSTAGED"))
        assertTrue("the unstaged hunk stays in the working tree", repo.read("f.txt").contains("line 17 UNSTAGED"))
        assertTrue("the staged line does not show as pending any more",
            !git.unstagedHunks(repo.root.path, "f.txt").any { it.newStart <= 3 && it.newStart + it.newCount >= 3 })
    }

    /**
     * The control: the same scenario with staging stubbed out to the whole file. It has to fail on the unstaged hunk
     * landing in the commit - that is the exact red the property above exists to catch.
     */
    @Test fun theHunkPropertyFailsWhenStagingIsStubbedOutToTheWholeFile() {
        val repo = Repo("stage-stub")
        repo.write("f.txt", lines(20))
        repo.commitAll("base")
        repo.write("f.txt", lines(20).replace("line 3\n", "line 3 STAGED\n").replace("line 17\n", "line 17 UNSTAGED\n"))
        stageWholeFile(repo, "f.txt")
        repo.commitStaged("whole file")

        val inCommit = repo.fileAt("HEAD", "f.txt")
        assertTrue("without hunk staging the unstaged hunk lands in the commit: this is the red the property catches",
            inCommit.contains("line 17 UNSTAGED"))
    }

    /** Staging the second hunk must work from the diff as it stands then, not from a stale one. */
    @Test fun theSecondHunkStagesAfterTheFirst() {
        val repo = Repo("stage-two")
        repo.write("f.txt", lines(20))
        repo.commitAll("base")
        repo.write("f.txt", lines(20).replace("line 3\n", "line 3 STAGED\n").replace("line 17\n", "line 17 STAGED\n"))
        val git = repo.remote()
        git.stageHunks(repo.root.path, "f.txt", setOf(0))
        assertEquals("one hunk is left unstaged", 1, git.unstagedHunks(repo.root.path, "f.txt").size)
        git.stageHunks(repo.root.path, "f.txt", setOf(0))
        assertEquals("nothing is left to stage", 0, git.unstagedHunks(repo.root.path, "f.txt").size)
        assertEquals("both hunks are staged", 2, git.stagedHunks(repo.root.path, "f.txt").size)
        repo.commitStaged("both")
        val inCommit = repo.fileAt("HEAD", "f.txt")
        assertTrue(inCommit.contains("line 3 STAGED"))
        assertTrue(inCommit.contains("line 17 STAGED"))
    }

    /** Unstaging one hunk takes it out of the index and leaves the other staged. */
    @Test fun unstageOneHunkKeepsTheOtherStaged() {
        val repo = Repo("unstage")
        repo.write("f.txt", lines(20))
        repo.commitAll("base")
        repo.write("f.txt", lines(20).replace("line 3\n", "line 3 STAGED\n").replace("line 17\n", "line 17 STAGED\n"))
        val git = repo.remote()
        stageWholeFile(repo, "f.txt")
        assertEquals("both hunks are staged", 2, git.stagedHunks(repo.root.path, "f.txt").size)
        git.unstageHunks(repo.root.path, "f.txt", setOf(0))
        assertEquals("one hunk is still staged", 1, git.stagedHunks(repo.root.path, "f.txt").size)
        val staged = git.stagedDiff(repo.root.path, "f.txt")
        assertFalse("the unstaged hunk is out of the index", staged.contains("line 3 STAGED"))
        assertTrue("the other hunk is still in the index", staged.contains("line 17 STAGED"))
    }


    /**
     * Two changes four lines apart: `git diff -U0` calls them two hunks, `git diff -U3` calls them one. The hunk
     * numbers the pane and [GitRemote.hunks] agree on come from -U0, so the patch that gets applied has to be cut
     * from the same -U0 diff. Cut from -U3 instead and index 0 is the merged hunk: the commit takes BOTH changes
     * while the caller asked for one, which is the whole defect this row exists to prevent.
     */
    @Test fun aFileWithTwoCloseChangesStillStagesOnlyTheChosenOne() {
        val repo = Repo("close")
        repo.write("c.txt", lines(20))
        repo.commitAll("base")
        repo.write("c.txt", lines(20).replace("line 5\n", "line 5 A\n").replace("line 9\n", "line 9 B\n"))
        assertEquals("two hunks at -U0, or this case means nothing",
            2, repo.remote().hunks(repo.root.path, "c.txt").size)
        assertEquals("and one merged hunk at -U3, which is why the patch cannot come from there",
            1, GitParse.parseHunks(repo.git("diff --no-color -U3 -- c.txt")).size)
        repo.remote().stageHunks(repo.root.path, "c.txt", setOf(0))
        repo.commitStaged("only the first of two close changes")

        val inCommit = repo.fileAt("HEAD", "c.txt")
        assertTrue("the chosen change is in the commit", inCommit.contains("line 5 A"))
        assertFalse("the change four lines below must not be dragged in with it", inCommit.contains("line 9 B"))
        assertTrue("the other change is still in the working tree", repo.read("c.txt").contains("line 9 B"))
    }

    /** The same file, the other index: the second close change stages on its own. */
    @Test fun theSecondOfTwoCloseChangesStagesOnItsOwn() {
        val repo = Repo("close2")
        repo.write("c.txt", lines(20))
        repo.commitAll("base")
        repo.write("c.txt", lines(20).replace("line 5\n", "line 5 A\n").replace("line 9\n", "line 9 B\n"))
        repo.remote().stageHunks(repo.root.path, "c.txt", setOf(1))
        repo.commitStaged("only the second of two close changes")

        val inCommit = repo.fileAt("HEAD", "c.txt")
        assertTrue("the chosen change is in the commit", inCommit.contains("line 9 B"))
        assertFalse("the first change must not come with it", inCommit.contains("line 5 A"))
        assertTrue("the first change is still in the working tree", repo.read("c.txt").contains("line 5 A"))
    }

    // ---- R11a: the pane stages the change block the view is on -----------------------------------------------

    /** A file whose two changes are far enough apart to be two blocks in the pane and two hunks in the index. */
    private fun twoHunkRepo(): Repo {
        val repo = Repo("pane")
        repo.write("p.txt", lines(20))
        repo.commitAll("base")
        repo.write("p.txt", lines(20).replace("line 3\n", "line 3 FIRST\n").replace("line 17\n", "line 17 SECOND\n"))
        return repo
    }

    /** Exactly what the pane draws: the base text against the file on disk, three context lines around each block. */
    private fun paneDiff(repo: Repo, path: String) =
        WorkingDiffBuilder.build(repo.fileAt("HEAD", path), repo.read(path), WorkingDiffBuilder.DEFAULT_CONTEXT)

    /** The pane's blocks and the hunks `git add` numbers have to be the same list, or Enter stages the wrong change. */
    @Test fun everyPaneBlockMapsToItsOwnHunk() {
        val repo = twoHunkRepo()
        val d = paneDiff(repo, "p.txt")
        val hunks = GitParse.parseHunks(repo.git("diff --no-color -U0 -- p.txt"))
        assertEquals("two blocks in the pane, or this proves nothing", 2, d.changeStarts().size)
        assertEquals("two hunks in the index, or this proves nothing", 2, hunks.size)
        val mapped = d.changeStarts().map { st -> GitPatch.hunkIndexForNewLine(hunks, d.anchorOf(d.blockAt(st)!!)) }
        assertEquals("each block maps to its own hunk, in order", listOf(0, 1), mapped)
    }

    /** A block that only deletes has no new lines: it has to anchor on the line the deleted text sat after. */
    @Test fun aDeletionOnlyBlockMapsToItsHunk() {
        val repo = Repo("del")
        repo.write("d.txt", lines(12))
        repo.commitAll("base")
        repo.write("d.txt", lines(12).replace("line 5\n", ""))
        val d = paneDiff(repo, "d.txt")
        val b = d.blockAt(d.changeStarts()[0])!!
        val hunks = GitParse.parseHunks(repo.git("diff --no-color -U0 -- d.txt"))
        assertEquals(1, hunks.size)
        assertEquals(5, d.anchorOf(b))
        assertEquals(0, GitPatch.hunkIndexForNewLine(hunks, d.anchorOf(b)))
    }

    /** The R11a acceptance without the drawing: the block under the view is staged, the other stays in the tree. */
    @Test fun thePaneStagesTheChangeBlockTheViewIsOn() {
        val repo = twoHunkRepo()
        val git = repo.remote()
        val d = paneDiff(repo, "p.txt")
        val second = d.blockAt(d.changeStarts()[1])!!
        val hunks = GitParse.parseHunks(repo.git("diff --no-color -U0 -- p.txt"))
        val idx = GitPatch.hunkIndexForNewLine(hunks, d.anchorOf(second))
        assertNotNull("the block under the view has to resolve to a hunk", idx)
        git.stageHunks(repo.root.path, "p.txt", setOf(idx!!))
        repo.commitStaged("the block under the view")

        val inCommit = repo.fileAt("HEAD", "p.txt")
        assertTrue("the block under the view is in the commit", inCommit.contains("line 17 SECOND"))
        assertFalse("the other block must not be in the commit", inCommit.contains("line 3 FIRST"))
        assertTrue("the other block is still in the working tree", repo.read("p.txt").contains("line 3 FIRST"))
        assertEquals("the file is still one changed file, with the block the reader did not take",
            1, git.unstagedHunks(repo.root.path, "p.txt").size)
    }

    /**
     * Control for the map itself, not for whole-file staging: the same block under the view, staged through the
     * first-hunk stub R11a replaced. It has to take the block the reader was NOT on, which is what makes the pane
     * property above able to go red on a build where the map is missing. Whole-file staging is the other control,
     * below, and it is a different bug: a stub map still stages one hunk, just the wrong one.
     */
    @Test fun thePanePropertyFailsWhenTheMapIsTheFirstHunkStub() {
        val repo = twoHunkRepo()
        val d = paneDiff(repo, "p.txt")
        val second = d.blockAt(d.changeStarts()[1])!!
        val hunks = GitParse.parseHunks(repo.git("diff --no-color -U0 -- p.txt"))
        val real = GitPatch.hunkIndexForNewLine(hunks, d.anchorOf(second))
        val stubbed = hunks.indices.firstOrNull()
        assertEquals("the map picks the second block's own hunk", 1, real)
        assertEquals("the stub picks the first whatever the line is, or this control proves nothing", 0, stubbed)
        repo.remote().stageHunks(repo.root.path, "p.txt", setOf(stubbed!!))
        repo.commitStaged("the stub map hunk")
        val inCommit = repo.fileAt("HEAD", "p.txt")
        assertTrue("with the stub the commit takes the block the reader was not on", inCommit.contains("line 3 FIRST"))
        assertFalse("and leaves out the block under the view", inCommit.contains("line 17 SECOND"))
        assertTrue("the block under the view is still in the working tree", repo.read("p.txt").contains("line 17 SECOND"))
    }

    /** Control: the same flow against whole-file staging takes both blocks, so the property above can go red. */
    @Test fun thePanePropertyFailsWhenTheBlockStagesTheWholeFile() {
        val repo = twoHunkRepo()
        val d = paneDiff(repo, "p.txt")
        val second = d.blockAt(d.changeStarts()[1])!!
        assertTrue("the anchor has to exist for the control to mean anything", d.anchorOf(second) > 1)
        stageWholeFile(repo, "p.txt")
        repo.commitStaged("whole file")
        assertTrue("with whole-file staging the commit takes the block the reader did not pick",
            repo.fileAt("HEAD", "p.txt").contains("line 3 FIRST"))
    }

    // ---- blame ---------------------------------------------------------------------------------------------

    /** The property: a line is attributed to the commit that wrote it, not to the newest commit in the file. */
    @Test fun blameAttributesEachLineToTheCommitThatWroteIt() {
        val repo = Repo("blame")
        repo.write("f.txt", lines(10))
        repo.commitAll("first")
        val first = repo.head()
        repo.write("f.txt", lines(10).replace("line 5\n", "line 5 rewritten\n"))
        repo.commitAll("second")
        val second = repo.head()
        val git = repo.remote()
        assertEquals("an untouched line belongs to the first commit", first, git.blameLine(repo.root.path, "f.txt", 3)?.hash)
        assertEquals("a rewritten line belongs to the second commit", second, git.blameLine(repo.root.path, "f.txt", 5)?.hash)
    }

    /** The control: blame that falls back to the file's HEAD commit misattributes the untouched line. */
    @Test fun theBlamePropertyFailsWhenBlameFallsBackToHead() {
        val repo = Repo("blame-stub")
        repo.write("f.txt", lines(10))
        repo.commitAll("first")
        repo.write("f.txt", lines(10).replace("line 5\n", "line 5 rewritten\n"))
        repo.commitAll("second")
        val second = repo.head()
        val fallback = blameHeadFallback(repo, "f.txt", 3)
        assertEquals("the HEAD fallback names the newest commit for a line the first commit wrote", second, fallback?.hash)
    }

    /** A line that is edited but not committed is nobody's commit yet, and blame has to say so. */
    @Test fun blameMarksAnUncommittedLine() {
        val repo = Repo("blame-dirty")
        repo.write("f.txt", lines(6))
        repo.commitAll("first")
        repo.write("f.txt", lines(6).replace("line 2\n", "line 2 edited\n"))
        val b = repo.remote().blameLine(repo.root.path, "f.txt", 2)
        assertTrue("an uncommitted line must not be blamed on a commit", b != null && b.summary == "Not committed yet")
    }

    // ---- branches ------------------------------------------------------------------------------------------

    /** The property: the list names every branch and says which one is current, and switching moves HEAD. */
    @Test fun theBranchListNamesEveryBranchAndSwitchingMovesHead() {
        val repo = Repo("branches")
        repo.write("f.txt", lines(3))
        repo.commitAll("first")
        repo.git("branch feature")
        val git = repo.remote()
        val bs = git.branches(repo.root.path)
        assertEquals("both branches are listed", 2, bs.size)
        assertEquals("main is current", "main", bs.firstOrNull { it.current }?.name)
        assertEquals("feature is listed and not current", false, bs.first { it.name == "feature" }.current)
        git.checkout(repo.root.path, "feature")
        assertEquals("switching moves HEAD", "feature", git.branch(repo.root.path))
    }

    /** The control: a list that only reports the current branch loses the other one. */
    @Test fun theBranchPropertyFailsWhenTheListOnlyReportsTheCurrentBranch() {
        val repo = Repo("branches-stub")
        repo.write("f.txt", lines(3))
        repo.commitAll("first")
        repo.git("branch feature")
        val bs = branchesCurrentOnly(repo)
        assertEquals("the stub lists one branch", 1, bs.size)
        assertEquals("and it hides the other", 0, bs.count { it.name == "feature" })
    }
}

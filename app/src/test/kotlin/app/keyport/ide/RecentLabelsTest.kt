package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * RECENT LIST LABELS: a name shown once is left alone, a name shown twice gets its folder so the two rows can be told apart.
 *
 * The phone case is two `app.py` from different projects: before this the list had two identical rows that opened different files.
 */
class RecentLabelsTest {
    @Test fun aUniqueNameKeepsItsBareLabel() {
        assertEquals(listOf("main.py", "README.md"), RecentLabels.disambiguate(listOf("main.py", "README.md"), listOf("/a", "/b")))
    }

    @Test fun aRepeatedNameCarriesItsFolderOnEveryRowItAppearsIn() {
        val labels = RecentLabels.disambiguate(
            listOf("app.py", "util.py", "app.py"),
            listOf("/storage/emulated/0/one", "/storage/emulated/0/lib", "/storage/emulated/0/two/"),
        )
        assertEquals(listOf("app.py  (one)", "util.py", "app.py  (two)"), labels)
    }

    @Test fun anUnknownFolderLeavesTheNameAsItIs() {
        // A remote tab or another provider: a suffix nobody can read is worse than a repeated row.
        assertEquals(listOf("app.py", "app.py"), RecentLabels.disambiguate(listOf("app.py", "app.py"), listOf(null, null)))
        // A list that ends early is treated the same way rather than crashing.
        assertEquals(listOf("app.py", "app.py"), RecentLabels.disambiguate(listOf("app.py", "app.py"), listOf("/a")))
    }

    @Test fun theRecentCommandUsesIt() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        org.junit.Assert.assertTrue(src.contains("val labels = RecentLabels.disambiguate(l.map { recentName(it) }, l.map { SharedStorage.folderOf(it) })"))
        org.junit.Assert.assertTrue(src.contains("showList(l.mapIndexed { i, s -> PRow(labels[i]) { openUri(Uri.parse(s)) } }, \"Recent files\")"))
    }

    @Test fun theRecentFoldersListIsDisambiguatedToo() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        org.junit.Assert.assertTrue(
            src.contains("val labels = RecentLabels.disambiguate(l.map { recentName(it) }, l.map { DocPath.folder(it) })"),
        )
        org.junit.Assert.assertTrue(src.contains("showList(l.mapIndexed { i, s -> PRow(labels[i]) { openFolder(Uri.parse(s), remember = true) } }, \"Recent folders\")"))
    }
}

package app.keyport.ide

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class GitPatchNewFileTest {
    @Test fun aFileInNeitherTheIndexNorHeadIsNew() {
        assertTrue(GitPatch.needsIntentAdd(hasIndexEntry = false, hasHeadEntry = false))
    }

    @Test fun aFileTheIndexAlreadyHoldsIsNotNew() {
        assertFalse(GitPatch.needsIntentAdd(hasIndexEntry = true, hasHeadEntry = false))
        assertFalse(GitPatch.needsIntentAdd(hasIndexEntry = true, hasHeadEntry = true))
    }

    @Test fun aCommittedFileDeletedFromTheIndexIsNotNew() {
        // staged for deletion: HEAD has it, the index does not. `git diff` still answers for it, so no intent-to-add.
        assertFalse(GitPatch.needsIntentAdd(hasIndexEntry = false, hasHeadEntry = true))
    }
}

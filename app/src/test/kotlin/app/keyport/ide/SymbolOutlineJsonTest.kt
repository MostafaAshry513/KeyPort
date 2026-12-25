package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A .json file had no outline at all while every other config format in the tree had one, and a package.json is
 * navigated by its keys.
 */
class SymbolOutlineJsonTest {
    private val pkg = """{
  "name": "keyport",
  "version": "1.0.0",
  "scripts": {
    "build": "gradle assemble",
    "test": "gradle test"
  },
  "files": [
    "a.txt"
  ],
  "main": "index.js"
}"""

    @Test fun aJsonFileListsItsKeysWithTheirNesting() {
        val s = SymbolOutline.extract(pkg, "package.json")
        assertEquals(listOf("name", "version", "scripts", "build", "test", "files", "main"), s.map { it.name })
        assertEquals(listOf(0, 0, 0, 1, 1, 0, 0), s.map { it.level })
    }

    @Test fun aKeyInsideAStringIsNotAKey() {
        val s = SymbolOutline.extract("{\n  \"a\": \"b: c\",\n  \"d\": 1\n}", "x.json")
        assertEquals(listOf("a", "d"), s.map { it.name })
    }

    @Test fun jsoncGetsTheSameOutline() {
        assertEquals(listOf("a"), SymbolOutline.extract("{\n  // a comment\n  \"a\": 1\n}", "settings.jsonc").map { it.name })
    }

    @Test fun aFileThatIsNotJsonStillHasNoOutlineFromThisRule() {
        assertTrue(SymbolOutline.extract("a: 1\n", "notes.txt").isEmpty())
    }
}

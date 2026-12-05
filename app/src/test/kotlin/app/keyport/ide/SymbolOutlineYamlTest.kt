package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The YAML outline: keys nested by indentation, and keys that are not ASCII.
 *
 * Before this, `extract(..., "x.yaml")` matched `^([A-Za-z0-9_."'-]+)\s*:` on every line, so a
 * docker-compose file outlined as `version, services, logging` and nothing else, and an Arabic key
 * did not appear at all even though the grammar scopes it as `entity.name.tag.yaml`.
 *
 * 1. [nestedKeysAppearAtTheirLevel] - the keys you actually navigate to are there, at a depth that
 *    follows the indentation.
 * 2. [arabicKeysAppear] - top level and nested, with the same levels as an ASCII file.
 * 3. [blockScalarsHideTheirContents] - every chomping and indentation indicator, with a body line
 *    that looks like a key.
 * 4. [quotedKeysKeepTheirColon] - a quoted key may contain a colon, a value may not split the line.
 * 5. [sequencesOfMapsOutline] - the key after a dash, and the key on the line under a bare dash.
 * 6. [asciiBehaviourIsUnchanged] - the old matches still come back, in the same order.
 */
class SymbolOutlineYamlTest {

    private fun names(text: String) = SymbolOutline.extract(text, "t.yml").map { it.name }

    @Test
    fun nestedKeysAppearAtTheirLevel() {
        val compose = listOf(
            "version: 2",
            "services:",
            "  web:",
            "    image: nginx",
            "    ports:",
            "      - \"8080:80\"",
            "  db:",
            "    image: postgres",
            "logging:",
            "  level: info",
        ).joinToString("\n")
        val syms = SymbolOutline.extract(compose, "docker-compose.yml")
        assertEquals(
            listOf("version", "services", "web", "image", "ports", "db", "image", "logging", "level"),
            syms.map { it.name },
        )
        assertEquals(0, syms.first { it.name == "services" }.level)
        assertEquals(1, syms.first { it.name == "web" }.level)
        assertEquals(2, syms.first { it.name == "image" }.level)
        assertTrue("a port mapping is not a key", "8080:80" !in syms.map { it.name })
    }

    @Test
    fun arabicKeysAppear() {
        val text = listOf(
            "\u0627\u0644\u0645\u0641\u062a\u0627\u062d: \u0642\u064a\u0645\u0629",
            "\u0627\u0644\u0642\u0633\u0645:",
            "  \u0627\u0644\u0627\u0633\u0645: \u0623\u062d\u0645\u062f",
            "  nested_en:",
            "    \u0631\u0642\u0645: 5",
        ).joinToString("\n")
        val syms = SymbolOutline.extract(text, "ar.yaml")
        assertEquals(
            listOf(
                "\u0627\u0644\u0645\u0641\u062a\u0627\u062d",
                "\u0627\u0644\u0642\u0633\u0645",
                "\u0627\u0644\u0627\u0633\u0645",
                "nested_en",
                "\u0631\u0642\u0645",
            ),
            syms.map { it.name },
        )
        assertEquals(0, syms[0].level)
        assertEquals(1, syms[2].level)
        assertEquals(2, syms[4].level)
    }

    @Test
    fun blockScalarsHideTheirContents() {
        val text = listOf(
            "a: |", "  x1: 1",
            "b: |-", "  x2: 2",
            "c: |+", "  x3: 3",
            "d: >", "  x4: 4",
            "e: >-", "  x5: 5",
            "f: >+", "  x6: 6",
            "g: |2", "  x7: 7",
            "h: |-2", "  x8: 8",
            "i: |2-", "  x9: 9",
            "j: >+2", "  x10: 10",
            "real: 1",
        ).joinToString("\n")
        assertEquals(listOf("a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "real"), names(text))
    }

    @Test
    fun quotedKeysKeepTheirColon() {
        assertEquals(listOf("a:b", "c:d", "plain"), names("\"a:b\": 1\n'c:d': 2\nplain: 3\n"))
        // a colon inside a value must not split the line twice
        assertEquals(listOf("url", "image"), names("url: http://x:8080/p\nimage: nginx:1.25\n"))
        // a comment after the value is not part of the key
        assertEquals(listOf("key", "other"), names("key: value  # note\nother: 1 # x\n"))
    }

    @Test
    fun sequencesOfMapsOutline() {
        val text = listOf("items:", "  - name: one", "    port: 1", "  -", "    name: two", "    port: 2").joinToString("\n")
        val syms = SymbolOutline.extract(text, "t.yml")
        assertEquals(listOf("items", "name", "port", "name", "port"), syms.map { it.name })
        // the key after a dash sits at the level of the item's other keys, not of the dash
        assertEquals(2, syms.first { it.name == "name" }.level)
        assertEquals(2, syms.first { it.name == "port" }.level)
    }

    @Test
    fun asciiBehaviourIsUnchanged() {
        // every line the old regex matched still matches, in the same order
        val text = "version: 2\nservices:\n  web:\n    image: nginx\n"
        assertEquals(listOf("version", "services", "web", "image"), names(text))
        assertEquals(0, SymbolOutline.extract(text, "t.yml").first().level)
        // comment lines were skipped before and are skipped now
        assertEquals(emptyList<String>(), names("# a comment\n"))
        // and a plain scalar with no colon is not a key
        assertEquals(emptyList<String>(), names("just text\n- item\n"))
    }
}

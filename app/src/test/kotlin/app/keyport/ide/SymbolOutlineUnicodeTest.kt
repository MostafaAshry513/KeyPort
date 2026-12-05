package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The outline has to see the identifier the grammar already colours.
 *
 * [SymbolOutline.id] was `[A-Za-z_$][A-Za-z0-9_$]*`, so a `def`/`class`/`fun`/`func`/`fn`/
 * `struct`/`create table` named in Arabic, Greek or Cyrillic produced no outline entry at all:
 * `extract("def \u062f\u0627\u0644\u0629():\n", "x.py")` came back empty, and Kotlin, Java, JS, Go,
 * Rust, C, shell and SQL all behaved the same. YAML and Markdown were fine because they never use `id`.
 *
 * The class is now `[\\p{L}_$][\\p{L}\\p{N}\\p{M}_$]*`, and [SymbolOutline.pyDef] and the SQL `create`
 * pattern carry the same classes. Every ASCII case is unchanged: [asciiCasesAreUnchanged] holds the
 * exact name/kind/line list each language produced before the widening.
 */
class SymbolOutlineUnicodeTest {

    private fun shape(text: String, file: String) =
        SymbolOutline.extract(text, file).map { "${it.name}/${it.kind}@${it.line}" }

    private fun assertShape(file: String, lines: List<String>, expected: List<String>) {
        assertEquals(expected, shape(lines.joinToString("\n"), file))
    }

    /** x.py */
    @Test
    fun pythonFindsNonLatinDefs() {
        assertShape(
            "x.py",
            listOf(
                "def main():",
                "    pass",
                "",
                "def \u062f\u0627\u0644\u0629():",
                "    pass",
                "",
                "class \u039a\u03bb\u03ac\u03c3\u03b7:",
                "    def \u03bb(self):",
                "        pass",
                "",
                "class \u0444\u0443\u043d\u043a\u0446\u0438\u044f:",
                "    pass",
            ),
            listOf(
                "main/def@0",
                "\u062f\u0627\u0644\u0629/def@3",
                "\u039a\u03bb\u03ac\u03c3\u03b7/class@6",
                "\u03bb/method@7",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f/class@10",
            ),
        )
    }

    /** x.kt */
    @Test
    fun kotlinFindsNonLatinNames() {
        assertShape(
            "x.kt",
            listOf(
                "class A",
                "fun b() {}",
                "class \u0643\u0644\u0627\u0633",
                "fun \u062f\u0627\u0644\u0629() {}",
                "class \u0391\u03bb\u03c6\u03b1",
                "fun \u0444\u0443\u043d\u043a\u0446\u0438\u044f() {}",
            ),
            listOf(
                "A/class@0",
                "b/fun@1",
                "\u0643\u0644\u0627\u0633/class@2",
                "\u062f\u0627\u0644\u0629/fun@3",
                "\u0391\u03bb\u03c6\u03b1/class@4",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f/fun@5",
            ),
        )
    }

    /** B.java */
    @Test
    fun javaFindsNonLatinClassesAndMethods() {
        assertShape(
            "B.java",
            listOf(
                "class B {",
                "    public void \u062f\u0627\u0644\u0629() {",
                "    }",
                "    static int \u03bb(int x) {",
                "        return x;",
                "    }",
                "}",
            ),
            listOf(
                "B/class@0",
                "\u062f\u0627\u0644\u0629/method@1",
                "\u03bb/method@3",
            ),
        )
    }

    /** x.java */
    @Test
    fun javaFindsNonLatinClasses() {
        assertShape(
            "x.java",
            listOf(
                "class A {}",
                "class \u0643\u0644\u0627\u0633 {}",
                "class \u0391\u03bb\u03c6\u03b1 {}",
                "class \u0424\u0443\u043d\u043a\u0446\u0438\u044f {}",
            ),
            listOf(
                "A/class@0",
                "\u0643\u0644\u0627\u0633/class@1",
                "\u0391\u03bb\u03c6\u03b1/class@2",
                "\u0424\u0443\u043d\u043a\u0446\u0438\u044f/class@3",
            ),
        )
    }

    /** x.js */
    @Test
    fun jsFindsNonLatinFunctions() {
        assertShape(
            "x.js",
            listOf(
                "function a() {}",
                "function \u062f\u0627\u0644\u0629() {}",
                "function \u03bb() {}",
                "function \u0444\u0443\u043d\u043a\u0446\u0438\u044f() {}",
            ),
            listOf(
                "a/function@0",
                "\u062f\u0627\u0644\u0629/function@1",
                "\u03bb/function@2",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f/function@3",
            ),
        )
    }

    /** x.go */
    @Test
    fun goFindsNonLatinFuncs() {
        assertShape(
            "x.go",
            listOf(
                "func a() {}",
                "func \u062f\u0627\u0644\u0629() {}",
                "func \u03bb() {}",
                "func \u0444\u0443\u043d\u043a\u0446\u0438\u044f() {}",
            ),
            listOf(
                "a/func@0",
                "\u062f\u0627\u0644\u0629/func@1",
                "\u03bb/func@2",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f/func@3",
            ),
        )
    }

    /** x.rs */
    @Test
    fun rustFindsNonLatinFns() {
        assertShape(
            "x.rs",
            listOf(
                "fn a() {}",
                "fn \u062f\u0627\u0644\u0629() {}",
                "fn \u03bb() {}",
                "fn \u0444\u0443\u043d\u043a\u0446\u0438\u044f() {}",
            ),
            listOf(
                "a/fn@0",
                "\u062f\u0627\u0644\u0629/fn@1",
                "\u03bb/fn@2",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f/fn@3",
            ),
        )
    }

    /** x.c */
    @Test
    fun cFindsNonLatinTypesAndFunctions() {
        assertShape(
            "x.c",
            listOf(
                "struct A {",
                "};",
                "struct \u0643\u0644\u0627\u0633 {",
                "};",
                "int a(int x) {",
                "}",
                "int \u062f\u0627\u0644\u0629(int x) {",
                "}",
                "char *\u03bb(char *s) {",
                "}",
                "int \u0444\u0443\u043d\u043a\u0446\u0438\u044f(int x) {",
                "}",
            ),
            listOf(
                "A/type@0",
                "\u0643\u0644\u0627\u0633/type@2",
                "a/function@4",
                "\u062f\u0627\u0644\u0629/function@6",
                "\u03bb/function@8",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f/function@10",
            ),
        )
    }

    /** x.sh */
    @Test
    fun shellFindsNonLatinFunctions() {
        assertShape(
            "x.sh",
            listOf(
                "a() {",
                "  echo hi",
                "}",
                "\u062f\u0627\u0644\u0629() {",
                "  echo hi",
                "}",
                "\u03bb() {",
                "  echo hi",
                "}",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f() {",
                "  echo hi",
                "}",
            ),
            listOf(
                "a/function@0",
                "\u062f\u0627\u0644\u0629/function@3",
                "\u03bb/function@6",
                "\u0444\u0443\u043d\u043a\u0446\u0438\u044f/function@9",
            ),
        )
    }

    /** x.sql */
    @Test
    fun sqlFindsNonLatinCreates() {
        assertShape(
            "x.sql",
            listOf(
                "create table a (id int);",
                "create table \u062c\u062f\u0648\u0644 (id int);",
                "create table \u03c0\u03af\u03bd\u03b1\u03ba\u03b1\u03c2 (id int);",
                "create table \u0442\u0430\u0431\u043b\u0438\u0446\u0430 (id int);",
                "CREATE OR REPLACE VIEW \u062c\u062f\u0648\u0644 AS select 1;",
                "create unique index \u062c\u062f\u0648\u0644 on a (id);",
            ),
            listOf(
                "a/create@0",
                "\u062c\u062f\u0648\u0644/create@1",
                "\u03c0\u03af\u03bd\u03b1\u03ba\u03b1\u03c2/create@2",
                "\u0442\u0430\u0431\u043b\u0438\u0446\u0430/create@3",
                "\u062c\u062f\u0648\u0644/create@4",
                "\u062c\u062f\u0648\u0644/create@5",
            ),
        )
    }

    /** x.toml */
    @Test
    fun tomlStillFindsTables() {
        assertShape(
            "x.toml",
            listOf(
                "[a]",
                "k = 1",
                "[\u062c\u062f\u0648\u0644]",
                "k = 2",
                "[\u062c\u062f\u0648\u0644.sub]",
            ),
            listOf(
                "a/table@0",
                "\u062c\u062f\u0648\u0644/table@2",
                "\u062c\u062f\u0648\u0644.sub/table@4",
            ),
        )
    }

    /** x.md */
    @Test
    fun markdownStillFindsHeadings() {
        assertShape(
            "x.md",
            listOf(
                "# One",
                "text",
                "## \u0639\u0646\u0648\u0627\u0646",
                "### Three",
            ),
            listOf(
                "One/heading@0",
                "\u0639\u0646\u0648\u0627\u0646/heading@2",
                "Three/heading@3",
            ),
        )
    }

    /** The Kotlin receiver type, the Java return type and the C return type carry names too. */
    @Test
    fun kotlinReceiverTypeIsNotAsciiOnly() {
        assertShape(
            "x.kt",
            listOf(
                "fun String.a() {}",
                "fun String.\u062f\u0627\u0644\u0629() {}",
                "fun \u0646\u0648\u0639.b() {}",
                "fun List<\u0646\u0648\u0639>.\u062f\u0627\u0644\u0629() {}",
            ),
            listOf("a/fun@0", "\u062f\u0627\u0644\u0629/fun@1", "b/fun@2", "\u062f\u0627\u0644\u0629/fun@3"),
        )
    }

    @Test
    fun javaReturnTypeIsNotAsciiOnly() {
        assertShape(
            "x.java",
            listOf(
                "class C {",
                "    public int a() {",
                "    }",
                "    public \u0642\u064a\u0645\u0629 b() {",
                "    }",
                "    static \u0646\u0648\u0639 c(int x) {",
                "    }",
                "}",
            ),
            listOf("C/class@0", "a/method@1", "b/method@3", "c/method@5"),
        )
    }

    @Test
    fun cReturnTypeIsNotAsciiOnly() {
        assertShape(
            "x.c",
            listOf(
                "int a(int x) {",
                "}",
                "\u0642\u064a\u0645\u0629 f(int x) {",
                "}",
                "\u0646\u0648\u0639 *g(char *s) {",
                "}",
            ),
            listOf("a/function@0", "f/function@2", "g/function@4"),
        )
    }

    /** ASCII must come out exactly as it did before the class was widened. */
    @Test
    fun asciiCasesAreUnchanged() {
        assertShape("x.py", listOf(
            "import os",
            "_x = 1",
            "class Foo:",
            "    def bar(self, a):",
            "        def inner():",
            "            pass",
            "    async def baz(self):",
            "        pass",
            "def \$weird_name():",
            "    pass",
            "@deco",
            "def decorated():",
            "    pass",
        ), listOf("Foo/class@2", "bar/method@3", "inner/method@4", "baz/method@6", "decorated/def@11"))
        assertShape("x.kt", listOf(
            "package a.b",
            "class A",
            "fun b() {}",
            "private data class C(val x: Int)",
            "object D { fun e() {} }",
            "interface F",
            "val notAFun = 1",
        ), listOf("A/class@1", "b/fun@2", "C/class@3", "D/class@4", "F/class@5", "notAFun/val@6"))
        assertShape("x.sql", listOf(
            "create table t (id int);",
            "CREATE OR REPLACE VIEW v AS select 1;",
            "create unique index \"q\".\"j\" on t (id);",
        ), listOf("t/create@0", "v/create@1", "\"q\".\"j\"/create@2"))
    }
}

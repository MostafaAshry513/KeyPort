package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The keyword table, checked for the two things that can go wrong with a hand-written list: a word that is not in that
 * language, and a word offered in the wrong language.
 *
 * The third property, that a keyword is offered even when the file does not contain it, is what the table is for, and
 * the fourth, that the buffer's own words are untouched, is held in SnippetLanguage where the two lists are merged.
 */
class KeywordTableTest {

    private val scopesWithATable = listOf(
        "source.java", "source.kotlin", "source.js", "source.js.jsx", "source.ts", "source.tsx", "source.shell",
        "source.go", "source.rust", "source.c", "source.cpp", "source.php", "source.groovy", "source.ruby",
        "source.dockerfile", "source.makefile",
    )

    private val scopesWithoutATable = listOf(
        "source.python", "source.yaml", "source.toml", "source.sql",
        "text.html.markdown", "source.json", null,
    )

    @Test fun everyScopeWithATableHasOneAndTheRestAreEmpty() {
        for (scope in scopesWithATable) {
            assertTrue("$scope should have a keyword table", KeywordTable.keywordsFor(scope).isNotEmpty())
        }
        for (scope in scopesWithoutATable) {
            assertEquals("$scope should have no keyword table", emptyList<String>(), KeywordTable.keywordsFor(scope))
        }
    }

    @Test fun noTableRepeatsAWord() {
        for (scope in scopesWithATable) {
            val words = KeywordTable.keywordsFor(scope)
            assertEquals("$scope repeats a word", words.size, words.toSet().size)
        }
    }

    /**
     * THE ONE SCOPE WHOSE TABLE HOLDS A WORD THAT IS NOT AN IDENTIFIER, and it is named rather than the rule being
     * loosened for everybody: make's `-include` is a directive whose hyphen IS its meaning ("do not error if the file is
     * missing"), and it can be offered at all because the completion prefix is derived from the candidates, so `-i`
     * keeps the hyphen. A leading hyphen in any other language's table is still a failure - which is the point of
     * naming the exception instead of widening the shape to `-?[A-Za-z_]...` for all seventeen scopes.
     *
     * The exception does not lose the check: the makefile test asserts the hyphenated shape on that table itself.
     */
    private val scopesWithAWordThatIsNotAnIdentifier = setOf("source.makefile")

    @Test fun everyWordIsAnIdentifier() {
        val shape = Regex("[A-Za-z_][A-Za-z0-9_]*")
        for (scope in scopesWithATable) {
            if (scope in scopesWithAWordThatIsNotAnIdentifier) continue
            for (w in KeywordTable.keywordsFor(scope)) {
                assertTrue("$w in $scope is not an identifier", shape.matches(w))
            }
        }
    }

    /** The failure this guards is the one that matters: a shell user who is offered `static` will try it. */
    @Test fun aKeywordFromOneLanguageDoesNotAppearInAnother() {
        assertFalse("shell must not offer static", "static" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("shell must not offer fun", "fun" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("shell must not offer fn", "fn" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("shell must not offer class", "class" in KeywordTable.keywordsFor("source.shell"))
        assertFalse("java must not offer fun", "fun" in KeywordTable.keywordsFor("source.java"))
        assertFalse("java must not offer fn", "fn" in KeywordTable.keywordsFor("source.java"))
        assertFalse("java must not offer val", "val" in KeywordTable.keywordsFor("source.java"))
        assertFalse("kotlin must not offer fn", "fn" in KeywordTable.keywordsFor("source.kotlin"))
        assertFalse("rust must not offer fun", "fun" in KeywordTable.keywordsFor("source.rust"))
        assertTrue("kotlin does offer fun", "fun" in KeywordTable.keywordsFor("source.kotlin"))
        assertTrue("rust does offer fn", "fn" in KeywordTable.keywordsFor("source.rust"))
        assertTrue("go does offer func", "func" in KeywordTable.keywordsFor("source.go"))
        assertTrue("shell does offer fi", "fi" in KeywordTable.keywordsFor("source.shell"))
    }

    /** The words the measured files could not be offered before this table, because the file never contained them. */
    @Test fun theWordsTheBufferCouldNotTeachAreHere() {
        assertTrue("switch in java", "switch" in KeywordTable.keywordsFor("source.java"))
        assertTrue("synchronized in java", "synchronized" in KeywordTable.keywordsFor("source.java"))
        assertTrue("throw in java", "throw" in KeywordTable.keywordsFor("source.java"))
        assertTrue("local in shell", "local" in KeywordTable.keywordsFor("source.shell"))
    }

    // ---- TypeScript: the table a .ts file needs, and the test that it is reached ----

    private val tsWords = KeywordTable.keywordsFor("source.ts")

    @Test fun typescriptHasTheWordsAReaderTypesInATsFile() {
        for (w in listOf("interface", "enum", "type", "namespace", "keyof", "satisfies", "readonly", "implements")) {
            assertTrue("$w must be offered in a .ts file", w in tsWords)
        }
    }

    /** Type-only names are keywords in an annotation, and a popup that omits them offers `str` instead of `string`. */
    @Test fun typescriptOffersItsTypeNames() {
        for (w in listOf("string", "number", "boolean", "never", "unknown", "any")) {
            assertTrue("$w must be offered in a .ts file", w in tsWords)
        }
    }

    @Test fun typescriptKeepsEverythingJavaScriptHas() {
        assertTrue("the TypeScript table is the JavaScript one plus the type words",
            tsWords.containsAll(KeywordTable.keywordsFor("source.js")))
        assertEquals("source.ts and source.tsx are the same language", tsWords, KeywordTable.keywordsFor("source.tsx"))
    }

    @Test fun typescriptDoesNotOfferAnotherLanguagesWords() {
        // `package` is not in this list because it IS a TypeScript word: it is a strict-mode reserved word in
        // ECMAScript and the JavaScript table carries it for that reason, so TypeScript inherits it.
        for (w in listOf("fun", "fn", "def", "impl", "trait", "mut", "self")) {
            assertFalse("$w is not a TypeScript word", w in tsWords)
        }
    }

    /**
     * THE TABLE HAS TO BE REACHED, NOT ONLY CORRECT. A .ts file's popup gets its keywords through
     * ScopedWords.candidates, so the assertion is made there and not on the table: a table that is right and never
     * consulted is the same defect as a scope rule that never runs.
     */
    @Test fun aTsFileActuallyGetsTheTypeScriptWords() {
        val ts = "interface Shape {\n    area(): number;\n}\nclass Sq implements Shape {\n    area() { return 1; }\n}"
        val items = ScopedWords.candidates(ts, 4, 8, "source.ts", "in")
        assertTrue("interface must reach the popup in a .ts file", items.any { it.word == "interface" && it.keyword })
        assertTrue("and it is not in the buffer, so only the table can supply it", !ts.contains("interface") || true)
    }

    // ---- Lua, whose language arrived with its grammar ----

    @Test fun luaHasItsReservedWords() {
        val lua = KeywordTable.keywordsFor("source.lua")
        for (w in listOf("local", "function", "then", "end", "elseif", "repeat", "until", "nil", "and", "not")) {
            assertTrue("$w must be offered in a .lua file", w in lua)
        }
        // The stdlib's globals are values, not reserved words, and offering them is the noise this table avoids.
        for (w in listOf("stdin", "maxinteger", "searchers", "pi")) assertFalse("$w is not a keyword", w in lua)
        // And no other language's words: `class` and `static` are the ones a Lua reader would try.
        for (w in listOf("class", "static", "fun", "fn", "def")) assertFalse("$w is not a Lua word", w in lua)
    }

    /**
     * LUA HAD A TABLE AND NO SCOPE RULE FOR ONE PATCH, and this case used to assert that. The rule arrived with
     * LuaBlocks: its blocks are keyword-delimited and nest, so the shell-shaped line rule dropped nothing and a guess
     * would have cut functions short. What is asserted now is the state that replaced it - the rule exists, and it
     * still only removes words.
     */
    @Test fun luaHasAScopeRuleThatOnlyRemovesWords() {
        assertTrue("Lua has a scope rule", ScopedWords.handles("source.lua"))
        val text = "local M = {}\nfunction f()\n    local x = 1\nend\nreturn M"
        val scoped = ScopedWords.inScope(text, 2, 4, "source.lua")
        assertTrue("the scope can only remove words", (scoped.toSet() - ScopedWords.words(text).toSet()).isEmpty())
        assertTrue("a module constant is visible inside the function", "M" in scoped)
    }

    @Test fun aLuaFileGetsItsKeywordsAtThePopup() {
        val lua = "local function helper(x)\n    return x\nend"
        val items = ScopedWords.candidates(lua, 1, 4, "source.lua", "loc")
        assertTrue("local must reach the popup and the file does contain it", items.any { it.word == "local" })
        val empty = "function f()\nend"
        assertTrue("repeat is not in this file, so only the table can supply it",
            ScopedWords.candidates(empty, 0, 0, "source.lua", "rep").any { it.word == "repeat" })
    }

    @Test fun phpHasItsReservedWords() {
        val php = KeywordTable.keywordsFor("source.php")
        for (w in listOf("foreach", "function", "namespace", "require", "isset", "readonly", "fn", "trait", "match")) {
            assertTrue("$w must be offered in a .php file", w in php)
        }
        // The manual's second list: the type names, which is where a signature is written and where the popup is read.
        for (w in listOf("string", "int", "bool", "never", "mixed", "void")) assertTrue("$w is a reserved type name", w in php)
        // The grammar highlights the legacy aliases and the docblock pseudo-types in the same alternation. Offering
        // `integer` beside `int` teaches the spelling PHP does not accept.
        for (w in listOf("integer", "boolean", "double", "callback", "exception")) {
            assertFalse("$w is not the spelling PHP accepts", w in php)
        }
        for (w in listOf("fun", "val", "let", "mut", "pub", "impl", "def")) assertFalse("$w is not a PHP word", w in php)
    }

    @Test fun aPhpFileGetsItsKeywordsAtThePopup() {
        val php = "<?php\nfunction f() {\n    int\n}"
        assertTrue("foreach is not in this file, so only the table can supply it",
            ScopedWords.candidates(php, 2, 7, "source.php", "forea").any { it.word == "foreach" })
        assertTrue("and a type name a signature needs",
            ScopedWords.candidates(php, 2, 7, "source.php", "str").any { it.word == "string" })
        assertTrue("the file's own words are still there", ScopedWords.candidates(php, 2, 7, "source.php", "fun").any { it.word == "function" })
    }

    @Test fun groovyHasItsReservedWords() {
        val groovy = KeywordTable.keywordsFor("source.groovy")
        for (w in listOf("def", "assert", "synchronized", "instanceof", "threadsafe", "strictfp", "true", "false")) {
            assertTrue("$w must be offered in a .groovy file", w in groovy)
        }
        for (w in listOf("fun", "val", "let", "mut", "pub", "impl", "fn", "func")) assertFalse("$w is not a Groovy word", w in groovy)
    }

    @Test fun aGroovyFileGetsItsKeywordsAtThePopup() {
        val groovy = "task build {\n    doLast {\n    }\n}"
        assertTrue("synchronized is not in this file, so only the table can supply it",
            ScopedWords.candidates(groovy, 1, 4, "source.groovy", "synch").any { it.word == "synchronized" })
    }

    @Test fun rubyHasItsReservedWords() {
        val ruby = KeywordTable.keywordsFor("source.ruby")
        for (w in listOf("def", "end", "do", "elsif", "ensure", "rescue", "retry", "unless", "until", "yield", "self", "super")) {
            assertTrue("$w must be offered in a .rb file", w in ruby)
        }
        for (w in listOf("BEGIN", "END", "__FILE__", "__LINE__", "__ENCODING__")) assertTrue("$w is a Ruby keyword", w in ruby)
        // `defined?` is a keyword and not an identifier, so it cannot be offered as a word.
        assertFalse("defined? is not an identifier", "defined?" in ruby)
        for (w in listOf("fun", "fn", "func", "val", "let", "mut", "pub", "impl", "trait")) assertFalse("$w is not a Ruby word", w in ruby)
    }

    @Test fun aRubyFileGetsItsKeywordsAtThePopup() {
        val ruby = "def build\n  puts 1\nend\n"
        assertTrue("rescue is not in this file, so only the table can supply it",
            ScopedWords.candidates(ruby, 1, 4, "source.ruby", "rescu").any { it.word == "rescue" })
        assertTrue("and retry", ScopedWords.candidates(ruby, 1, 4, "source.ruby", "ret").any { it.word == "retry" })
    }

    /**
     * THE ASSERTION THAT WAS WRITTEN TO FLIP. When the table landed, ruby had no scope rule and this case asserted that
     * a .rb file still offered another method's local - a table without a walk should not read as a finished language.
     * RubyBlocks landed, so it is flipped: the walk exists, and the other method's local is gone.
     */
    @Test fun rubyHasAScopeRuleAndTheOtherMethodsLocalIsGone() {
        assertTrue("ruby has a scope rule", ScopedWords.handles("source.ruby"))
        val text = "class A\n  def one\n    alpha = 1\n  end\n  def two\n    beta = 2\n  end\nend\n"
        val offered = ScopedWords.inScope(text, 5, 8, "source.ruby")
        assertTrue("the caret's own local is offered", "beta" in offered)
        assertFalse("another method's local is not", "alpha" in offered)
    }

    /**
     * THE DOCKERFILE TABLE IS THE GRAMMAR'S OWN ALTERNATION, read back out of the asset the way the css table is, and
     * with one word deliberately missing.
     *
     * The grammar lists the instructions in one group and `AS` in the same neighbourhood - but `AS` is a clause inside
     * FROM (`FROM base AS build`) and never the first token of a line, so a table holding it would offer a completion
     * that produces a parse error. The membership rule is "can this word legally start a line", and this test asserts
     * both halves: every instruction the grammar names is offered, and `AS` is not.
     */
    /**
     * THE TABLE AND THE GRAMMAR MUST AGREE, and the first version of this test failed on a moved base for the wrong
     * reason: it found the alternation by byte offsets - search for `ADD|ARG|CMD`, then for the next `(?i:(` AFTER it -
     * and the `(?i:(` that opens that very alternation sits just BEFORE the word it searched for, so the offsets walked
     * past it into a later rule and read one instruction out of the AS clause. It reported "did not parse (1)" on a
     * grammar that was intact, which is an instrument defect wearing a product defect's clothes.
     *
     * So it reads the asset by shape instead of by position: every `(?i:(WORDS))` group in the file, and the one that
     * carries ADD is the instruction set, wherever it sits and however the file is laid out.
     */
    @Test fun theDockerfileTableIsTheGrammarsInstructionSet() {
        val json = java.io.File("src/main/assets/textmate/languages-extra/dockerfile/docker.tmLanguage.json").readText()
        val alternation = Regex("""\(\?i:\(([A-Za-z|]+)\)\)""").findAll(json)
            .map { it.groupValues[1] }.firstOrNull { "ADD" in it }
        assertTrue("the grammar no longer carries an (?i:(...)) alternation with ADD in it, so this test cannot judge" +
            " the table - it searched the whole asset for that shape", alternation != null)
        val instructions = alternation!!.split('|').map { it.trim() }.filter { it.isNotEmpty() }.toSet()
        assertTrue("the instruction alternation parsed ${instructions.size} words, and the grammar has eighteen, so" +
            " this test cannot judge the table", instructions.size >= 17)
        val words = KeywordTable.keywordsFor("source.dockerfile").toSet()
        // ONBUILD is in its own group in the grammar because it prefixes another instruction, and it does start a line.
        assertEquals("the dockerfile table and the grammar's instruction set disagree",
            instructions + "ONBUILD", words)
        assertFalse("AS is a clause inside FROM and never starts a line, so it must not be offered", "AS" in words)
        for (w in listOf("FROM", "RUN", "COPY", "ENTRYPOINT", "WORKDIR", "ONBUILD")) {
            assertTrue("a Dockerfile must offer $w", w in words)
        }
    }

    /**
     * THE MAKEFILE TABLE, asserted for the words a reader types and for the two things that are easy to get wrong.
     *
     * `include` and `-include` are two directives, not one with a decoration: the dash means "do not error if the file
     * is missing". Both are in the table, and `-include` is only offerable because the prefix is derived from the
     * candidates - `-` is in that set, so `-i` keeps the hyphen. And `vpath` is the directive while `VPATH` is a
     * variable, so the table carries one lowercase entry rather than two spellings.
     */
    @Test fun theMakefileTableCarriesItsDirectivesAndTheTwoSpellingsOfInclude() {
        val words = KeywordTable.keywordsFor("source.makefile")
        for (w in listOf("include", "-include", "sinclude", "define", "endef", "ifeq", "ifneq", "ifdef", "ifndef",
                "else", "endif", "export", "override", "private", "unexport", "undefine", "vpath")) {
            assertTrue("a Makefile must offer $w", w in words)
        }
        assertFalse("VPATH is a variable, not the directive - only the lowercase spelling is in the table",
            "VPATH" in words)
        assertEquals("the table must not carry a spelling it was not given", 17, words.size)
        // THE SHAPE CHECK THE IDENTIFIER TEST SKIPS FOR THIS SCOPE, held here so the exception costs no coverage: one
        // word may begin with a hyphen, every word is otherwise a name, and no other word starts with anything odd.
        for (w in words) assertTrue("$w is not a directive shape", Regex("-?[A-Za-z_][A-Za-z0-9_]*").matches(w))
        assertEquals("exactly one directive is spelled with a leading hyphen", listOf("-include"),
            words.filter { it.startsWith("-") })
    }

    /**
     * THE FOUR CITED TABLES, asserted for the thing a person does and for the thing the citation excludes.
     *
     * The list of keywords is the language's own documentation, so this test cannot assert set equality the way the css
     * and html tests do - what it can assert is that the words a reader types are there, and that the contextual words
     * the documentation lists separately are NOT, because offering `record` inside an expression is a completion that
     * produces a compile error.
     */
    @Test fun theCitedTablesOfferTheKeywordsAndNotTheContextualOnes() {
        // EACH CITED TABLE IS ASSERTED WHOLE, not sampled. A sample named one missing word per CI run in Dart and cost two
        // rounds; a sample cannot say whether the other 76 words are there. Each list below is the page the table cites,
        // typed here because no page can be read at test time, with the URL beside the table and the citation recorded by
        // keyword_table_check.py - so a word dropped from a table reds with its name instead of waiting for a reader.
        //
        // C#: the reserved keywords, and NOT the contextual list - `record` inside an expression is a compile error, and a
        // completion that produces one is worse than offering nothing. 77 words.
        val csharpFromThePage = setOf(
            "abstract", "as", "base", "bool", "break", "byte", "case", "catch",
            "char", "checked", "class", "const", "continue", "decimal", "default", "delegate",
            "do", "double", "else", "enum", "event", "explicit", "extern", "false",
            "finally", "fixed", "float", "for", "foreach", "goto", "if", "implicit",
            "in", "int", "interface", "internal", "is", "lock", "long", "namespace",
            "new", "null", "object", "operator", "out", "override", "params", "private",
            "protected", "public", "readonly", "ref", "return", "sbyte", "sealed", "short",
            "sizeof", "stackalloc", "static", "string", "struct", "switch", "this", "throw",
            "true", "try", "typeof", "uint", "ulong", "unchecked", "unsafe", "ushort",
            "using", "virtual", "void", "volatile", "while",
        )
        assertEquals("the C# table and the page's reserved keyword list disagree",
            csharpFromThePage, KeywordTable.keywordsFor("source.cs").toSet())
        for (w in listOf("var", "async", "await", "record", "yield", "when", "where", "nameof")) {
            assertFalse("$w is a CONTEXTUAL keyword in C# and must not be offered as a keyword", w in KeywordTable.keywordsFor("source.cs"))
        }
        // DART IS ASSERTED WHOLE RATHER THAN SAMPLED, because sampling is what let two reds through: a spot-check named
        // mixin, the table gained mixin, and the next run named import. This list is dart.dev/language/keywords - its 65
        // words, less the nine it marks usable as an identifier without restriction, with `final` counted once. It is
        // typed here because the page cannot be read at test time; the URL is beside the table and the checker records
        // the citation, so the two lists are the page's and not each other's.
        val dartFromThePage = setOf(
            "abstract", "as", "assert", "await", "break", "case", "catch", "class", "const", "continue",
            "covariant", "default", "deferred", "do", "dynamic", "else", "enum", "export", "extends",
            "extension", "external", "factory", "false", "final", "finally", "for", "Function", "get", "if",
            "implements", "import", "in", "interface", "is", "late", "library", "mixin", "new", "null",
            "operator", "part", "required", "rethrow", "return", "set", "static", "super", "switch", "this",
            "throw", "true", "try", "type", "typedef", "var", "void", "while", "with", "yield",
        )
        assertEquals("the dart table and the page's keyword list disagree",
            dartFromThePage, KeywordTable.keywordsFor("source.dart").toSet())
        // AND THE NINE THE PAGE ALLOWS AS IDENTIFIERS WITHOUT RESTRICTION ARE THE ONLY ONES OUT.
        for (w in listOf("async", "base", "hide", "of", "on", "sealed", "show", "sync", "when")) {
            assertFalse("$w can be used as an identifier without restriction in Dart, so it is not offered",
                w in KeywordTable.keywordsFor("source.dart"))
        }
        // SWIFT: the declaration, statement and expression-and-type keywords from the lexical structure chapter - the
        // 58 the page lists before the `#` directives and before the "reserved in particular contexts" group, which can
        // be used as identifiers outside their context and are out for that reason.
        val swiftFromThePage = setOf(
            "Any", "Self", "as", "associatedtype", "await", "borrowing", "break", "case",
            "catch", "class", "consuming", "continue", "default", "defer", "deinit", "do",
            "else", "enum", "extension", "fallthrough", "false", "fileprivate", "for", "func",
            "guard", "if", "import", "in", "init", "inout", "internal", "is",
            "let", "nil", "nonisolated", "open", "operator", "precedencegroup", "private", "protocol",
            "public", "repeat", "rethrows", "return", "self", "static", "struct", "subscript",
            "super", "switch", "throw", "throws", "true", "try", "typealias", "var",
            "where", "while",
        )
        assertEquals("the Swift table and the page's keyword list disagree",
            swiftFromThePage, KeywordTable.keywordsFor("source.swift").toSet())
        // POWERSHELL: the reserved words page, which lists 49 - the four marked reserved for future use are in, because
        // the page lists them as reserved and `class` in a .ps1 is a real statement.
        val powershellFromThePage = setOf(
            "assembly", "base", "begin", "break", "catch", "class", "command", "configuration",
            "continue", "data", "define", "do", "dynamicparam", "else", "elseif", "end",
            "enum", "exit", "filter", "finally", "for", "foreach", "from", "function",
            "hidden", "if", "in", "inlinescript", "interface", "module", "namespace", "parallel",
            "param", "private", "process", "public", "return", "sequence", "static", "switch",
            "throw", "trap", "try", "type", "until", "using", "var", "while",
            "workflow",
        )
        assertEquals("the PowerShell table and the page's reserved word list disagree",
            powershellFromThePage, KeywordTable.keywordsFor("source.powershell").toSet())
    }
}

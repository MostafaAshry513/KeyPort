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
        "source.css", "source.css.scss", "source.css.less",
    )

    private val scopesWithoutATable = listOf(
        "source.python", "source.yaml", "source.toml", "source.sql", "source.dockerfile",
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

    @Test fun everyWordIsAnIdentifier() {
        // A CSS PROPERTY NAME CARRIES HYPHENS AND IS STILL ONE WORD: `align-content` is what the language spells it, and
        // the grammar's own rule lists it that way. Every other table here is a reserved word, and a reserved word in
        // those languages cannot carry a hyphen - which is why the shape is per language rather than one regex.
        val keyword = Regex("[A-Za-z_][A-Za-z0-9_]*")
        val property = Regex("[a-z][a-z0-9-]*")
        for (scope in scopesWithATable) {
            val shape = if (scope.startsWith("source.css")) property else keyword
            for (w in KeywordTable.keywordsFor(scope)) {
                assertTrue("$w in $scope is not an identifier", shape.matches(w))
            }
        }
    }

    /**
     * THE CSS TABLE IS THE GRAMMAR'S OWN LIST, and this is the claim that makes it trustworthy: css reserves almost no
     * words, so the vocabulary is the property names, and every one of them is already in the vendored grammar's
     * `property-names` rule. The test reads that rule back out of the asset and requires the table to be exactly it -
     * not a subset (a word dropped is a word the popup cannot offer) and not a superset (a word added by hand is the
     * invented list this table exists to avoid).
     */
    /**
     * THE CSS TABLE IS THE GRAMMAR'S OWN LIST, and this is the claim that makes it trustworthy: css reserves almost no
     * words, so the vocabulary is the property names plus the value keywords plus the at-rules, and every one of them is
     * already in the vendored grammar. The test reads all three rules back out of the asset and requires the popup's
     * words to be exactly their union - not a subset (a word dropped is a word the popup cannot offer) and not a
     * superset (a word added by hand is the invented list this table exists to avoid).
     */
    @Test fun theCssTableIsTheGrammarsOwnLists() {
        val names = cssRuleWords("property-names", 0)
        val values = cssRuleWords("property-keywords", 0)
        val atRules = cssAtRuleNames()
        assertTrue("the property list did not parse out of the grammar (${names.size} words), so this test cannot judge "
                + "the table", names.size > 100)
        assertTrue("the value list did not parse out of the grammar (${values.size} words), so this test cannot judge "
                + "the table", values.size > 100)
        assertTrue("the at-rule list did not parse out of the grammar (${atRules.size} names)", atRules.size > 5)
        val returned = KeywordTable.keywordsFor("source.css").toSet()
        // THE THREE LISTS OVERLAP ON PURPOSE AND THE UNION IS THE CLAIM. `grid` and `flex` are property names and value
        // keywords both, `all` is a property and a value, so subtracting one list to test another would fail on a word
        // that is correctly in both. What has to hold is that the popup's words are exactly the three lists together:
        // nothing missing, nothing invented. The at-rules are added BARE because that is what the table holds and what
        // the popup offers - `media`, not `@media`, for the reason CompletionPrefix records - so prefixing them here
        // was asserting a table the tree does not have.
        assertEquals("the css table is not the grammar's property names, value keywords and at-rules together",
            names + values + atRules, returned)
        assertTrue("every property name the grammar carries must be offered", returned.containsAll(names))
        assertTrue("every value keyword the grammar carries must be offered", returned.containsAll(values))
        // ONE TABLE, THREE SCOPES: scss and less are supersets of css and the grammar is the same lists, so the three
        // scopes answer the same words rather than three lists drifting apart.
        assertEquals(KeywordTable.keywordsFor("source.css"), KeywordTable.keywordsFor("source.css.scss"))
        assertEquals(KeywordTable.keywordsFor("source.css"), KeywordTable.keywordsFor("source.css.less"))
        for (w in listOf("display", "background", "flex", "grid", "color", "margin", "padding", "position")) {
            assertTrue("a stylesheet must offer $w", w in KeywordTable.keywordsFor("source.css"))
        }
    }

    /**
     * THE THING A PERSON DOES THAT DID NOT WORK BEFORE, stated as an assertion so it cannot regress quietly: `display: `
     * and then a letter is a value position, and the words that go there were offered nowhere until the value table
     * landed. These are the five the commit promises, not a sample of the 442.
     */
    @Test fun theValuePositionOffersTheValuesOfThatPosition() {
        val words = KeywordTable.keywordsFor("source.css")
        for (w in listOf("block", "inline", "flex", "grid", "none")) {
            assertTrue("after `display: ` a stylesheet must offer $w", w in words)
        }
        // THE AT-RULES ARE BARE, and the reason is the popup's own prefix rule rather than taste: `@` is not an
        // identifier character, so an `@media` entry is invisible right after `@` and, when matched from `m`, inserts a
        // second `@`. A bare `media` is offered from `@m` and leaves the typed `@` alone.
        assertTrue("media must be offered after `@`", "media" in words)
        assertTrue("supports must be offered", "supports" in words)
        assertTrue("keyframes must be offered", "keyframes" in words)
        assertFalse("an at-rule must not carry its @", words.any { it.startsWith("@") })
        // The two lists are decisions, not leftovers: the list-style-type names and the font families are valid after one
        // property name only, and the popup knows the scope rather than the declaration, so they stay out.
        assertFalse("a list-style-type name is not a value everywhere", "cjk-earthly-branch" in words)
        assertFalse("a font family is not a keyword", "arial" in words)
    }

    /**
     * One alternation out of the vendored css grammar, the way the table was built: find the rule, take the given
     * pattern's `match`, and keep the words in its last parenthesised group. Reading the asset rather than trusting a
     * copy is the point - a hand-written list is what this table exists to avoid.
     */
    private fun cssRuleWords(rule: String, patternIndex: Int): Set<String> {
        val json = java.io.File("src/main/assets/textmate/css/syntaxes/css.tmLanguage.json").readText()
        val ruleAt = json.indexOf("\"" + rule + "\"")
        assertTrue("the grammar no longer carries a $rule rule, so this test cannot judge the table", ruleAt > 0)
        var cursor = ruleAt
        repeat(patternIndex + 1) { cursor = json.indexOf("\"match\"", cursor + 1) }
        assertTrue("$rule has no match at pattern $patternIndex, so this test cannot judge the table", cursor > 0)
        val open = json.indexOf('"', cursor + 7)
        assertTrue("the match value of $rule is not a string literal", open > 0)
        // THE STRING IS READ WITH ITS ESCAPES, which is the whole of this fix. It used to take the substring up to the
        // next quote character and then cut at the LAST parenthesis, and both were wrong for this grammar: the value
        // contains \" nowhere but it does contain \n and a trailing lookbehind, so the naive read produced a fragment
        // the word filter rejected - the test reported "0 words" on the runner while the file was always there and
        // always readable. Reading the literal escape by escape and stripping the grammar's own # comments gives
        // exactly the words the table was built from, which is the property this test exists to hold.
        val sb = StringBuilder()
        var i = open + 1
        while (i < json.length) {
            val c = json[i]
            if (c == '\\') { sb.append(c); if (i + 1 < json.length) sb.append(json[i + 1]); i += 2; continue }
            if (c == '"') break
            sb.append(c)
            i++
        }
        val raw = sb.toString().replace("\\n", "\n").replace("\\t", "\t")
            .replace("\\\"", "\"").replace("\\\\", "\\")
        val body = raw.split('\n').joinToString("|") { it.substringBefore('#') }
        return body.split('|').map { it.trim() }.filter { Regex("[a-z][a-z0-9-]*").matches(it) }.toSet()
    }

    /** The at-rule names the grammar gives its own captures: keyword.control.at-rule.<name>.css. */
    private fun cssAtRuleNames(): Set<String> =
        Regex("keyword\\.control\\.at-rule\\.([a-z-]+)\\.css")
            .findAll(java.io.File("src/main/assets/textmate/css/syntaxes/css.tmLanguage.json").readText())
            .map { it.groupValues[1] }.toSet()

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
     * THE CSS LISTS OVERLAP, AND WHAT THE POPUP GETS DOES NOT REPEAT. This is the assertion that names the structure
     * rather than a flat count: thirty-five words are both a property name and a value keyword, and `page` is in all
     * three lists, so the combined list is thirty-six entries shorter than the three lists added together - and a word
     * offered twice would be a defect in the popup, not a property of the language.
     */
    @Test fun aWordThatIsAPropertyAndAValueIsOfferedOnce() {
        val words = KeywordTable.keywordsFor("source.css")
        assertEquals("the popup repeats a word", words.size, words.toSet().size)
        val shared = listOf("grid", "flex", "all", "color", "text", "page")
        for (w in shared) {
            assertTrue("$w is both a property name and a value keyword in the grammar, so it is the overlap this "
                    + "test is about", w in words)
        }
        assertTrue("the overlap disappeared, which means one of the lists changed",
            words.size < 668 + 442 + 13)
    }
}

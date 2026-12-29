package app.keyport.ide

/**
 * The words a language reserves, offered next to the buffer's own words.
 *
 * WHY THIS EXISTS. Completion in the languages with no language server is the words in the file. That means a keyword
 * is only ever offered if the user already typed it somewhere in that file: in a 35-line Java class, `switch`,
 * `synchronized` and `throw` were not in the popup at all, and in a shell script `local` was there only because one
 * function happened to use it. A keyword is not something the file teaches; it is a fixed part of the language.
 *
 * WHERE THE LIST COMES FROM. The highlighting grammar in app/src/main/assets/textmate/ carries the keywords for every
 * language it covers, split across the keyword, storage and constant scopes - java's grammar even lists the full
 * reserved set in one alternation. tools/qa/keyword_table_check.py re-reads those grammars and reports, per language,
 * which of these words the grammar contains and which it does not, so a word here is never invented silently and a
 * grammar that has moved shows up as a diff.
 *
 * WHICH PATHS READ THIS, and which do not, because the table's reach is narrower than "every file of that language".
 * It is read by ScopedWords.candidates, which is called only from SnippetLanguage, which the editor installs only when
 * CompletionPath.wraps says so - that is, in a file with no language server. A file with a server takes
 * RemoteCompletionLanguage (ts, tsx, js, jsx, go and kotlin over ssh) or PythonLanguage (python anywhere), and neither
 * of those consults this table or the scoped word list: the server's list wins outright and nothing is merged into it.
 * So a kotlin file gets its keywords on the phone and does not get them over ssh, and no test in this repo would show
 * that, because both paths are correct on their own. Merging the two was considered and rejected: a server that answers
 * keywords in statement position makes this table redundant rather than missing, and a merge would mostly duplicate
 * rows and add an ordering question nobody has asked.
 *
 * WHAT IS DELIBERATELY ABSENT. python has its own completion path (jedi, then PythonLanguage), so a table here would
 * never be read. yaml, toml, sql and dockerfile grammars carry no keyword scope at all, and their real words are
 * builtins and clause names rather than reserved identifiers, so they get no table rather than a guessed one.
 */
object KeywordTable {

    /** Java 17 reserved words plus the literals and the contextual ones the grammar highlights. */
    private val JAVA = listOf(
        "abstract", "assert", "boolean", "break", "byte", "case", "catch", "char", "class", "const", "continue",
        "default", "do", "double", "else", "enum", "extends", "final", "finally", "float", "for", "goto", "if",
        "implements", "import", "instanceof", "int", "interface", "long", "native", "new", "package", "permits",
        "private", "protected", "public", "record", "return", "sealed", "short", "static", "strictfp", "super",
        "switch", "synchronized", "this", "throw", "throws", "transient", "try", "var", "void", "volatile", "while",
        "yield", "true", "false", "null",
        // module-info.java: the module directives are reserved words in the grammar too.
        "exports", "module", "opens", "provides", "requires", "to", "transitive", "uses", "with",
    )

    /** Kotlin hard keywords, soft keywords and the modifier words the grammar highlights. */
    private val KOTLIN = listOf(
        "abstract", "actual", "annotation", "as", "break", "by", "catch", "class", "companion", "const", "constructor",
        "continue", "crossinline", "data", "do", "else", "enum", "expect", "external", "false", "field", "final",
        "finally", "for", "fun", "get", "if", "import", "in", "infix", "init", "inline", "inner", "interface",
        "internal", "is", "lateinit", "noinline", "null", "object", "open", "operator", "out", "override", "package",
        "param", "private", "protected", "public", "reified", "return", "sealed", "set", "super", "suspend", "tailrec",
        "this", "throw", "true", "try", "typealias", "typeof", "val", "value", "var", "vararg", "when", "where",
        "while", "yield",
    )

    /** ECMAScript keywords and the reserved words the JavaScript grammar highlights. */
    private val JAVASCRIPT = listOf(
        "as", "async", "await", "break", "case", "catch", "class", "const", "continue", "debugger", "default",
        "delete", "do", "else", "export", "extends", "false", "finally", "for", "from", "function", "get", "if",
        "import", "in", "instanceof", "let", "new", "null", "of", "package", "return", "set", "static", "super",
        "switch",
        "this", "throw", "true", "try", "typeof", "var", "void", "while", "with", "yield",
    )

    /**
     * TypeScript is JavaScript plus the type words, and the two tables differ exactly there: everything in the
     * JavaScript list is a TypeScript word too, and the additions are the ones a reader types in a .ts file and could
     * not be offered before - interface, enum, type, namespace, keyof, satisfies, readonly. Type-only names (string,
     * number, never, unknown) are included on purpose: in an annotation they are keywords, and a popup that omits them
     * makes a reader type `str` and take the identifier that is not the type.
     */
    private val TYPESCRIPT = JAVASCRIPT + listOf(
        "abstract", "accessor", "any", "asserts", "bigint", "boolean", "constructor", "declare", "enum", "implements",
        "infer", "interface", "is", "keyof", "module", "namespace", "never", "number", "object", "out", "override",
        "private", "protected", "public", "readonly", "satisfies", "string", "symbol", "type", "undefined", "unique",
        "unknown",
    )

    /**
     * POSIX sh and bash reserved words plus the declaration builtins the shell grammar scopes as keywords. No java or
     * kotlin word can reach a shell file: a shell user who is offered `static` will try it, and it is not there.
     */
    private val SHELL = listOf(
        "if", "then", "else", "elif", "fi", "for", "while", "until", "do", "done", "case", "esac", "in", "function",
        "select", "time", "return", "break", "continue", "local", "export", "readonly", "declare", "typeset",
        "true", "false",
    )

    /**
     * Lua's reserved words, from the grammar vendored with the language. The grammar's keyword scopes also carry
     * EmmyLua's annotation words (`async`, `nodiscard`) and the stdlib's global names (`stdin`, `maxinteger`), which
     * are not keywords and are left out on purpose: they are values, and a popup that offers `maxinteger` where a
     * reader wanted `local` is noise.
     */
    private val LUA = listOf(
        "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if", "in", "local",
        "nil", "not", "or", "repeat", "return", "then", "true", "until", "while",
    )

    private val GO = listOf(
        "break", "case", "chan", "const", "continue", "default", "defer", "else", "fallthrough", "for", "func", "go",
        "goto", "if", "import", "interface", "map", "package", "range", "return", "select", "struct", "switch", "type",
        "var", "nil", "true", "false", "iota",
    )

    private val RUST = listOf(
        "as", "async", "await", "box", "break", "const", "continue", "crate", "dyn", "else", "enum", "extern",
        "false", "fn", "for", "if", "impl", "in", "let", "loop", "match", "mod", "move", "mut", "pub", "ref",
        "return", "self", "static", "struct", "super", "trait", "true", "type", "union", "unsafe", "use", "where",
        "while", "yield",
    )

    /**
     * PHP's keywords, from the manual's own list of keywords (php.net/manual/en/reserved.keywords.php, fetched
     * 2026-12-29). PHP keywords are case-insensitive and the popup's match is too, so the table is lowercase.
     *
     * `yield from` is a phrase rather than a word, so only `yield` is here. The compile-time constants at the end are
     * not keywords in the manual's table - they are magic constants - but they cannot be redeclared and a person typing
     * `__CL` wants `__CLASS__`, which is the same argument the language's own reserved words are here on.
     */
    private val PHP = listOf(
        "__halt_compiler", "abstract", "and", "array", "as", "break", "callable", "case", "catch", "class", "clone",
        "const", "continue", "declare", "default", "die", "do", "echo", "else", "elseif", "empty", "enddeclare",
        "endfor", "endforeach", "endif", "endswitch", "endwhile", "eval", "exit", "extends", "final", "finally", "fn",
        "for", "foreach", "function", "global", "goto", "if", "implements", "include", "include_once", "instanceof",
        "insteadof", "interface", "isset", "list", "match", "namespace", "new", "or", "print", "private", "protected",
        "public", "readonly", "require", "require_once", "return", "static", "switch", "throw", "trait", "try",
        "unset", "use", "var", "while", "xor", "yield",
        // The manual's second list, the other reserved words (reserved.other-reserved-words.php, fetched 2026-12-29):
        // words that cannot name a class, interface, trait or enum. They are the type names a person writes in a
        // signature, which is where the popup is read, so they belong here beside the keywords. `array` and `callable`
        // are on both of the manual's lists and appear once, above.
        "bool", "false", "float", "int", "iterable", "mixed", "never", "null", "object", "parent",
        "self", "string", "true", "void",
        // the magic constants, which are the language's own names rather than a library's
        "__CLASS__", "__DIR__", "__FILE__", "__FUNCTION__", "__LINE__", "__METHOD__", "__NAMESPACE__", "__PROPERTY__",
        "__TRAIT__",
    )

    /**
     * Groovy's reserved keywords, from the language documentation's own table (groovy-lang.org/syntax.html, "2.
     * Keywords", fetched 2026-12-29).
     *
     * `const`, `goto`, `strictfp` and `threadsafe` are reserved but unused, and the documentation says so; they are kept
     * because Groovy rejects them as names, which is exactly what "reserved" means for a popup that offers identifiers.
     */
    private val GROOVY = listOf(
        "abstract", "assert", "break", "case", "catch", "class", "const", "continue", "def", "default", "do", "else",
        "enum", "extends", "final", "finally", "for", "goto", "if", "implements", "import", "instanceof", "interface",
        "native", "new", "null", "package", "private", "protected", "public", "return", "static",
        "strictfp", "super", "switch", "synchronized", "this", "threadsafe", "throw", "throws", "transient", "try",
        "while",
        // The keyword table above is the documentation's, and the documentation lists literals separately. `true` and
        // `false` are still words Groovy will not let you use as a name, and the java and lua tables carry theirs, so
        // leaving them out here would make Groovy the one language whose popup does not finish `tru`.
        "false", "true",
    )

    /**
     * Ruby's keywords, from the language documentation's own list (docs.ruby-lang.org/en/master/syntax/keywords_rdoc.html,
     * fetched 2026-12-29). `defined?` is the one word on that list left out: it is not an identifier, so a popup row that
     * inserts it as a word would insert something the language does not accept as a name - the same call as groovy's
     * `non-sealed`.
     *
     * RUBY HAS NO SCOPE RULE YET, so this table is one half of closing the language: the popup in a .rb file still
     * offers the whole buffer, and its blocks are `end`-delimited rather than braces, so the rule is a block walk like
     * Lua's and comes as its own patch rather than being guessed here.
     */
    private val RUBY = listOf(
        "__ENCODING__", "__FILE__", "__LINE__", "BEGIN", "END", "alias", "and", "begin", "break", "case", "class",
        "def", "do", "else", "elsif", "end", "ensure", "false", "for", "if", "in", "module", "next", "nil", "not",
        "or", "redo", "rescue", "retry", "return", "self", "super", "then", "true", "undef", "unless", "until", "when",
        "while", "yield",
    )

    /** C11 keywords, the sizeof operator and the three constants the grammar highlights. */
    private val C = listOf(
        "auto", "break", "case", "char", "const", "continue", "default", "do", "double", "else", "enum", "extern",
        "float", "for", "goto", "if", "inline", "int", "long", "register", "restrict", "return", "short", "signed",
        "sizeof", "static", "struct", "switch", "typedef", "union", "unsigned", "void", "volatile", "while",
        "_Pragma",
        "_Bool", "_Complex", "_Imaginary", "NULL", "true", "false",
    )

    /** C++ adds the class, template and cast words to the C set. */
    private val CPP = (C - listOf("_Bool", "_Complex", "_Imaginary")) + listOf(
        "alignas", "alignof", "and", "bool", "catch", "class", "const_cast", "constexpr", "decltype", "delete",
        "dynamic_cast", "explicit", "export", "friend", "mutable", "namespace", "new", "noexcept", "not", "nullptr",
        "operator", "or", "private", "protected", "public", "reinterpret_cast", "static_assert", "static_cast",
        "template", "this", "throw", "try", "typename", "using", "virtual", "wchar_t", "xor",
    )

    /**
     * DOCKERFILE'S INSTRUCTIONS, FROM THE GRAMMAR'S OWN ALTERNATION.
     *
     * A Dockerfile's whole vocabulary is its instruction set, and the grammar spells it out in one alternation:
     * `(?i:(ADD|ARG|CMD|COPY|ENTRYPOINT|ENV|EXPOSE|FROM|HEALTHCHECK|LABEL|MAINTAINER|RUN|SHELL|STOPSIGNAL|USER|VOLUME|
     * WORKDIR))`, with `ONBUILD` in its own group because it prefixes another instruction. So this is the css and html
     * shape - the table equals a list the grammar carries, and the test reads it back out of the asset.
     *
     * WHAT IS NOT HERE, and the rule is membership: can the word legally be the FIRST token of a line. `AS` is in that
     * same alternation and is NOT an instruction - it is a clause inside FROM (`FROM base AS build`) and never starts a
     * line - so a table holding it would offer a completion that produces a parse error. That is the one word the
     * grammar lists and this table does not, and the test asserts its absence rather than leaving it to a comment.
     *
     * CASE: the grammar matches case-insensitively (`(?i:`) and the convention is uppercase, so the table carries the
     * uppercase spelling a reader types. The popup's matcher compares lowercase characters, so `fro` finds `FROM`
     * without a second entry.
     */
    private val DOCKERFILE = listOf(
        "ADD", "ARG", "CMD", "COPY", "ENTRYPOINT", "ENV",
        "EXPOSE", "FROM", "HEALTHCHECK", "LABEL", "MAINTAINER", "ONBUILD",
        "RUN", "SHELL", "STOPSIGNAL", "USER", "VOLUME", "WORKDIR",
    )

    /**
     * MAKE'S DIRECTIVES, FROM THE GRAMMAR'S `directives` RULE.
     *
     * A Makefile is coloured and outlined in this tree and its popup offered nothing, so `incl` or `ifn` gave a reader
     * no word at all. The grammar anchors every directive on the start of a line and names them in its `directives` rule,
     * so this is a grammar-derived table like css and dockerfile: define, export, ifdef, ifeq, ifndef, ifneq, override,
     * private, undefine, unexport and vpath come straight out of its alternations, and include, sinclude, else, endif
     * and endef out of the same rule's own patterns.
     *
     * THREE SPELLINGS OF include, AND THE DASH IS NOT DECORATION: `include` errors when the file is missing,
     * `-include` and `sinclude` do not. They are three entries because they are three directives, and `-include` can be
     * offered at all only because the prefix is derived from the candidates - `-` is in that set, so `-i` keeps the
     * hyphen and matches it. That is the rule CompletionPrefix records, doing the job it was written for.
     *
     * THE MEMBERSHIP RULE HERE IS NOT THE DOCKERFILE ONE, and saying which rule was used matters: a Dockerfile
     * instruction has to start a line, while `else`, `endif` and `endef` are only legal INSIDE a conditional or a define
     * block. They are in the table anyway, because a reader who types `end` in a Makefile is asking for `endif` and
     * `endef`, and the popup does not know which block the caret is in - so the rule used here is "a word that opens or
     * closes a directive the grammar names", not "a word that can start any line".
     *
     * `vpath` IS THE DIRECTIVE AND `VPATH` IS A VARIABLE: one entry, lowercase, and the case-insensitive matcher matching
     * the typed `VP` against it is a match on that one entry rather than a second spelling in the list.
     */
    private val MAKEFILE = listOf(
        "-include", "define", "else", "endef", "endif", "export",
        "ifeq", "ifdef", "ifndef", "ifneq", "include", "override",
        "private", "sinclude", "undefine", "unexport", "vpath",
    )

    /**
     * THE FOUR LANGUAGES WHOSE GRAMMAR DOES NOT ENUMERATE THEIR KEYWORDS, SO THE LANGUAGE'S OWN DOCUMENTATION DOES.
     *
     * For css and html the table is the grammar's own list and the test asserts set equality with it. That route is
     * closed here: reading the keyword- and storage-scoped patterns of these four grammars yields 43 words for C#, 33
     * for Dart, 9 for Swift and 2 for PowerShell, because most of their keywords are single words inside
     * lookahead-guarded patterns, live inside begin/end blocks named with a meta scope, or are cmdlet verbs under
     * support.function rather than keywords. A table built from those would be a hand-written list wearing the
     * grammar's name, and for Swift and PowerShell it would be missing most of the language.
     *
     * SO EACH LIST IS CITED, the way the sql table was, and the URL is beside it. What that buys is a list that cannot
     * be invented; what it does not buy is the grammar as the authority, and the checker says so where it judges.
     *
     * MIXIN IS IN, AND IT IS THE ONE WORD THIS TABLE GOT WRONG FIRST: Dart's page lists it among the words usable as
     * identifiers in some positions, but `mixin M {}` is a declaration a reader types from scratch, so leaving it out
     * meant the popup could not start one. The test asserted it and the table did not have it - the test was right.
     *
     * WHAT IS LEFT OUT ON PURPOSE, and the pattern is the same in all four: words that are only keywords in position.
     * C# documents its contextual keywords separately - var, async, await, record, yield, when, where, nameof and
     * thirty more - and offering `record` inside an expression is a completion that produces a compile error, which is
     * worse than offering nothing. Dart's page is handled by its own rule, stated over that table: the nine words it
     * marks usable as an identifier WITHOUT RESTRICTION stay out and everything else it lists is in. PowerShell's page
     * marks four as reserved for future use and those stay in, because the page lists them as reserved and a reader who
     * types `class` in a .ps1 gets a real statement.
     */
    /** https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/keywords/ - the reserved keywords table, four tables of them, and not the contextual list. 77 words. */
    private val CSHARP = listOf(
        "abstract", "as", "base", "bool", "break", "byte",
        "case", "catch", "char", "checked", "class", "const",
        "continue", "decimal", "default", "delegate", "do", "double",
        "else", "enum", "event", "explicit", "extern", "false",
        "finally", "fixed", "float", "for", "foreach", "goto",
        "if", "implicit", "in", "int", "interface", "internal",
        "is", "lock", "long", "namespace", "new", "null",
        "object", "operator", "out", "override", "params", "private",
        "protected", "public", "readonly", "ref", "return", "sbyte",
        "sealed", "short", "sizeof", "stackalloc", "static", "string",
        "struct", "switch", "this", "throw", "true", "try",
        "typeof", "uint", "ulong", "unchecked", "unsafe", "ushort",
        "using", "virtual", "void", "volatile", "while",
    )

    /**
     * DART'S KEYWORDS, THE WHOLE TABLE RATHER THAN THE RESERVED HALF.
     *
     * The first version carried 32 reserved words and called the rest contextual, so a .dart file could not offer
     * `import`, `export`, `library`, `part`, `typedef`, `factory`, `get`, `set`, `static`, `final`, `late`, `required`,
     * `abstract`, `implements`, `interface`, `extension`, `operator`, `external`, `deferred`, `covariant`, `dynamic` or
     * `Function` - and `import` is the first word of most Dart files. Two CI reds in a row named one missing word each
     * (mixin, then import), which is what a table typed by hand against a page looks like when a column of that page was
     * not read.
     *
     * THE RULE IS THE PAGE'S OWN MARKERS, not my judgement. dart.dev/language/keywords lists 65 words and marks nine as
     * usable as an identifier WITHOUT RESTRICTION - async, base, hide, of, on, sealed, show, sync, when - and those nine
     * stay out, because a reader is far more likely to type one as a name than as a keyword. Everything else is in,
     * including the words the page marks as usable-as-an-identifier-in-some-contexts: `import`, `final` and `late` are
     * words a reader types at the start of a line, and a popup that withholds them cannot start the statement.
     *
     * 59 words: the page's 65, less those nine, with `final (var)` and `final (class)` being one word.
     * https://dart.dev/language/keywords
     */
    private val DART = listOf(
        "abstract", "as", "assert", "await", "break", "case",
        "catch", "class", "const", "continue", "covariant", "default",
        "deferred", "do", "dynamic", "else", "enum", "export",
        "extends", "extension", "external", "factory", "false", "final",
        "finally", "for", "Function", "get", "if", "implements",
        "import", "in", "interface", "is", "late", "library",
        "mixin", "new", "null", "operator", "part", "required",
        "rethrow", "return", "set", "static", "super", "switch",
        "this", "throw", "true", "try", "type", "typedef",
        "var", "void", "while", "with", "yield",
    )

    /** https://docs.swift.org/swift-book/documentation/the-swift-programming-language/lexicalstructure/ - the four "Keywords used in" lists. 58 words, case as the page writes them. */
    private val SWIFT = listOf(
        "Any", "Self", "as", "associatedtype", "await", "borrowing",
        "break", "case", "catch", "class", "consuming", "continue",
        "default", "defer", "deinit", "do", "else", "enum",
        "extension", "fallthrough", "false", "fileprivate", "for", "func",
        "guard", "if", "import", "in", "init", "inout",
        "internal", "is", "let", "nil", "nonisolated", "open",
        "operator", "precedencegroup", "private", "protocol", "public", "repeat",
        "rethrows", "return", "self", "static", "struct", "subscript",
        "super", "switch", "throw", "throws", "true", "try",
        "typealias", "var", "where", "while",
    )

    /** https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_reserved_words - the reserved words, the four marked "for future use" included. 49 words. */
    private val POWERSHELL = listOf(
        "assembly", "base", "begin", "break", "catch", "class",
        "command", "configuration", "continue", "data", "define", "do",
        "dynamicparam", "else", "elseif", "end", "enum", "exit",
        "filter", "finally", "for", "foreach", "from", "function",
        "hidden", "if", "in", "inlinescript", "interface", "module",
        "namespace", "parallel", "param", "private", "process", "public",
        "return", "sequence", "static", "switch", "throw", "trap",
        "try", "type", "until", "using", "var", "while",
        "workflow",
    )

    /** Every scope this table answers for, so a caller - or a test - can walk the table instead of trusting it. */
    fun scopes(): Set<String> = setOf(
        "source.java", "source.kotlin", "source.js", "source.js.jsx", "source.ts", "source.tsx", "source.shell",
        "source.go", "source.rust", "source.c", "source.cpp", "source.lua",
        // A DOCKERFILE IS THE ONE LANGUAGE WHOSE ENTIRE VOCABULARY IS ITS INSTRUCTION SET: see the table below.
        "source.dockerfile",
        "source.makefile",
        // THE FOUR TABLES THAT ARE CITED RATHER THAN READ OUT OF A GRAMMAR, listed here because this set is what a
        // caller - or a test - walks instead of trusting keywordsFor. A table that answers a scope this set does not
        // name is a table no walk can see, which is the shape of defect this file keeps meeting.
        "source.cs", "source.dart", "source.swift", "source.powershell",
        // AND THREE THAT WERE ALREADY ANSWERED AND NEVER WALKED. groovy, php and ruby have had tables since their
        // grammars landed, and this set did not name them - so every walk that reads scopes() instead of trusting
        // keywordsFor was blind to three of the tables in the file. Found while adding the four above, which is the only
        // reason it was looked for at all.
        "source.groovy", "source.php", "source.ruby",
    )

    /**
     * The keywords for a scope, or empty when the language has no table. Empty is the honest answer for yaml, toml,
     * sql, python and every language without a rule: a guessed list is worse than the buffer's words.
     */
    fun keywordsFor(scope: String?): List<String> = when (scope) {
        "source.java" -> JAVA
        "source.kotlin" -> KOTLIN
        "source.js" -> JAVASCRIPT
        "source.ts" -> TYPESCRIPT
        "source.tsx" -> TYPESCRIPT
        "source.js.jsx" -> JAVASCRIPT
        "source.shell" -> SHELL
        "source.go" -> GO
        "source.lua" -> LUA
        "source.dockerfile" -> DOCKERFILE
        "source.makefile" -> MAKEFILE
        "source.cs" -> CSHARP
        "source.dart" -> DART
        "source.swift" -> SWIFT
        "source.powershell" -> POWERSHELL
        "source.rust" -> RUST
        "source.c" -> C
        "source.cpp" -> CPP
        "source.php" -> PHP
        "source.groovy" -> GROOVY
        "source.ruby" -> RUBY
        else -> emptyList()
    }
}

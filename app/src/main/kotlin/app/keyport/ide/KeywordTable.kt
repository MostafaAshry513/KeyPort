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
     * CSS's PROPERTY NAMES, AND THEY COME FROM THE GRAMMAR RATHER THAN FROM A LIST I WROTE. CSS reserves almost no words:
     * the vocabulary a reader types is the property names, and the vendored grammar already carries every one of them in
     * its `property-names` rule (css/syntaxes/css.tmLanguage.json, the `support.type.property-name.css` alternation).
     * tools/qa/keyword_table_check.py reads that rule back and reports any word here the grammar does not carry, which is
     * the same discipline the php, groovy and ruby tables follow - a word here is never invented silently.
     *
     * WHY CSS NEEDED IT AT ALL. Every other code language in the tree had a table and css, scss and less had none: the
     * popup in a stylesheet was the words already in the file plus six block snippets (rule, flex, grid), so `backg` or
     * `disp` offered nothing at all - the exact state php and groovy were in before their tables landed.
     *
     * WHAT IT DOES NOT CARRY. This list is the property names and nothing else; the value keywords and the at-rules are
     * in CSS_VALUES and CSS_AT_RULES below, added to the same scopes rather than mixed in here, so the claim that this
     * list equals the grammar's property-names rule stays exactly true and testable.
     *
     * ONE ODDITY IS KEPT RATHER THAN PRUNED. The grammar's alternation ends `...|word|wrap`, so it lists `wrap` as a
     * property of its own - a quirk of that file, since the property is `word-wrap`. It stays because the test asserts
     * SET EQUALITY with the grammar's list, and a table pruned by hand is the invented list the test exists to catch;
     * `wrap` is also a word a reader types in a stylesheet, so the cost of keeping it is nothing.
     */
    private val CSS = listOf(
        "accent-color", "additive-symbols", "adjust", "after", "align", "align-content",
        "align-items", "align-last", "align-self", "alignment", "alignment-adjust", "alignment-baseline",
        "all", "animation", "animation-delay", "animation-direction", "animation-duration", "animation-fill-mode",
        "animation-iteration-count", "animation-name", "animation-play-state", "animation-timing-function", "appearance", "aspect-ratio",
        "attachment", "azimuth", "backdrop-filter", "backface-visibility", "background", "background-attachment",
        "background-blend-mode", "background-break", "background-clip", "background-color", "background-image", "background-origin",
        "background-position", "background-repeat", "background-size", "balance", "baseline", "baseline-shift",
        "before", "bidi", "binding", "bleed", "block-size", "bookmark",
        "bookmark-label", "bookmark-level", "bookmark-target", "border", "border-block-end", "border-block-end-color",
        "border-block-end-style", "border-block-end-width", "border-block-start", "border-block-start-color", "border-block-start-style", "border-block-start-width",
        "border-bottom", "border-bottom-color", "border-bottom-left-radius", "border-bottom-right-radius", "border-bottom-style", "border-bottom-width",
        "border-collapse", "border-color", "border-end-end-radius", "border-end-start-radius", "border-image", "border-image-outset",
        "border-image-repeat", "border-image-slice", "border-image-source", "border-image-width", "border-inline-end", "border-inline-end-color",
        "border-inline-end-style", "border-inline-end-width", "border-inline-start", "border-inline-start-color", "border-inline-start-style", "border-inline-start-width",
        "border-left", "border-left-color", "border-left-style", "border-left-width", "border-length", "border-radius",
        "border-right", "border-right-color", "border-right-style", "border-right-width", "border-spacing", "border-start-end-radius",
        "border-start-start-radius", "border-style", "border-top", "border-top-color", "border-top-left-radius", "border-top-right-radius",
        "border-top-style", "border-top-width", "border-width", "bottom", "bottom-color", "bottom-left-radius",
        "bottom-right-radius", "bottom-style", "bottom-width", "box", "box-align", "box-decoration-break",
        "box-direction", "box-flex", "box-flex-group", "box-lines", "box-ordinal-group", "box-orient",
        "box-pack", "box-shadow", "box-sizing", "break", "break-after", "break-before",
        "break-inside", "caption-side", "caret-color", "character", "clear", "clip",
        "clip-path", "clip-rule", "collapse", "color", "color-adjust", "color-interpolation",
        "color-interpolation-filters", "color-profile", "color-rendering", "color-scheme", "column", "column-break-after",
        "column-break-before", "column-count", "column-fill", "column-gap", "column-rule", "column-rule-color",
        "column-rule-style", "column-rule-width", "column-span", "column-width", "columns", "contain",
        "container", "container-name", "container-type", "content", "count", "counter",
        "counter-increment", "counter-reset", "crop", "cue", "cue-after", "cue-before",
        "cursor", "cx", "cy", "decoration", "decoration-break", "delay",
        "direction", "display", "display-model", "display-role", "dominant-baseline", "down",
        "drop", "drop-initial-after-adjust", "drop-initial-after-align", "drop-initial-before-adjust", "drop-initial-before-align", "drop-initial-size",
        "drop-initial-value", "duration", "elevation", "emphasis", "empty-cells", "enable-background",
        "fallback", "family", "fill", "fill-opacity", "fill-rule", "filter",
        "fit", "fit-position", "flex", "flex-basis", "flex-direction", "flex-flow",
        "flex-group", "flex-grow", "flex-shrink", "flex-wrap", "float", "float-offset",
        "flood-color", "flood-opacity", "font", "font-display", "font-family", "font-feature-settings",
        "font-kerning", "font-language-override", "font-optical-sizing", "font-size", "font-size-adjust", "font-stretch",
        "font-style", "font-synthesis", "font-variant", "font-variant-alternates", "font-variant-caps", "font-variant-east-asian",
        "font-variant-ligatures", "font-variant-numeric", "font-variant-position", "font-variation-settings", "font-weight", "gap",
        "glyph-orientation-horizontal", "glyph-orientation-vertical", "grid", "grid-area", "grid-auto-columns", "grid-auto-flow",
        "grid-auto-rows", "grid-column", "grid-column-end", "grid-column-gap", "grid-column-start", "grid-columns",
        "grid-gap", "grid-row", "grid-row-end", "grid-row-gap", "grid-row-start", "grid-rows",
        "grid-template", "grid-template-areas", "grid-template-columns", "grid-template-rows", "hanging-punctuation", "header",
        "height", "hyphenate", "hyphenate-after", "hyphenate-before", "hyphenate-character", "hyphenate-lines",
        "hyphenate-resource", "hyphens", "icon", "image", "image-orientation", "image-rendering",
        "image-resolution", "ime-mode", "increment", "indent", "index", "initial-after-adjust",
        "initial-after-align", "initial-before-adjust", "initial-before-align", "initial-letter", "initial-letter-align", "initial-size",
        "initial-value", "inline-box-align", "inline-size", "inset", "inset-block", "inset-block-end",
        "inset-block-start", "inset-inline", "inset-inline-end", "inset-inline-start", "isolation", "iteration-count",
        "justify", "justify-content", "justify-items", "justify-self", "kerning", "label",
        "left", "left-color", "left-style", "left-width", "length", "letter-spacing",
        "level", "lighting-color", "line", "line-break", "line-clamp", "line-height",
        "line-stacking", "line-stacking-ruby", "line-stacking-shift", "line-stacking-strategy", "lines", "list",
        "list-style", "list-style-image", "list-style-position", "list-style-type", "margin", "margin-block",
        "margin-block-end", "margin-block-start", "margin-bottom", "margin-inline", "margin-inline-end", "margin-inline-start",
        "margin-left", "margin-right", "margin-top", "mark", "mark-after", "mark-before",
        "marker-end", "marker-mid", "marker-start", "marks", "marquee", "marquee-direction",
        "marquee-play-count", "marquee-speed", "marquee-style", "mask", "mask-border", "mask-border-mode",
        "mask-border-outset", "mask-border-repeat", "mask-border-slice", "mask-border-source", "mask-border-width", "mask-clip",
        "mask-composite", "mask-image", "mask-mode", "mask-origin", "mask-position", "mask-repeat",
        "mask-size", "mask-type", "max", "max-block-size", "max-height", "max-inline-size",
        "max-lines", "max-width", "max-zoom", "min", "min-block-size", "min-height",
        "min-inline-size", "min-width", "min-zoom", "mix-blend-mode", "model", "move-to",
        "name", "nav", "nav-down", "nav-index", "nav-left", "nav-right",
        "nav-up", "negative", "new", "numeral", "object-fit", "object-position",
        "offset", "offset-anchor", "offset-distance", "offset-path", "offset-position", "offset-rotation",
        "opacity", "order", "ordinal-group", "orient", "orientation", "origin",
        "orphans", "outline", "outline-color", "outline-offset", "outline-style", "outline-width",
        "overflow", "overflow-anchor", "overflow-block", "overflow-inline", "overflow-style", "overflow-wrap",
        "overhang", "overscroll-behavior", "overscroll-behavior-block", "overscroll-behavior-inline", "pack", "pad",
        "padding", "padding-block", "padding-block-end", "padding-block-start", "padding-bottom", "padding-inline",
        "padding-inline-end", "padding-inline-start", "padding-left", "padding-right", "padding-top", "page",
        "page-break-after", "page-break-before", "page-break-inside", "page-policy", "paint-order", "pause",
        "pause-after", "pause-before", "perspective", "perspective-origin", "phonemes", "pitch",
        "pitch-range", "place-content", "place-items", "place-self", "play-count", "play-during",
        "play-state", "point", "pointer-events", "position", "prefix", "presentation",
        "presentation-level", "profile", "property", "punctuation", "punctuation-trim", "quotes",
        "r", "radius", "range", "rate", "rendering-intent", "repeat",
        "replace", "reset", "resize", "resolution", "resource", "respond-to",
        "rest", "rest-after", "rest-before", "richness", "right", "right-color",
        "right-style", "right-width", "role", "rotate", "rotation", "rotation-point",
        "row-gap", "rows", "ruby", "ruby-align", "ruby-merge", "ruby-overhang",
        "ruby-position", "ruby-span", "rule", "rule-color", "rule-style", "rule-width",
        "rx", "ry", "scale", "scroll-behavior", "scroll-margin", "scroll-margin-block",
        "scroll-margin-block-end", "scroll-margin-block-start", "scroll-margin-bottom", "scroll-margin-inline", "scroll-margin-inline-end", "scroll-margin-inline-start",
        "scroll-margin-left", "scroll-margin-right", "scroll-margin-top", "scroll-padding", "scroll-padding-block", "scroll-padding-block-end",
        "scroll-padding-block-start", "scroll-padding-bottom", "scroll-padding-inline", "scroll-padding-inline-end", "scroll-padding-inline-start", "scroll-padding-left",
        "scroll-padding-right", "scroll-padding-top", "scroll-snap-align", "scroll-snap-coordinate", "scroll-snap-destination", "scroll-snap-stop",
        "scroll-snap-type", "scrollbar-color", "scrollbar-gutter", "scrollbar-width", "shadow", "shape-image-threshold",
        "shape-margin", "shape-outside", "shape-rendering", "size", "size-adjust", "sizing",
        "space", "space-collapse", "spacing", "span", "speak", "speak-as",
        "speak-header", "speak-numeral", "speak-punctuation", "speech", "speech-rate", "speed",
        "src", "stacking", "stacking-ruby", "stacking-shift", "stacking-strategy", "stop-color",
        "stop-opacity", "stress", "stretch", "string-set", "stroke", "stroke-dasharray",
        "stroke-dashoffset", "stroke-linecap", "stroke-linejoin", "stroke-miterlimit", "stroke-opacity", "stroke-width",
        "style", "style-image", "style-position", "style-type", "suffix", "symbols",
        "system", "tab-size", "table-layout", "target", "target-name", "target-new",
        "target-position", "text", "text-align", "text-align-last", "text-anchor", "text-combine-upright",
        "text-decoration", "text-decoration-color", "text-decoration-line", "text-decoration-skip", "text-decoration-skip-ink", "text-decoration-style",
        "text-decoration-thickness", "text-emphasis", "text-emphasis-color", "text-emphasis-position", "text-emphasis-style", "text-height",
        "text-indent", "text-justify", "text-orientation", "text-outline", "text-overflow", "text-rendering",
        "text-replace", "text-shadow", "text-size-adjust", "text-transform", "text-underline-offset", "text-underline-position",
        "text-wrap", "timing-function", "top", "top-color", "top-left-radius", "top-right-radius",
        "top-style", "top-width", "touch-action", "transform", "transform-box", "transform-origin",
        "transform-style", "transition", "transition-delay", "transition-duration", "transition-property", "transition-timing-function",
        "translate", "trim", "unicode", "unicode-bidi", "unicode-range", "up",
        "user-select", "user-zoom", "variant", "vertical-align", "visibility", "voice",
        "voice-balance", "voice-duration", "voice-family", "voice-pitch", "voice-pitch-range", "voice-rate",
        "voice-stress", "voice-volume", "volume", "weight", "white", "white-space",
        "white-space-collapse", "widows", "width", "will-change", "word", "word-break",
        "word-spacing", "word-wrap", "wrap", "writing-mode", "x", "y",
        "z-index", "zoom",
    )

    /**
     * CSS'S VALUE KEYWORDS AND ITS AT-RULES, FROM THE SAME FILE AND BY THE SAME RULE.
     *
     * The property names alone left the popup half-useful: after `display: ` a reader got the properties again, so
     * `block`, `inline`, `flex`, `grid` and `none` - the words that go THERE - were offered nowhere, and the same for
     * every other value position. The grammar carries them in its `property-keywords` rule, whose first pattern is the
     * `support.constant.property-value.css` alternation: 442 words, block through zoom-out, the vocabulary of the right
     * hand side of a declaration.
     *
     * The at-rules come from the grammar too, from the names it gives its own at-rule captures
     * (`keyword.control.at-rule.<name>.css`): thirteen of them, charset through viewport. THEY CARRY NO `@`, AND THAT IS
     * MEASURED RATHER THAN ASSUMED. The popup's prefix is the run of `Character.isJavaIdentifierPart` characters before
     * the caret (KpCompletionWindow.typedPrefix), and `@` is not one of them: typing `@` alone yields an EMPTY prefix,
     * which ScopedWords.candidates answers with nothing, so an `@media` entry would never be offered at the moment it is
     * wanted. Typing `@m` yields the prefix `m`, which does match `@media` - but the insert replaces the prefix, so the
     * line would read `@@media`. A bare `media` fixes both: `@m` filters to it and the insert leaves the `@` the reader
     * typed in front of it.
     *
     * WHAT IS DELIBERATELY NOT HERE, and why - the same discipline as DECIDED_AWAY in the checker. The grammar's second
     * property-keyword pattern is the 59 list-style-type values (arabic-indic, cjk-decimal, ...) and its fourth is a list
     * of font family names (arial, courier, ...). Both are values, and both are valid only after one property name -
     * `list-style-type:` and `font-family:` - while the popup has no property context: it knows the scope, not the
     * declaration. Offered in every value position, `cjk-earthly-branch` is noise forty declarations out of forty-one,
     * and the font families are a stack the file already carries. The third pattern is not a list at all but a regex over
     * vendor prefixes (-webkit-, -moz-, ...), which enumerates nothing to copy.
     */
    private val CSS_VALUES = listOf(
        "above", "absolute", "active", "add", "additive", "after-edge",
        "alias", "all", "all-petite-caps", "all-scroll", "all-small-caps", "alpha",
        "alphabetic", "alternate", "alternate-reverse", "always", "antialiased", "auto",
        "auto-fill", "auto-fit", "auto-pos", "available", "avoid", "avoid-column",
        "avoid-page", "avoid-region", "backwards", "balance", "baseline", "before-edge",
        "below", "bevel", "bidi-override", "blink", "block", "block-axis",
        "block-start", "block-end", "bold", "bolder", "border", "border-box",
        "both", "bottom", "bottom-outside", "break-all", "break-word", "bullets",
        "butt", "capitalize", "caption", "cell", "center", "central",
        "char", "circle", "clip", "clone", "close-quote", "closest-corner",
        "closest-side", "col-resize", "collapse", "color", "color-burn", "color-dodge",
        "column", "column-reverse", "common-ligatures", "compact", "condensed", "contain",
        "content", "content-box", "contents", "context-menu", "contextual", "copy",
        "cover", "crisp-edges", "crosshair", "cyclic", "dark", "darken",
        "dashed", "decimal", "default", "dense", "diagonal-fractions", "difference",
        "digits", "disabled", "disc", "discretionary-ligatures", "distribute", "distribute-all-lines",
        "distribute-letter", "distribute-space", "dot", "dotted", "double", "double-circle",
        "downleft", "downright", "e-resize", "each-line", "ease", "ease-in",
        "ease-in-out", "ease-out", "economy", "ellipse", "ellipsis", "embed",
        "end", "evenodd", "ew-resize", "exact", "exclude", "exclusion",
        "expanded", "extends", "extra-condensed", "extra-expanded", "fallback", "farthest-corner",
        "farthest-side", "fill", "fill-available", "fill-box", "filled", "fit-content",
        "fixed", "flat", "flex", "flex-end", "flex-start", "flip",
        "flow", "flow-root", "forwards", "freeze", "from-image", "full-width",
        "georgian", "grab", "grabbing", "grayscale", "grid", "groove",
        "hand", "hanging", "hard-light", "help", "hidden", "hide",
        "historical-forms", "historical-ligatures", "horizontal", "horizontal-tb", "hue", "icon",
        "ideograph-alpha", "ideograph-numeric", "ideograph-parenthesis", "ideograph-space", "ideographic", "inactive",
        "infinite", "inherit", "initial", "inline", "inline-axis", "inline-block",
        "inline-end", "inline-flex", "inline-grid", "inline-list-item", "inline-start", "inline-table",
        "inset", "inside", "inter-character", "inter-ideograph", "inter-word", "intersect",
        "invert", "isolate", "isolate-override", "italic", "jis04", "jis78",
        "jis83", "jis90", "justify", "justify-all", "kannada", "keep-all",
        "landscape", "large", "larger", "left", "light", "lighten",
        "lighter", "line", "line-edge", "line-through", "linear", "lining-nums",
        "list-item", "local", "loose", "lowercase", "lr", "lr-tb",
        "ltr", "luminance", "luminosity", "main-size", "mandatory", "manipulation",
        "manual", "margin-box", "match-parent", "match-source", "mathematical", "max-content",
        "medium", "menu", "message-box", "middle", "min-content", "miter",
        "mixed", "move", "multiply", "n-resize", "narrower", "ne-resize",
        "nearest-neighbor", "nesw-resize", "newspaper", "no-change", "no-clip", "no-close-quote",
        "no-common-ligatures", "no-contextual", "no-discretionary-ligatures", "no-drop", "no-historical-ligatures", "no-open-quote",
        "no-repeat", "none", "nonzero", "normal", "not-allowed", "nowrap",
        "ns-resize", "numbers", "numeric", "nw-resize", "nwse-resize", "oblique",
        "oldstyle-nums", "open", "open-quote", "optional", "ordinal", "outset",
        "outside", "over", "overlay", "overline", "padding", "padding-box",
        "page", "painted", "pan-down", "pan-left", "pan-right", "pan-up",
        "pan-x", "pan-y", "paused", "petite-caps", "pixelated", "plaintext",
        "pointer", "portrait", "pre", "pre-line", "pre-wrap", "preserve-3d",
        "progress", "progressive", "proportional-nums", "proportional-width", "proximity", "radial",
        "recto", "region", "relative", "remove", "repeat", "reset-size",
        "reverse", "revert", "revert-layer", "ridge", "right", "rl",
        "rl-tb", "round", "row", "row-resize", "row-reverse", "row-severse",
        "rtl", "ruby", "ruby-base", "ruby-base-container", "ruby-text", "ruby-text-container",
        "run-in", "running", "s-resize", "saturation", "scale-down", "screen",
        "scroll", "scroll-position", "se-resize", "semi-condensed", "semi-expanded", "separate",
        "sesame", "show", "sideways", "sideways-left", "sideways-lr", "sideways-right",
        "sideways-rl", "simplified", "slashed-zero", "slice", "small", "small-caps",
        "small-caption", "smaller", "smooth", "soft-light", "solid", "space",
        "space-around", "space-between", "space-evenly", "spell-out", "square", "stacked-fractions",
        "start", "static", "status-bar", "swap", "step-end", "step-start",
        "sticky", "stretch", "strict", "stroke", "stroke-box", "style",
        "sub", "subgrid", "subpixel-antialiased", "subtract", "super", "sw-resize",
        "symbolic", "table", "table-caption", "table-cell", "table-column", "table-column-group",
        "table-footer-group", "table-header-group", "table-row", "table-row-group", "tabular-nums", "tb",
        "tb-rl", "text", "text-after-edge", "text-before-edge", "text-bottom", "text-top",
        "thick", "thin", "titling-caps", "top", "top-outside", "touch",
        "traditional", "transparent", "triangle", "ultra-condensed", "ultra-expanded", "under",
        "underline", "unicase", "unset", "upleft", "uppercase", "upright",
        "use-glyph-orientation", "use-script", "verso", "vertical", "vertical-ideographic", "vertical-lr",
        "vertical-rl", "vertical-text", "view-box", "visible", "w-resize", "wait",
        "wavy", "weight", "whitespace", "wider", "words", "wrap",
        "wrap-reverse", "x", "x-large", "x-small", "xx-large", "xx-small",
        "y", "zero", "zoom-in", "zoom-out",
    )

    /** The thirteen at-rules the grammar names in its own captures, bare: see above for why the `@` is not here. */
    private val CSS_AT_RULES = listOf(
        "charset", "counter-style", "document", "font-face", "font-feature-values",
        "import", "keyframes", "layer", "media", "namespace",
        "page", "supports", "viewport",
    )

    /**
     * WHAT THE POPUP GETS FOR CSS: the three lists together, with a word that is in two of them offered once.
     *
     * THE THREE LISTS OVERLAP ON PURPOSE AND THE OVERLAP IS THE LANGUAGE. `grid` and `flex` are property names and value
     * keywords both, `all`, `color`, `text` and thirty-one others are too, and `page` is a property, a value and an
     * at-rule. Thirty-five words are shared, which is thirty-six repeats once `page` is counted in all three lists. A
     * popup that offered `grid` twice would be a defect, so the duplicate is removed here - at the point where the
     * lists are combined - and not from the lists themselves: each list must stay exactly equal to its grammar rule,
     * which is what the table test asserts, and deduplicating inside one of them would break that claim.
     */
    private val CSS_WORDS = (CSS + CSS_VALUES + CSS_AT_RULES).distinct()

    /** Every scope this table answers for, so a caller - or a test - can walk the table instead of trusting it. */
    fun scopes(): Set<String> = setOf(
        "source.java", "source.kotlin", "source.js", "source.js.jsx", "source.ts", "source.tsx", "source.shell",
        "source.go", "source.rust", "source.c", "source.cpp", "source.lua",
        // CSS, SCSS AND LESS ARE ONE TABLE. The two preprocessors are supersets of css and the grammar is the same
        // property list for all three, so one list answers the three scopes rather than three lists drifting apart.
        "source.css", "source.css.scss", "source.css.less",
    )

    /**
     * The keywords for a scope, or empty when the language has no table. Empty is the honest answer for yaml, toml,
     * sql, dockerfile, python and every language without a rule: a guessed list is worse than the buffer's words.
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
        "source.rust" -> RUST
        "source.c" -> C
        "source.cpp" -> CPP
        "source.php" -> PHP
        "source.groovy" -> GROOVY
        "source.ruby" -> RUBY
        "source.css", "source.css.scss", "source.css.less" -> CSS_WORDS
        else -> emptyList()
    }
}

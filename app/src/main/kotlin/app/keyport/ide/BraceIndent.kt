package app.keyport.ide

/**
 * WHERE THE CARET GOES AFTER ENTER IN A BRACED BLOCK.
 *
 * The same cost PythonIndent was written for, in the languages that open a block with a brace: on a phone the indent is
 * the expensive part of writing a function, and the newline copies the line above and stops there, so a body began in
 * its header's column and the user supplied the unit by hand.
 *
 * THE DECISION IS THE LINE'S, NOT THE FILE'S. The indent inserted is the line's own plus one unit, so a block nested
 * three levels deep starts one unit past its header rather than at a column counted from the start of the file, and
 * [unit] is the indent the settings name, which is why a tab-indented file gets a tab.
 *
 * THE CALLER PASSES CODE, NOT TEXT. A brace inside a string or a comment is text, and the mask that decides that is
 * BracketTools.codeMask; KpEditor reads the two characters out of that mask and hands them here, so this object decides
 * only the indent and a JVM test can read the decision without an editor.
 */
object BraceIndent {
    /**
     * The scopes that indent on an opening brace: the C family, the JS family, the config formats whose grammar carries
     * JSON's braces, and the two languages this app added last - Groovy, which is what a build.gradle file is, and PHP. A
     * .json or .jsonc file is written by hand on a phone as often as a .kt one.
     *
     * Not here, deliberately: Python (its own block rule), and the languages whose blocks are keywords - shell, ruby,
     * yaml, toml, sql, dockerfile. A brace there is data, and indenting on it would move a caret the user did not ask
     * to move.
     */
    private val SCOPES = setOf(
        "source.kotlin", "source.java", "source.c", "source.cpp", "source.go", "source.rust",
        "source.js", "source.js.jsx", "source.ts", "source.tsx",
        "source.json", "source.json.comments", "source.css",
        // GROOVY AND PHP OPEN A BLOCK WITH A BRACE TOO, and both became languages this app ships tonight: coloured,
        // commentable, in the status line and in the outline - and a body typed after `task clean(type: Delete) {` or
        // `public function name(): string {` began in the header's column, because this set is a fourth table a new
        // scope has to reach and nothing said so. A .gradle file that is coloured and cannot be typed into is the
        // state this whole night has been about.
        "source.groovy", "source.php",
        // A PREPROCESSOR'S BLOCK IS STILL A BRACE BLOCK: the nesting a .scss file is written in is the reason it exists.
        "source.css.scss", "source.css.less",
        // FOUR OF THE SIX THAT BECAME REACHABLE open a block with a brace, so a body typed after `void M() {` in a .cs
        // file or `func f() {` in a .swift one indents like every other braced language. LaTeX and diff do not, and
        // their test says why: a `{` in either is content, not a block.
        "source.dart", "source.cs", "source.swift", "source.powershell",
    )

    /** True when this scope opens a block with a brace. */
    fun indents(scope: String?): Boolean = scope in SCOPES

    /**
     * Every scope this object indents, so a test can walk it against the scopes the editor can open. The set above is
     * the fourth table a new language has to reach, and it has already been missed once: Groovy and PHP shipped
     * coloured, commentable and outlined with no indent on a brace, and nothing failed. An accessor is what lets the
     * coverage test ask the set what it holds instead of a reader remembering it.
     */
    fun scopes(): Set<String> = SCOPES

    /**
     * What Enter should insert at the caret, or null when the line opens no block.
     *
     * [lastCode] is the last character of code before the caret and [nextCode] the first one after it, both read from
     * the mask. With the caret between a brace and its closer, Enter opens a body line AND closes it, which is the shape
     * a user pressing Enter inside `{}` is asking for.
     */
    fun afterEnter(indent: String, lastCode: Char?, nextCode: Char?, unit: String = "    "): String? {
        if (lastCode != '{') return null
        return if (nextCode == '}') "\n" + indent + unit + "\n" + indent else "\n" + indent + unit
    }
}

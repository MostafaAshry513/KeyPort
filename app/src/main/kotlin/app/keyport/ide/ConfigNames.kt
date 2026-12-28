package app.keyport.ide

/**
 * THE CONFIG FILES THE APP RECOGNISES BY NAME RATHER THAN BY EXTENSION, matched without regard to case.
 *
 * WHY THIS IS ITS OWN FILE. The tables lived inside Syntax, which imports Android and the editor, so the rule could
 * only be checked on a device - and the rule had a hole nothing could see: every name was compared as it arrived, so a
 * repository that commits `dockerfile` or `cargo.lock` in lower case, or a file renamed from `Dockerfile` to
 * `dockerfile`, opened grey while SymbolOutline's own table (which lowercases) said it was a Dockerfile and drew a
 * breadcrumb for it. The same file, coloured by nothing and outlined as Docker, in the same window.
 *
 * THE CASE-SENSITIVE COMMENT WAS A DESCRIPTION, NOT A DECISION. It said "Lower case only: scopeFor compares the name as
 * it arrives", which recorded the constraint rather than arguing for it; no test pinned an upper-case name to null, and
 * the patch that added it never mentions case. On Android the filesystem is case-insensitive, so `Dockerfile` and
 * `dockerfile` are the same file there and the app answered differently depending on which spelling the provider
 * reported - which is the definition of an oversight rather than a rule.
 *
 * WHAT DOES NOT CHANGE: a dotfile that is not a shell script and is not an ignore file still comes back null (.npmrc,
 * .prettierrc), a template dotenv file still comes back null, and the extension table is untouched - it already
 * lowercased. An ignore file used to be in that list; it is a language now (see the entry that says why).
 */
object ConfigNames {
    /** Files that are a whole language by themselves. Keys are lower case; the name is lowercased before lookup. */
    private val BY_NAME = mapOf(
        "dockerfile" to "source.dockerfile",
        "containerfile" to "source.dockerfile",
        "cargo.lock" to "source.toml",
        "pipfile" to "source.toml",
        ".gitconfig" to "source.toml",
        ".gitmodules" to "source.toml",
        ".editorconfig" to "source.toml",
        ".env" to "source.shell",
        // THE PYTHON LOCKFILES ARE JSON AND TOML UNDER A NAME WITH NO EXTENSION THE TABLE READS. Neither is guessed:
        // the format is the file's own, not the nearest neighbour's.
        "pipfile.lock" to "source.json",
        "poetry.lock" to "source.toml",
        // AN IGNORE FILE IS A LANGUAGE WITH ONE RULE: a line starting with # is a comment. It has no extension, so it is
        // recognised here or nowhere - a .gitignore was grey, its Ctrl+/ did nothing, and the status line said it had no
        // grammar while the same window listed the file it was ignoring. The grammar is vscode's, vendored unmodified.
        ".gitignore" to "source.ignore",
        ".dockerignore" to "source.ignore",
        ".npmignore" to "source.ignore",
        ".eslintignore" to "source.ignore",
        // THE LAST EXTENSION-LESS FILE A PYTHON OR SHELL DEVELOPER OPENS EVERY DAY. A Makefile is recognised by its name
        // because it has no extension, and it was grey with a dead Ctrl+/ while the tree it builds was coloured.
        "makefile" to "source.makefile",
        "gnumakefile" to "source.makefile",
        // THE RUBY-NOSCRIPT FAMILY: files that are Ruby by convention and by their first line, with no extension to say
        // so. The Ruby grammar, its comment prefix and its outline already ship, so these are names and nothing else.
        "gemfile" to "source.ruby",
        "rakefile" to "source.ruby",
        "podfile" to "source.ruby",
        "vagrantfile" to "source.ruby",
        "brewfile" to "source.ruby",
        "guardfile" to "source.ruby",
        "capfile" to "source.ruby",
        "fastfile" to "source.ruby",
        "appraisals" to "source.ruby",
    )

    /** A shell script is often nameless: these are shell by convention, and a dotfile has no extension to go on. */
    private val SHELL_DOTFILES = setOf(
        ".bashrc", ".bash_profile", ".bash_login", ".bash_logout", ".bash_aliases",
        ".profile", ".zshrc", ".zshenv", ".zprofile", ".zlogin", ".kshrc",
    )

    /**
     * The scope a file takes because of its whole name, or null when its name is not one the app knows.
     *
     * A Dockerfile with a suffix is still a Dockerfile (`Dockerfile.dev`, `dockerfile.test`), which is why the prefix
     * test is there; every other name has to match exactly, apart from case.
     */
    /**
     * EVERY SCOPE THIS OBJECT CAN RETURN. A second table asks this one for a scope and then decides something from it -
     * SymbolOutline draws a breadcrumb, or does not - and until this existed nothing compared the two: a name rule that
     * produced a scope the other table did not list was coloured, named in the status line, and had an empty outline.
     * The answer is derived from the tables above rather than written out again, so it cannot disagree with them.
     */
    fun scopes(): Set<String> = BY_NAME.values.toSet() + "source.dockerfile" + "source.shell"

    /**
     * Every whole name this object recognises, lower-cased, for a test that has to hand a real file name to the app
     * rather than guess one. Like [scopes], it is derived from the tables above so it cannot disagree with them.
     */
    fun fileNames(): Set<String> = BY_NAME.keys + SHELL_DOTFILES + setOf("dockerfile", "containerfile")

    fun scope(fileName: String): String? {
        val n = fileName.lowercase()
        if (n == "dockerfile" || n == "containerfile" || n.startsWith("dockerfile.")) return "source.dockerfile"
        if (n in SHELL_DOTFILES) return "source.shell"
        BY_NAME[n]?.let { return it }
        // THE DOTENV RULE IS ASKED WITH THE LOWER-CASED NAME, because it is one of these rules: it compares a name, and
        // the same name in another case is the same file. Its own table stays as it is and stays tested.
        return DotenvName.scope(n)
    }
}

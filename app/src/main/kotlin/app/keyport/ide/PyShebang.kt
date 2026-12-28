package app.keyport.ide

/**
 * The `#!/usr/bin/env python3` line for a script that runs in a shell. Inserted at the very start, keeping existing
 * content byte-for-byte; a file that already has a shebang (`#!` first two characters) is refused with null rather
 * than giving it a second one.
 */
object PyShebang {
    const val LINE = "#!/usr/bin/env python3\n"

    fun insert(text: String): String? {
        if (text.startsWith("#!")) return null
        return LINE + text
    }
}

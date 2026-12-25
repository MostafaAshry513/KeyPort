package app.keyport.ide

/**
 * A DOTENV FILE WITH AN ENVIRONMENT IN ITS NAME IS STILL A DOTENV FILE. `.env` takes the shell grammar and so do
 * `.env.local`, `.env.development`, `.env.production` and `.env.test`, which is what a Next.js or Vite project actually
 * reads: they were grey, because the name is not `.env` and the extension is `local`, and the status line said "no
 * grammar for .local" about the file holding the project's database URL.
 *
 * THE TEMPLATES STAY GREY, on purpose. `.env.example`, `.env.sample` and `.env.template` are the files a project commits
 * with placeholder values; a human copies them, no runtime reads them, and colouring them as shell would be the same
 * trade the extension table refuses for a Makefile. The list below is environments, not suffixes.
 *
 * It lives in its own file, with no Android imports, so the rule can be run on the host: the extension table it feeds
 * cannot be compiled without Android, and a rule that can only be checked on a device is a rule that gets checked late.
 */
object DotenvName {
    private val ENVIRONMENTS = setOf(
        "local", "development", "dev", "production", "prod", "test", "testing", "staging", "preview", "ci",
    )

    /** The scope a named dotenv file takes, or null when the name is not one. */
    fun scope(fileName: String): String? {
        if (!fileName.startsWith(".env.")) return null
        return if (fileName.removePrefix(".env.").lowercase() in ENVIRONMENTS) "source.shell" else null
    }
}

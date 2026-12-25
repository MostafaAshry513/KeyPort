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

    /**
     * The scope a named dotenv file takes, or null when the name is not one.
     *
     * AN ENVIRONMENT CAN BE FOLLOWED BY `.local`, AND THAT IS THE FILE THAT WINS. Next.js reads `.env`, then
     * `.env.<environment>`, then `.env.local`, then `.env.<environment>.local`, and the last one it finds wins - so
     * `.env.production.local` is where the deploy-time values actually live. The suffix after the environment was read
     * as the environment itself, so of the four names only that one opened grey: a real project's most important
     * dotenv file, and the status line said "no grammar for .local" about it. `.env.local` still answers through the
     * environment list, because "local" is one of the environments and the `.local` strip below only fires on the
     * dotted form.
     *
     * A TEMPLATE STAYS GREY even when an environment is in the name: `.env.local.example` is what a project commits,
     * nobody's runtime reads it, and the strip above does not reach it because the name does not end in `.local`.
     */
    fun scope(fileName: String): String? {
        if (!fileName.startsWith(".env.")) return null
        var rest = fileName.removePrefix(".env.").lowercase()
        if (rest.endsWith(".local")) rest = rest.removeSuffix(".local")
        return if (rest in ENVIRONMENTS) "source.shell" else null
    }
}

package app.keyport.ide

/** What a check of a stored token could establish. Three answers, because "could not check" is not "rejected". */
enum class RemoteCheck { Valid, Rejected, Unknown }

/**
 * A git host token: which host it belongs to, when it may be handed over, and the script that hands it over.
 *
 * Everything here is a fact about strings and about a shell script, so all of it is testable without Android - which is
 * the point: the rule that a token only goes to its own host lives in the SCRIPT as well as in the caller, so a mistake
 * in the caller cannot leak it.
 */
object GitToken {

    /** The host a repository URL names, or "" when there is none to be found. */
    fun hostOf(url: String): String {
        val u = url.trim()
        if (u.isEmpty()) return ""
        // scp-like: git@host:owner/repo.git - the separator is a colon, not a slash.
        val at = u.indexOf('@')
        if (at >= 0 && u.indexOf("://") < 0) {
            val rest = u.substring(at + 1)
            return rest.substringBefore(':').substringBefore('/').lowercase()
        }
        val afterScheme = if (u.contains("://")) u.substringAfter("://") else u
        val authority = afterScheme.substringBefore('/')
        return authority.substringAfterLast('@').substringBefore(':').lowercase()
    }

    /** True when a token saved for [storedHost] may be handed to [url]. */
    fun matches(url: String, storedHost: String): Boolean {
        val h = hostOf(url)
        return h.isNotEmpty() && storedHost.isNotEmpty() && h == storedHost.trim().lowercase()
    }

    /**
     * The askpass script. It carries no secret: git runs it with the credential prompt as its argument and reads the
     * answer from its output, so the token travels in the environment of one child process and nowhere else.
     *
     * THE HOST CHECK IS IN HERE, not only in the code that sets the environment: the prompt git passes is
     * "Username for 'https://github.com': ", which names the host, and a prompt for any other host gets no answer at all
     * (exit 1, nothing printed). A caller that injected the token for the wrong remote therefore still cannot leak it.
     */
    fun askpassScript(): String = """
        #!/system/bin/sh
        # KeyPort git askpass. Answers git's credential prompt for ONE host, and refuses every other one.
        h="${'$'}KP_GIT_HOST"
        [ -n "${'$'}h" ] || exit 1
        case "${'$'}1" in
          *"${'$'}h"*) : ;;
          *) exit 1 ;;
        esac
        case "${'$'}1" in
          *[Uu]sername*) printf '%s\n' "${'$'}{KP_GIT_USER:-x-access-token}" ;;
          *) printf '%s\n' "${'$'}KP_GIT_TOKEN" ;;
        esac
    """.trimIndent() + "\n"

    /**
     * The host whose token may be used for [url], or null when none of [stored] is that host.
     *
     * The caller asks this before it injects anything, and the script asks again before it answers: two independent
     * places, because the consequence of getting it wrong is a token sent to somebody else's server.
     */
    fun hostFor(url: String, stored: List<String>): String? = stored.firstOrNull { matches(url, it) }

    /**
     * What one git command needs in its environment to authenticate, and nothing more.
     *
     * The token is here and only here: not in the command line (which the app logs), not in a config file, not in the
     * URL. GIT_TERMINAL_PROMPT=0 keeps git from waiting on a terminal that does not exist on a phone.
     */
    fun credentialEnv(host: String, token: String, askpassPath: String): Map<String, String> = mapOf(
        "GIT_ASKPASS" to askpassPath,
        "GIT_TERMINAL_PROMPT" to "0",
        "KP_GIT_HOST" to host.trim().lowercase(),
        "KP_GIT_TOKEN" to token,
    )

    /**
     * What the app says about a token check.
     *
     * GIT CANNOT TELL WRONG FROM EXPIRED FROM NOT-ALLOWED: all three come back as an authentication failure with the
     * same exit status, so a sentence that picked one would be inventing a diagnosis. It names all three and lets the
     * user recognise theirs - and "could not check" is never dressed as a refusal, because a phone with no signal would
     * otherwise tell somebody their token was rejected.
     */
    fun checkSentence(check: RemoteCheck): String = when (check) {
        RemoteCheck.Valid -> "The token works."
        RemoteCheck.Rejected -> "The server refused the token - it may be wrong, expired, or not allowed to this repository."
        RemoteCheck.Unknown -> "Could not check the token: the server did not answer."
    }

    /** The URL with any credentials taken out, for anything that displays or logs it. */
    fun redact(url: String): String {
        val u = url.trim()
        val schemeAt = u.indexOf("://")
        if (schemeAt < 0) return u
        val head = u.substring(0, schemeAt + 3)
        val rest = u.substring(schemeAt + 3)
        val authority = rest.substringBefore('/')
        if (!authority.contains('@')) return u
        return head + authority.substringAfterLast('@') + rest.removePrefix(authority)
    }

    /** True when a remote URL already carries a password: a repository cloned that way keeps it in .git/config. */
    fun hasEmbeddedCredentials(url: String): Boolean {
        val u = url.trim()
        if (u.indexOf("://") < 0) return false
        val authority = u.substringAfter("://").substringBefore('/')
        val userInfo = authority.substringBefore('@', "")
        return userInfo.contains(':')
    }
}

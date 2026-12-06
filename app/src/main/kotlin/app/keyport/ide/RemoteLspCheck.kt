package app.keyport.ide

/**
 * What a remote language-server presence check means.
 *
 * The check is a shell command that prints KP_OK when the server binary is on the login PATH. A transport
 * failure used to arrive as the same empty string as "the command ran and found nothing", so the app told the
 * user to install a server they already had. Keep the two apart: [RemoteCheck.Unreachable] means the check
 * never ran, and nothing may be said about installation when that is the case.
 */
sealed class RemoteCheck {
    /** The command ran and reported the binary. */
    object Present : RemoteCheck()

    /** The command ran and the binary is not there. */
    object Missing : RemoteCheck()

    /** The command never ran: no session, refused channel, timeout, or a broken stream. */
    data class Unreachable(val reason: String?) : RemoteCheck()
}

object RemoteLspCheck {
    /**
     * [output] is the command's stdout, or null when the call itself threw and [error] is what it said.
     * [exitStatus] is what the channel reported, or a negative number when it reported none: an empty output
     * with no exit status is a command that never ran, not one that ran and found nothing.
     */
    fun classify(output: String?, error: String? = null, exitStatus: Int = 0): RemoteCheck = when {
        output == null -> RemoteCheck.Unreachable(error)
        output.contains("KP_OK") -> RemoteCheck.Present
        output.isBlank() && exitStatus < 0 -> RemoteCheck.Unreachable("the channel closed without an exit status")
        else -> RemoteCheck.Missing
    }

    /** What the user is told. Installation is named only when the command ran and found nothing. */
    fun message(bin: String, install: String, result: RemoteCheck): String = when (result) {
        RemoteCheck.Present -> ""
        RemoteCheck.Missing -> "$bin is not installed on the server. Install it with: $install"
        is RemoteCheck.Unreachable -> bin + ": the server check could not run" + (result.reason?.let { ": " + it } ?: "")
    }

    /** The same state for the status line, where it outlives the toast. Null when there is nothing to report. */
    fun state(bin: String, result: RemoteCheck): String? = when (result) {
        RemoteCheck.Present -> null
        RemoteCheck.Missing -> "$bin: not found on the server"
        is RemoteCheck.Unreachable -> "$bin: could not reach the server"
    }

    /** One word for the log line, next to the raw output. */
    fun describe(result: RemoteCheck): String = when (result) {
        RemoteCheck.Present -> "present"
        RemoteCheck.Missing -> "ran, not found"
        is RemoteCheck.Unreachable -> "could not run" + (result.reason?.let { ": " + it } ?: "")
    }
}

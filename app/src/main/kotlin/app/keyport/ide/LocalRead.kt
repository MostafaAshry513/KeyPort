package app.keyport.ide

/**
 * The text of one file for the git panes, from the read that can actually reach it.
 *
 * A folder can reach this app two ways, and they do not have the same handle on a file. Opened by path, a file is a path
 * and `java.io.File` reads it - if the app has All-files access. Granted through the system picker, the same file is a
 * document uri: the uri carries the grant, so it reads with no storage permission at all, and a folder on a card or behind
 * a provider has no path to offer in the first place. The git panes only ever had the path, so the picker case - the
 * ordinary way a phone user hands over a folder - refused with "cannot read ... on this device" over a file the app was
 * allowed to read.
 *
 * SO THE DECISION IS HERE, AND IT IS PURE. Which read to use, and the sentence when the read fails, are functions of two
 * strings and two lambdas, so they are tested without a device; the Activity supplies the two lambdas (a ContentResolver
 * open, a File read). The sentences name WHICH read failed and WHY, because a pane with no rows is indistinguishable from
 * a file with no changes - the same reason the panel says "git isn't installed on this device" instead of drawing an
 * empty list.
 */
object LocalRead {
    /** Which handle this tab's file has. [NONE] is a tab that is neither a document nor a file, and the caller says so. */
    enum class Source { URI, PATH, NONE }

    fun choose(uri: String?, path: String?): Source = when {
        !uri.isNullOrEmpty() -> Source.URI
        !path.isNullOrEmpty() -> Source.PATH
        else -> Source.NONE
    }

    /**
     * Reads the file [uri] names, else the one [path] names.
     *
     * The uri wins when both are known: it is the grant the user actually gave, it needs no storage permission, and it is
     * the handle that still works when All-files access is missing. The path is the fallback for a tab opened by path,
     * which has no uri. A failure throws with the sentence [why], never an empty string.
     */
    fun read(uri: String?, path: String?, byUri: (String) -> String?, byPath: (String) -> String): String =
        when (choose(uri, path)) {
            Source.URI -> try {
                byUri(uri!!) ?: throw IllegalStateException("the provider returned no data")
            } catch (t: Throwable) {
                throw IllegalStateException(why(Source.URI, uri!!, t))
            }
            Source.PATH -> try {
                byPath(path!!)
            } catch (t: Throwable) {
                throw IllegalStateException(why(Source.PATH, path!!, t))
            }
            Source.NONE -> throw IllegalStateException(why(Source.NONE, "", null))
        }

    /** The sentence a failed read shows: which handle, which file, and the reason. */
    fun why(source: Source, where: String, t: Throwable?): String {
        val reason = t?.message ?: t?.javaClass?.simpleName ?: "no readable handle"
        return when (source) {
            Source.URI -> "cannot read $where through its document provider: $reason"
            Source.PATH -> "cannot read $where on this device: $reason"
            Source.NONE -> "this tab is not a file inside the folder on this device, and it has no document uri: $reason"
        }
    }
}

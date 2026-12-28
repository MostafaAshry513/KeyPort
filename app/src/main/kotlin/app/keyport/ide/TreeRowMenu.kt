package app.keyport.ide

/**
 * The actions a long-press on a file-tree row offers, as command ids.
 *
 * A long-press is where a phone puts "what can I do with THIS row", and the answer depends on what the row is: a FILE
 * can have its folder, its path and its name copied; a FOLDER can be renamed, deleted, or have a file created inside it.
 * The split is written here, as data, so a test can assert the rule the tree promises - a folder must NOT offer "copy
 * this file's folder", because a folder's folder is not the thing the reader pressed.
 *
 * The ids are the ones the palette and the explorer commands already use, so a row action and a palette row run the same
 * code; the caller maps an id to its label and its handler.
 */
object TreeRowMenu {
    /**
     * A file row: the copies a reader wants from a file they did not open - its folder, its path, its name, and its name
     * WITHOUT the extension (a note that refers to another file by its stem, or a command built from it).
     */
    val FILE: List<String> = listOf(
        "file.copyFileFolder", "file.copyFileStem", "file.copyPath", "file.copyFileName",
        // RENAME AND DELETE BELONG HERE TOO: a reader who long-presses a file to rename it found only copies, and the
        // explorer commands act on the row the press selected, so they are the same code the palette runs.
        "file.explorerRename", "file.explorerDelete",
    )

    /** A folder row: the explorer operations, and NOT the file copies. */
    val FOLDER: List<String> = listOf("file.explorerNewFile", "file.explorerNewFolder", "file.explorerRename", "file.explorerDelete")

    fun actions(isDir: Boolean): List<String> = if (isDir) FOLDER else FILE

    /** The label a row action shows; unknown ids fall back to the id so a missing label is visible, not silent. */
    fun label(id: String): String = when (id) {
        "file.copyFileFolder" -> "Copy This File's Folder"
        "file.copyPath" -> "Copy Path"
        "file.copyFileName" -> "Copy File Name"
        "file.copyFileStem" -> "Copy This File's Name Without Extension"
        "file.explorerNewFile" -> "New File Here"
        "file.explorerNewFolder" -> "New Folder Here"
        "file.explorerRename" -> "Rename"
        "file.explorerDelete" -> "Delete"
        else -> id
    }
}

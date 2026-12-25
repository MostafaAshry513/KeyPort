package app.keyport.ide

/** When to send the user to the all-files-access screen so the terminal can read the picked folder. */
object AllFilesAccess {
    /** The prompt text. All files access covers read and write across shared storage, so it says so; other apps' private folders stay closed. */
    const val ASK_MESSAGE = "The terminal and file operations work on real paths, so KeyPort needs All files access. With it KeyPort can read and write files across shared storage, not only the project folder you picked. Other apps' private Android/data folders stay closed. If you decline, KeyPort keeps working in the folder you picked. You can change this later in Settings."
    const val BANNER_TEXT = "Folders look empty: allow All files access to read and write shared storage."
    const val BANNER_LINK = "Allow all files access"
    const val PALETTE_LABEL = "Settings: Grant all-files access (read and write /sdcard, terminal and files)"
    /** Phone-width windows (under 600dp) are too narrow for the banner sentence beside its link on one line, so the sentence wraps there (up to three lines at a large font) and the link sits on its own line below. */
    fun bannerMaxLines(screenWidthDp: Int): Int = if (screenWidthDp < 600) 3 else 1
    fun shouldAsk(sdk: Int, granted: Boolean, fsPath: String?, alreadyAsked: Boolean): Boolean =
        sdk >= 30 && !granted && fsPath != null && !alreadyAsked
    fun needsBanner(sdk: Int, granted: Boolean, fsPath: String?): Boolean = sdk >= 30 && !granted && fsPath != null

    /**
     * THE SAME QUESTION FOR THE STATE THE PATH TEST CANNOT SEE. shouldAsk and needsBanner want projectFsPath() != null,
     * and that needs java.io.File(root).isDirectory - false for a folder outside the app's own directories while
     * MANAGE_EXTERNAL_STORAGE is denied. So the one state this prompt exists for (a folder was picked and the app cannot
     * read it) was the one state that could not produce the prompt, and the tree drew an empty folder with nothing on
     * screen to fix it. Measured on the box 25 Dec on a fresh install with `appops set app.keyport.ide
     * MANAGE_EXTERNAL_STORAGE deny`: USE THIS FOLDER, ALLOW, blank tree, and no dialog at all - which is this condition,
     * not a missing dialog.
     *
     * It reads the tree's own answer instead of the disk's: [folderPicked] and [rootUnreadable] come from the workspace
     * that was just opened, so the prompt fires whether or not the folder is visible as a path.
     */
    fun shouldAskUnreadable(sdk: Int, granted: Boolean, folderPicked: Boolean, rootUnreadable: Boolean, alreadyAsked: Boolean): Boolean =
        sdk >= 30 && !granted && folderPicked && rootUnreadable && !alreadyAsked
    /** The banner for the same state: it stays after the one prompt, because a declined prompt leaves no other way out. */
    fun needsBannerUnreadable(sdk: Int, granted: Boolean, folderPicked: Boolean, rootUnreadable: Boolean): Boolean =
        sdk >= 30 && !granted && folderPicked && rootUnreadable
    /** The banner shows only while the keyboard is down: with it up the terminal pane has about 4 rows and the banner would take one. */
    fun bannerVisible(sdk: Int, granted: Boolean, fsPath: String?, imeUp: Boolean): Boolean = needsBanner(sdk, granted, fsPath) && !imeUp
}

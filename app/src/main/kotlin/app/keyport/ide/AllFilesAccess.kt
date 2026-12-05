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
    /** The banner shows only while the keyboard is down: with it up the terminal pane has about 4 rows and the banner would take one. */
    fun bannerVisible(sdk: Int, granted: Boolean, fsPath: String?, imeUp: Boolean): Boolean = needsBanner(sdk, granted, fsPath) && !imeUp
}

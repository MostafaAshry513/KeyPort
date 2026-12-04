package app.keyport.ide

/** When to send the user to the all-files-access screen so the terminal can read the picked folder. */
object AllFilesAccess {
    fun shouldAsk(sdk: Int, granted: Boolean, fsPath: String?, alreadyAsked: Boolean): Boolean =
        sdk >= 30 && !granted && fsPath != null && !alreadyAsked
    fun needsBanner(sdk: Int, granted: Boolean, fsPath: String?): Boolean = sdk >= 30 && !granted && fsPath != null
    /** The banner shows only while the keyboard is down: with it up the terminal pane has about 4 rows and the banner would take one. */
    fun bannerVisible(sdk: Int, granted: Boolean, fsPath: String?, imeUp: Boolean): Boolean = needsBanner(sdk, granted, fsPath) && !imeUp
}

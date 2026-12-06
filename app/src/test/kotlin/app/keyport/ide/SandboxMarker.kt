package app.keyport.ide

/**
 * SBX: does a later test class see a static that an earlier test class wrote?
 *
 * Every cross-class result in the bisect assumes it does. Robolectric keys its sandbox on the full config, so two
 * classes with different @Config can be two classloaders, and then a marker is invisible for a reason that has
 * nothing to do with the defect. So this records the classloader identity and the process id at each write: a
 * negative visibility result is only meaningful next to a matching loader hash.
 */
object SandboxMarker {
    private val writers = LinkedHashSet<String>()
    private val loaderAtWrite = LinkedHashMap<String, String>()
    private val pidAtWrite = LinkedHashMap<String, String>()

    @JvmStatic fun loaderId(): String {
        val cl = SandboxMarker::class.java.classLoader
        return cl?.javaClass?.name + "@" + Integer.toHexString(System.identityHashCode(cl))
    }

    /** Guarded: if this fails to link the reader must print the failure, not die of NoClassDefFoundError. */
    @JvmStatic fun pid(): String = runCatching { android.os.Process.myPid().toString() }.getOrElse { "pid-unavailable:" + it::class.java.simpleName }

    @JvmStatic fun write(name: String) {
        writers.add(name)
        loaderAtWrite[name] = loaderId()
        pidAtWrite[name] = pid()
    }

    @JvmStatic fun seen(): List<String> = writers.toList()
    @JvmStatic fun loaderOf(name: String): String? = loaderAtWrite[name]
    @JvmStatic fun pidOf(name: String): String? = pidAtWrite[name]
    @JvmStatic fun line(): String =
        "MARKER now loader=" + loaderId() + " pid=" + pid() + " seen=" + seen() + " loaders=" + loaderAtWrite + " pids=" + pidAtWrite
}

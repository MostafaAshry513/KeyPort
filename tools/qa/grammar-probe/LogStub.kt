package android.util

/** Records what the app logs, so a test can prove a failure was logged rather than swallowed. */
object Log {
    val lines = ArrayList<String>()
    @JvmStatic fun d(tag: String, msg: String): Int { lines.add("D/$tag: $msg"); return 0 }
    @JvmStatic fun i(tag: String, msg: String): Int { lines.add("I/$tag: $msg"); return 0 }
    @JvmStatic fun w(tag: String, msg: String): Int { lines.add("W/$tag: $msg"); return 0 }
    @JvmStatic fun w(tag: String, msg: String, e: Throwable?): Int { lines.add("W/$tag: $msg | ${e?.javaClass?.simpleName}: ${e?.message}"); return 0 }
    @JvmStatic fun e(tag: String, msg: String): Int { lines.add("E/$tag: $msg"); return 0 }
    @JvmStatic fun e(tag: String, msg: String, e: Throwable?): Int { lines.add("E/$tag: $msg | ${e?.javaClass?.simpleName}: ${e?.message}"); return 0 }
}

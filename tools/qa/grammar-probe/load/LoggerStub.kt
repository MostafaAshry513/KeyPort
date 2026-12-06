package io.github.rosemoe.sora.util

/** Stub of sora-editor's Logger, without android.util.Log, for running the real grammar loader on a JVM. */
class Logger private constructor(private val name: String) {
    fun d(msg: String) { }
    fun d(msg: String, vararg format: Any?) { }
    fun i(msg: String) { }
    fun i(msg: String, vararg format: Any?) { }
    fun v(msg: String) { }
    fun v(msg: String, vararg format: Any?) { }
    fun w(msg: String) { }
    fun w(msg: String, vararg format: Any?) { }
    fun w(msg: String, e: Throwable?) { }
    fun w(msg: String, e: Throwable?, vararg format: Any?) { }
    fun e(msg: String) { }
    fun e(msg: String, vararg format: Any?) { }
    fun e(msg: String, e: Throwable?) { }
    fun e(msg: String, e: Throwable?, vararg format: Any?) { }
    companion object {
        private val map = HashMap<String, Logger>()
        @JvmStatic
        @Synchronized
        fun instance(name: String): Logger = map.getOrPut(name) { Logger(name) }
    }
}

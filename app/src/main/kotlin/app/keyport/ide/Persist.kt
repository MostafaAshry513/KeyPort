package app.keyport.ide

import java.io.File

/**
 * Hot-exit store. Each unsaved tab is a file `<id>.txt` keyed by a stable per-tab id, plus one manifest
 * (`manifest.tsv`) listing them. Every file and the manifest are written tmp + rename, so a kill mid-write
 * leaves the previous good copy. A copy is removed only when its tab is no longer unsaved (saved or discarded),
 * never because a file could not be reopened. Pure java.io: JVM-testable.
 */
object HotStore {
    /** Line endings of hot-exit tabs (the copy itself is LF text): "id=CRLF" per line, so a restored tab saves with the original endings. */
    fun eolEncode(m: Map<String, LineEnding>): String = m.filter { it.value != LineEnding.LF }.entries.joinToString("\n") { "${it.key}=${it.value.name}" }
    fun eolDecode(s: String?): Map<String, LineEnding> = (s ?: "").lines().mapNotNull { l ->
        val i = l.lastIndexOf('='); if (i <= 0) null else runCatching { l.substring(0, i) to LineEnding.valueOf(l.substring(i + 1)) }.getOrNull()
    }.toMap()

    data class Entry(val id: String, val uri: String, val name: String, val text: String)

    /**
     * Per-tab facts that must survive a kill: the disk mtime the text was based on, for a remote tab its server
     * path, and the charset the tab saves with. The charset is here because a tab restored without it came back
     * as UTF-8 and then uploaded a windows-1252 server file as UTF-8 with a plain "Uploaded".
     */
    data class Meta(val diskMtime: Long, val remoteMtime: Long, val remote: String?, val enc: String? = null, val bom: Boolean = false)
    fun metaEncode(m: Map<String, Meta>): String = m.entries.joinToString("\n") { (k, v) ->
        "$k\t${v.diskMtime}\t${v.remoteMtime}\t${v.remote?.replace("\n", " ") ?: ""}\t${v.enc ?: ""}\t${if (v.bom) "1" else "0"}" }
    /**
     * Reads both shapes. A meta written before the charset was stored has four fields and no charset, and that
     * is not an error: it restores as UTF-8, which is exactly what it did then, so there is no migration and an
     * old hot-exit store keeps working.
     */
    fun metaDecode(s: String?): Map<String, Meta> = (s ?: "").lines().mapNotNull { l ->
        val p = l.split("\t", limit = 6)
        if (p.size < 4) return@mapNotNull null
        p[0] to Meta(p[1].toLongOrNull() ?: 0L, p[2].toLongOrNull() ?: 0L, p[3].ifEmpty { null },
            p.getOrNull(4)?.ifEmpty { null }, p.getOrNull(5) == "1")
    }.toMap()
    /** The charset a restored tab saves with: the one hot-exit stored, or UTF-8 - what every older meta restores as. */
    fun restoredCharset(m: Meta?): String = m?.enc ?: "UTF-8"

    /**
     * The encoding a restored tab gets, or null when the tab had none stored and never had line endings recorded
     * either - in which case the tab keeps no encoding, exactly as before. This is the whole restore decision in
     * one place so it can be asserted without an Activity: after a restart the tab must save with the charset that
     * was persisted, not with UTF-8.
     */
    fun restoredEncoding(m: Meta?, eol: LineEnding?): EncodingInfo? =
        if (eol == null && m?.enc == null) null
        else EncodingInfo(restoredCharset(m), m?.bom ?: false, eol ?: LineEnding.LF, false, false, true)
    /** Stable position of a tab across restarts: its file uri, or the id of its hot copy. */
    fun orderOf(keys: List<String>, key: String): Int = keys.indexOf(key).let { if (it < 0) Int.MAX_VALUE else it }

    private const val MANIFEST = "manifest.tsv"

    private fun atomicWrite(f: File, text: String) {
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(text)
        if (!tmp.renameTo(f)) { f.delete(); if (!tmp.renameTo(f)) throw java.io.IOException("rename failed: ${f.name}") }
    }

    private fun clean(s: String) = s.replace('\t', ' ').replace('\n', ' ')

    /** Writes [entries]; returns ids that could not be written (their old copy, if any, is kept). */
    fun save(dir: File, entries: List<Entry>): List<String> {
        dir.mkdirs()
        val failed = ArrayList<String>()
        val ok = ArrayList<Entry>()
        for (e in entries) {
            try { atomicWrite(File(dir, "${e.id}.txt"), e.text); ok.add(e) } catch (_: Exception) { failed.add(e.id) }
        }
        val keep = ok.map { it.id }.toMutableSet().also { s -> failed.forEach { s.add(it) } }
        // A failed id keeps its previous manifest line, so the old copy still restores.
        val old = readManifest(dir).filter { it.first in failed }
        val lines = ok.map { "${it.id}\t${clean(it.uri)}\t${clean(it.name)}" } + old.map { "${it.first}\t${it.second}\t${it.third}" }
        try { atomicWrite(File(dir, MANIFEST), lines.joinToString("\n")) } catch (_: Exception) { return entries.map { it.id } }
        dir.listFiles()?.forEach { f ->
            if (f.name.endsWith(".txt") && f.name.removeSuffix(".txt") !in keep) f.delete()
            else if (f.name.endsWith(".tmp")) f.delete()
        }
        return failed
    }

    private fun readManifest(dir: File): List<Triple<String, String, String>> {
        val m = File(dir, MANIFEST)
        if (!m.exists()) return emptyList()
        return m.readLines().mapNotNull { l ->
            val p = l.split("\t")
            if (p.size >= 3 && p[0].isNotBlank()) Triple(p[0], p[1], p.drop(2).joinToString(" ")) else null
        }
    }

    /** All recoverable unsaved tabs. [legacyNames] is the old `hotnames` pref (position-indexed `<i>.txt`), read once for upgrades. */
    fun load(dir: File, legacyNames: String? = null): List<Entry> {
        val fromManifest = readManifest(dir).mapNotNull { (id, uri, name) ->
            val f = File(dir, "$id.txt")
            if (f.exists()) Entry(id, uri, name, f.readText()) else null
        }
        if (fromManifest.isNotEmpty() || File(dir, MANIFEST).exists()) return fromManifest
        val legacy = legacyNames?.split("\n") ?: return emptyList()
        return legacy.mapIndexedNotNull { i, line ->
            val f = File(dir, "$i.txt")
            val u = line.substringBefore("\t"); val n = line.substringAfter("\t", "")
            if (f.exists() && n.isNotBlank()) Entry("legacy$i", u, n, f.readText()) else null
        }
    }
}

/** Save verification: after writing, the provider must hand back exactly the bytes we wrote. */
object SaveVerify {
    fun matches(written: ByteArray, readBack: ByteArray?): Boolean = readBack != null && readBack.contentEquals(written)
}

/**
 * VIEW intents that arrive before session restore finished are held and opened after it, so restore cannot
 * overwrite the opened tab or the active index. The intent is only consumed once it is handed out.
 */
/** Display names of recent files, keyed by uri. Content ids ("1000000020") are not names. */
object RecentNames {
    fun put(raw: String?, uri: String, name: String): String {
        val m = LinkedHashMap<String, String>()
        (raw ?: "").lines().forEach { l -> val i = l.indexOf('\t'); if (i > 0) m[l.substring(0, i)] = l.substring(i + 1) }
        m.remove(uri); m[uri] = name.replace('\t', ' ').replace('\n', ' ')
        return m.entries.toList().takeLast(60).joinToString("\n") { it.key + "\t" + it.value }
    }
    fun get(raw: String?, uri: String): String? = (raw ?: "").lines().firstOrNull { it.startsWith("$uri\t") }?.substring(uri.length + 1)?.takeIf { it.isNotBlank() }
}

class ViewIntentQueue {
    private var restored = false
    private var pending: String? = null

    /** Returns the uri to open now, or null when it was queued (restore still running). */
    fun offer(uri: String): String? { if (!restored) { pending = uri; return null }; return uri }

    /** Called when restore is done: returns the queued uri (if any). */
    fun onRestored(): String? { restored = true; return pending.also { pending = null } }
}

/** Upload to a temp sibling, then rename over the target: an interrupted upload never truncates the real file. */
object AtomicUpload {
    interface Ops {
        fun put(path: String, bytes: ByteArray)
        fun rename(from: String, to: String)
        fun remove(path: String)
        fun exists(path: String): Boolean
        /** Overwrite [path] in place (not atomic). Used only when a temp file cannot be created next to a writable file. */
        fun putDirect(path: String, bytes: ByteArray) = put(path, bytes)
        /** True only for "no permission" style failures: a dropped connection must never trigger an in-place overwrite. */
        fun canWriteInPlace(e: Exception): Boolean = false
    }

    fun tmpName(path: String, salt: String) = "$path.kptmp.$salt"

    fun write(ops: Ops, path: String, bytes: ByteArray, salt: String = System.nanoTime().toString(36)) {
        val tmp = tmpName(path, salt)
        try {
            ops.put(tmp, bytes)
        } catch (e: Exception) {
            runCatching { ops.remove(tmp) }
            // The folder may not be writable although the file is (shared or root-owned folders): write the file in place.
            if (!ops.canWriteInPlace(e) || !ops.exists(path)) throw e
            try { ops.putDirect(path, bytes) } catch (_: Exception) { throw e }
            return
        }
        try {
            ops.rename(tmp, path)
        } catch (e: Exception) {
            // Classic SFTP rename refuses to replace an existing file: the new bytes are complete in tmp, so replacing is safe.
            if (!ops.exists(path)) { runCatching { ops.remove(tmp) }; throw e }
            ops.remove(path)
            try { ops.rename(tmp, path) } catch (e2: Exception) { throw java.io.IOException("saved as $tmp but could not replace $path: ${e2.message}") }
        }
    }
}

/** Another app changed the file since we read it. Providers without a modified time report 0 and are never in conflict. */
object ExternalChange {
    fun conflict(recorded: Long, current: Long): Boolean = recorded > 0 && current > 0 && recorded != current
}

/** Async results computed from a text snapshot are applied only if the document still holds that exact text. */
object Fresh {
    fun <T> ifUnchanged(snapshot: String, current: String, apply: () -> T): T? = if (snapshot == current) apply() else null
}

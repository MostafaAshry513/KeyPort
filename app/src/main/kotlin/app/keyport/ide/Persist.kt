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
    data class Meta(val diskMtime: Long, val remoteMtime: Long, val remote: String?, val enc: String? = null, val bom: Boolean = false,
                    val hash: String? = null, val size: Int = 0)
    fun metaEncode(m: Map<String, Meta>): String = m.entries.joinToString("\n") { (k, v) ->
        "$k\t${v.diskMtime}\t${v.remoteMtime}\t${v.remote?.replace("\n", " ") ?: ""}\t${v.enc ?: ""}\t${if (v.bom) "1" else "0"}\t${v.hash ?: ""}\t${v.size}" }
    /**
     * Reads both shapes. A meta written before the charset was stored has four fields and no charset, and that
     * is not an error: it restores as UTF-8, which is exactly what it did then, so there is no migration and an
     * old hot-exit store keeps working.
     */
    fun metaDecode(s: String?): Map<String, Meta> = (s ?: "").lines().mapNotNull { l ->
        val p = l.split("\t", limit = 8)
        if (p.size < 4) return@mapNotNull null
        p[0] to Meta(p[1].toLongOrNull() ?: 0L, p[2].toLongOrNull() ?: 0L, p[3].ifEmpty { null },
            p.getOrNull(4)?.ifEmpty { null }, p.getOrNull(5) == "1",
            // A store written before the content hash existed has six fields; its hash is UNKNOWN, not "the file as
            // it is now", because the tab's unsaved text may be based on older bytes than the file holds today.
            p.getOrNull(6)?.ifEmpty { null }, p.getOrNull(7)?.toIntOrNull() ?: 0)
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

/**
 * The labels a list of files is shown with, when two of them share a name.
 *
 * TWO FILES CALLED `app.py` ARE THE COMMON CASE ON A PHONE - one per project - and a recent list that showed the name alone gave two
 * identical rows that opened different files, with no way to tell them apart before tapping. A name that occurs once is left alone
 * (the folder is noise there); a name that occurs more than once gets its folder appended, so the row says which one it is.
 *
 * A URI the app cannot place (a remote tab, another provider) keeps its bare name: a suffix nobody can read is worse than a repeated
 * row, and the harness is told nothing it cannot act on.
 */
object RecentLabels {
    fun disambiguate(names: List<String>, folders: List<String?>): List<String> {
        val counts = names.groupingBy { it }.eachCount()
        val folderOf = names.indices.map { i -> folders.getOrNull(i)?.trimEnd('/')?.substringAfterLast('/')?.takeIf { it.isNotBlank() } }
        // ALL OF THEM OR NONE OF THEM: labelling one row of a repeated pair and not the other is worse than labelling neither - the
        // reader cannot tell whether the bare one is in the same folder as the suffixed one.
        val resolvable = names.indices.groupBy { names[it] }.filterValues { idx -> idx.all { folderOf[it] != null } }.keys
        return names.mapIndexed { i, n ->
            val f = folderOf[i]
            if ((counts[n] ?: 0) > 1 && n in resolvable && f != null) "$n  ($f)" else n
        }
    }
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

/**
 * The hash a save records, and what it is a hash OF: the bytes that went to the file, after the charset and BOM
 * decisions. Hashing the in-memory text instead would record a value that can never match a file whose bytes differ
 * from the text - a UTF-8 BOM, a CRLF line ending, a charset that is not UTF-8 - and the guard would then refuse the
 * app's own save for a new reason.
 */
object ContentHash {
    fun of(bytes: ByteArray): String {
        val d = java.security.MessageDigest.getInstance("SHA-256").digest(bytes)
        val sb = StringBuilder(d.size * 2)
        for (b in d) {
            val v = b.toInt() and 0xFF
            if (v < 16) sb.append('0')
            sb.append(Integer.toHexString(v))
        }
        return sb.toString()
    }
}

object ExternalChange {
    /**
     * What a save should do about the file on disk, decided from the file's own bytes rather than from a timestamp
     * the app does not control.
     *
     * WHY THE BYTES. Run 47760415002 refused PY4C twice, and the numbers in those refusals say the app's baseline
     * was never a witness of its own write: the read taken immediately after the write returned the value recorded
     * BEFORE it (recordedMtime == wroteMtime to the millisecond), and 22 s later the same row reported a stamp 48 s
     * and 57 s further on with no write by anyone. The provider's stamp is on a constant +7200 s offset (the device's
     * timezone) across all 18 save lines in that run, so the values are comparable and the arithmetic was fine - the
     * read-back was stale. A guard that asks "does the file still hold what I last saw?" is answered by the file's
     * contents and does not depend on when the provider decides to stamp it.
     *
     * SAVE   - the file holds the bytes this tab last saw or wrote: writing over it loses nothing.
     * REFUSE - the bytes differ: someone else changed the file. The tab keeps its text, the toast says so, and the
     *          second Ctrl+S overwrites (the caller arms that).
     * ASK    - neither side can be vouched for (a store written before the hash existed, a remote tab, a failed
     *          read) AND the timestamps disagree. Behaviourally this takes the same path as REFUSE today; it is a
     *          separate value so the log can say "we could not vouch for either side" instead of "the bytes differ".
     * UNVOUCHED - neither side can be vouched for AND at least one stamp is unknown, so there is nothing to compare at
     *          all. This used to answer SAVE, which is the one answer a data-loss path must not guess: a tab with no
     *          baseline hash on a provider that reports no stamp (a file:// uri under shared storage) wrote over
     *          whatever was there and said nothing. It refuses now, with its own toast, and the cost is one extra
     *          Ctrl+S in a rare state - the write that follows re-baselines the hash, so the next save compares bytes
     *          like any other.
     */
    enum class Verdict { SAVE, REFUSE, ASK, UNVOUCHED }

    fun decide(
        recordedHash: String?, recordedSize: Int, recordedMtime: Long,
        currentHash: String?, currentSize: Int, currentMtime: Long,
        // THE FILE'S LENGTH, BESIDE THE WINDOW'S HASH, AND CHECKED FIRST BECAUSE IT IS THE FACT A PERSON CAN READ: "the
        // file is now 14.2 MB, it was 900 KB when you opened it" says what happened, while a hash mismatch says only that
        // something did. It is also cheaper than the hash and cannot be made stale by when a provider stamps the file.
        //
        // A TRUNCATED TAB NEVER REACHES THIS PATH, and that is deliberate rather than an oversight: LargeOpen.prepare()
        // sets the policy to editable=false when the file was cut (LargeOpen.kt:39-40), LargeOpen.apply() copies it to
        // doc.readOnly (LargeOpen.kt:49), and save() returns at MainActivity.kt:4958 with "Read-only: ..." before the
        // guard is asked anything. So this length protects the case that CAN reach here - a tab opened while the file
        // fit, whose file then grows past the cap, shrinks, or is edited by someone else while the tab is open - and a
        // truncated tab is protected by being read-only, because saving a window would truncate the rest of the file.
        //
        // 0 on either side means unknown (a tab restored from a store written before this existed, or a provider that
        // hides its size), and unknown falls through to the hash comparison unchanged.
        recordedFileLength: Long = 0, currentFileLength: Long = 0,
    ): Verdict {
        if (recordedFileLength > 0 && currentFileLength > 0 && recordedFileLength != currentFileLength) {
            return Verdict.REFUSE
        }
        if (recordedHash != null && currentHash != null) {
            return if (recordedHash == currentHash && recordedSize == currentSize) Verdict.SAVE else Verdict.REFUSE
        }
        // NO HASH ON EITHER SIDE, SO THE STAMPS ARE ALL THAT IS LEFT. Two stamps that agree are evidence the file did
        // not move and still save: a tab restored from a store written before the hash existed would otherwise refuse
        // its first save on every provider that stamps its files, which is not a state worth an extra press.
        if (recordedMtime > 0 && currentMtime > 0) {
            return if (recordedMtime != currentMtime) Verdict.ASK else Verdict.SAVE
        }
        // NOTHING TO COMPARE AT ALL: at least one side reports no stamp, and neither side has bytes to vouch for. The
        // guard cannot tell whether the file moved, and the one answer it must not give on a data-loss path is SAVE.
        // It used to, and that is how a no-baseline tab on a file:// uri - which has no DocumentsContract stamp at all -
        // wrote over a file someone else had just replaced, without a word to anyone.
        return Verdict.UNVOUCHED
    }
}

/**
 * THE PHONE-LINK BRIDGE'S REFUSAL RULE, as a pure decision so it can be tested without a socket.
 *
 * A guest with Project access can send T_WRITE (LinkHost.kt:242) and overwrite a file in the open project. That is the
 * feature working as designed - and it is also a second writer racing the host's own tab, so it gets the same question
 * the save path asks: is anything of the host's about to be lost? Two ways it can be:
 *   UNSAVED - the host has that file open and dirty, so the guest's bytes would replace edits the host has not saved.
 *   CHANGED - the host has it open and clean, but the file no longer holds what that tab last read or wrote.
 *
 * AND THE ONE THING IT MUST NOT BECOME: "the bridge refuses everything". With no tab holding the file, or a tab whose
 * baseline predates the hash, there is nothing to compare and nothing of the host's to lose - the write goes ahead and
 * the link-write line records it. A missing baseline is not evidence of a conflict, and a rule that treated it as one
 * would refuse every guest write to every file the host had merely opened.
 *
 * It is not ExternalChange.decide because the shapes differ on purpose: that one has an arm and a second press, this one
 * is a single yes or no answered to a remote operator who cannot see the host's screen.
 */
object LinkWrite {
    const val UNSAVED = "unsaved"
    const val CHANGED = "changed"

    /** null when the guest may write; otherwise which of the two refusals it is. */
    fun reason(
        dirty: Boolean, recordedHash: String?, recordedSize: Int, recordedFileLength: Long,
        currentHash: String, currentSize: Int, currentFileLength: Long,
    ): String? = when {
        dirty -> UNSAVED
        recordedHash == null -> null
        recordedHash != currentHash || recordedSize != currentSize -> CHANGED
        recordedFileLength > 0 && currentFileLength > 0 && recordedFileLength != currentFileLength -> CHANGED
        else -> null
    }

    /** What the guest is told: the reason, because a guest operator cannot see the host's screen. */
    fun guestSays(reason: String): String = when (reason) {
        UNSAVED -> "!the host has unsaved changes in this file"
        else -> "!the file changed on disk since the host opened it; the host must save or revert first"
    }

    /** What the host is told on the status line: a paired device was refused, and why. */
    fun hostSays(reason: String, name: String): String = "A linked device was refused writing $name: " + when (reason) {
        UNSAVED -> "the tab has unsaved changes"
        else -> "the file changed on disk"
    }
}

/**
 * BREAKPOINTS OUTLIVE THE TAB, AND DROP THEMSELVES WHEN THE FILE MOVES.
 *
 * They used to live only on the Doc, so closing a tab, closing and reopening a folder, or restarting the app lost
 * every one of them in silence - the kind of loss a user discovers by debugging a line that is not theirs. They are
 * stored per document now, in one preferences string, and the rule for restoring them is the one the product decided:
 * a breakpoint whose file no longer holds the bytes it was set against is DROPPED, not moved. A breakpoint on the wrong
 * line stops somewhere plausible and the user debugs someone else's line; a missing breakpoint is visible and costs one
 * press to put back.
 *
 * The cap is here and only here: [MAX_FILES] documents and [MAX_LINES] lines each, oldest entry evicted first. The app
 * has one project open at a time, so this is a per-project bound in practice; a per-project key would need a project
 * identity that a local SAF folder does not have, and a bound that can be stated is worth more than one that cannot.
 */
object Breakpoints {
    const val MAX_FILES = 200
    const val MAX_LINES = 200

    /** The lines stored for one document, and the file hash they were set against (null when it was unknown). */
    class Entry(val hash: String?, val lines: List<Int>)

    /** The key a document's breakpoints are stored under: its uri, or its server path. Null when it has neither. */
    fun key(uri: String?, remote: String?): String? = when {
        uri != null -> "u:" + uri
        remote != null -> "r:" + remote
        else -> null
    }

    fun decode(raw: String?): LinkedHashMap<String, Entry> {
        val m = LinkedHashMap<String, Entry>()
        raw?.lineSequence()?.forEach { line ->
            val p = line.split('\t')
            if (p.size == 3 && p[0].isNotEmpty()) {
                val lines = p[2].split(',').mapNotNull { it.toIntOrNull() }.filter { it >= 0 }.distinct().sorted().take(MAX_LINES)
                m[p[0]] = Entry(p[1].takeIf { it != "-" }, lines)
            }
        }
        return m
    }

    fun encode(m: Map<String, Entry>): String =
        m.entries.joinToString("\n") { e -> e.key + "\t" + (e.value.hash ?: "-") + "\t" + e.value.lines.joinToString(",") }

    fun put(m: MutableMap<String, Entry>, key: String, hash: String?, lines: Collection<Int>) {
        m.remove(key)
        m[key] = Entry(hash, lines.filter { it >= 0 }.distinct().sorted().take(MAX_LINES))
        while (m.size > MAX_FILES) m.remove(m.keys.first())
    }

    /**
     * The lines to restore, or null when the entry must be dropped: the file no longer holds the bytes the breakpoints
     * were set against. A hash unknown on either side is not evidence that the file moved, so it keeps them.
     */
    fun restore(e: Entry?, contentHash: String?): List<Int>? {
        if (e == null) return null
        if (e.hash != null && contentHash != null && e.hash != contentHash) return null
        return e.lines
    }
}

/** Async results computed from a text snapshot are applied only if the document still holds that exact text. */
object Fresh {
    fun <T> ifUnchanged(snapshot: String, current: String, apply: () -> T): T? = if (snapshot == current) apply() else null
}

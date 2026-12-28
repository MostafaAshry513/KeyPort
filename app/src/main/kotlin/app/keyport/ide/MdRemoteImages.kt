package app.keyport.ide

import java.io.ByteArrayOutputStream
import java.io.InputStream

/**
 * WHAT A REMOTE PICTURE COSTS BEFORE IT IS DRAWN.
 *
 * The preview named a remote image instead of fetching it, because a fetch is a network request and a request
 * is a cost: mobile data, a battery, and a URL the reader did not type. That decision was right about the cost
 * and wrong about the answer - a README with screenshots is the most common markdown file there is, and a pane
 * that prints "not loaded in the preview" for every one of them does not show the document.
 *
 * So the cost is bounded instead of avoided: a byte cap that refuses a picture rather than downloading it, a
 * sample factor computed from the bounds before any pixels are allocated, and a cache keyed by url so scrolling
 * back over a picture does not fetch it again. What is left here is the part that can be measured without a
 * device - the arithmetic, the cap, and the eviction - because "did it draw" is a screenshot and "how much did
 * it read" is this file.
 */
sealed class RemoteImageBytes {
    class Loaded(val bytes: ByteArray) : RemoteImageBytes()

    /** Refused with the reason the reader will see, not a silent null. */
    class Refused(val why: String) : RemoteImageBytes()
}

object MdRemoteImages {

    /**
     * 8 MB. A screenshot is a few hundred KB and a photo off a CDN is one to three; a cap that is generous for
     * the real case and still bounded for the hostile one. Over the cap the picture is refused by name, which is
     * a fact the reader can act on, instead of a decode that eats the heap on a phone.
     */
    const val MAX_BYTES: Int = 8 * 1024 * 1024

    /**
     * The long edge a remote picture is decoded at: the same 1024 the pane already applies to a local file, because
     * the same picture drawn by the same code should not cost four times the heap for having arrived over http.
     * Decoding a 12 MP photo whole is ~48 MB for something at most a phone screen wide.
     */
    const val MAX_PX: Int = 1024

    /**
     * THE CACHE KEY IS THE URL AND THE SAMPLE, not the url alone. A picture asked for at one sample and served at
     * another is a picture drawn at the wrong size - blurred if it was decoded small and upscaled, or heap the
     * sample was meant to save if it was decoded whole. Two callers that want different sizes therefore get two
     * entries, and neither can be handed the other's bitmap.
     */
    fun cacheKey(url: String, sample: Int): String = "$url#$sample"

    /**
     * The power-of-two sample factor for a picture of these bounds. BitmapFactory's inSampleSize only halves, so
     * the factor is the smallest power of two that brings both edges to maxPx or under. A picture that already
     * fits is not sampled at all, and bounds that are not a picture (zero or negative, as a non-image decode
     * reports) ask for no sampling rather than dividing by it.
     */
    fun sampleFor(width: Int, height: Int, maxPx: Int = MAX_PX): Int {
        if (width <= 0 || height <= 0 || maxPx <= 0) return 1
        var sample = 1
        while (width / sample > maxPx || height / sample > maxPx) sample *= 2
        return sample
    }

    /**
     * Reads at most maxBytes from the stream the caller opens, and refuses the picture when it is bigger.
     *
     * THE CAP IS CHECKED WHILE READING, NOT AFTER: a Content-Length can lie or be absent, and a stream read to
     * its end before the size is compared is the allocation the cap exists to prevent. One byte over the cap is
     * enough to refuse, so the loop stops there instead of draining the rest.
     */
    fun read(open: () -> InputStream?, maxBytes: Int = MAX_BYTES): RemoteImageBytes {
        val input = try {
            open()
        } catch (t: Throwable) {
            return RemoteImageBytes.Refused("the download failed: ${t.message ?: t.javaClass.simpleName}")
        } ?: return RemoteImageBytes.Refused("the download opened nothing")

        return try {
            input.use { stream ->
                val out = ByteArrayOutputStream()
                val buf = ByteArray(8 * 1024)
                while (true) {
                    val n = stream.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    if (out.size() > maxBytes) {
                        return RemoteImageBytes.Refused("the picture is larger than ${maxBytes / (1024 * 1024)} MB")
                    }
                }
                val bytes = out.toByteArray()
                if (bytes.isEmpty()) RemoteImageBytes.Refused("the server sent no bytes")
                else RemoteImageBytes.Loaded(bytes)
            }
        } catch (t: Throwable) {
            RemoteImageBytes.Refused("the download failed: ${t.message ?: t.javaClass.simpleName}")
        }
    }
}

/**
 * AN LRU KEYED BY URL AND WEIGHED IN BYTES, because the thing that runs out is the heap, not the number of
 * entries: four 2 MB screenshots and forty 4 KB icons are the same count and not the same cost.
 *
 * Access order, so a picture the reader scrolled back to is not the next one evicted. An item heavier than the
 * whole cache is not stored at all - storing it would evict everything else and then be evicted by the next put,
 * which is a cache that thrashes instead of a cache that holds.
 */
class RemoteImageCache<T>(private val maxBytes: Int, private val weigh: (T) -> Int) {
    private val entries = object : LinkedHashMap<String, T>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, T>): Boolean = false
    }

    /** What the cache is holding now, so a test can assert the bound rather than trust it. */
    var heldBytes: Int = 0
        private set

    fun get(url: String): T? = entries[url]

    fun put(url: String, value: T) {
        val weight = weigh(value)
        if (weight > maxBytes) return
        entries.remove(url)?.let { heldBytes -= weigh(it) }
        entries[url] = value
        heldBytes += weight
        val it = entries.entries.iterator()
        while (heldBytes > maxBytes && it.hasNext()) {
            val eldest = it.next()
            heldBytes -= weigh(eldest.value)
            it.remove()
        }
    }

    fun size(): Int = entries.size
}

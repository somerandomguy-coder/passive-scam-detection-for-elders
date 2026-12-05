package au.pausentry.pausentry

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions

/**
 * Holds the result of ONE "Check my screen" until the app takes it.
 * The picture is read on the phone (ML Kit's bundled model, no network) and
 * recycled straight away. The words are kept in memory only, handed to the
 * Dart engine once, then dropped. If nobody takes them within a minute,
 * they are dropped anyway. Nothing here is saved, logged or sent.
 * Main thread only.
 */
object ScreenReader {
    private const val FORGET_AFTER_MS = 60_000L

    private var reading = false
    private var text: String? = null
    private var problem: String? = null
    private val waiting = mutableListOf<(String?, String?) -> Unit>()
    private val main = Handler(Looper.getMainLooper())
    private val forget = Runnable { clear() }

    /** A new check has started: forget anything older. */
    fun begin() {
        clear()
        reading = true
    }

    /** Reads the words in [bitmap], then recycles it. */
    fun read(bitmap: Bitmap) {
        reading = true
        val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        reader.process(InputImage.fromBitmap(bitmap, 0))
            .addOnSuccessListener { done(it.text.trim().ifEmpty { null }, null) }
            .addOnFailureListener { done(null, "no_words") }
            .addOnCompleteListener {
                reader.close()
                bitmap.recycle()
            }
    }

    /** The screen couldn't be captured ("no_capture"). */
    fun fail(code: String) = done(null, code)

    /**
     * Gives the words to [cb] once (waits if still reading), then forgets
     * them. Problems: "no_words", "no_capture" or "nothing" (no check ran).
     */
    fun take(cb: (text: String?, problem: String?) -> Unit) {
        when {
            reading -> waiting.add(cb)
            text != null || problem != null -> {
                val t = text
                val p = problem
                clear()
                cb(t, p ?: if (t == null) "no_words" else null)
            }
            else -> cb(null, "nothing")
        }
    }

    private fun done(t: String?, p: String?) {
        reading = false
        val problemOrEmpty = p ?: if (t == null) "no_words" else null
        if (waiting.isNotEmpty()) {
            val cbs = waiting.toList()
            clear()
            cbs.forEach { it(t, problemOrEmpty) }
            return
        }
        text = t
        problem = problemOrEmpty
        main.removeCallbacks(forget)
        main.postDelayed(forget, FORGET_AFTER_MS)
    }

    private fun clear() {
        main.removeCallbacks(forget)
        reading = false
        text = null
        problem = null
        waiting.clear()
    }
}

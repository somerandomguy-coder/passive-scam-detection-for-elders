package au.pausentry.pausentry

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

/**
 * "Read aloud" on a warning notification, without opening the app. Uses the
 * phone's own TextToSpeech (on-device voices; no network needed when an
 * offline voice is installed). Speaks only Pausentry's own sentences, never
 * the message text. Released as soon as it finishes. Main thread only.
 */
object Speaker {
    private const val UTTERANCE = "pausentry_warning"
    private val main = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var onDone: (() -> Unit)? = null

    fun speak(ctx: Context, text: String, done: () -> Unit) {
        stop()
        onDone = done
        var engine: TextToSpeech? = null
        engine = TextToSpeech(ctx.applicationContext) { status ->
            main.post {
                val t = engine ?: return@post
                if (tts !== t) {
                    // Replaced by a newer "Read aloud" or stopped meanwhile.
                    try { t.shutdown() } catch (_: Exception) {}
                    return@post
                }
                if (status != TextToSpeech.SUCCESS) {
                    finish()
                    return@post
                }
                val au = Locale.forLanguageTag("en-AU")
                if (t.isLanguageAvailable(au) >= TextToSpeech.LANG_AVAILABLE) t.language = au
                else t.language = Locale.ENGLISH
                t.setSpeechRate(0.9f) // a little slower, for clarity
                t.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) {}
                    override fun onDone(id: String?) { main.post { if (tts === t) finish() } }
                    @Deprecated("Framework callback")
                    override fun onError(id: String?) { main.post { if (tts === t) finish() } }
                })
                if (t.speak(text, TextToSpeech.QUEUE_FLUSH, null, UTTERANCE) != TextToSpeech.SUCCESS) {
                    finish()
                }
            }
        }
        tts = engine
    }

    /** Stops speaking now (e.g. the user tapped OK). */
    fun stop() = finish()

    private fun finish() {
        tts?.let {
            try {
                it.stop()
                it.shutdown()
            } catch (_: Exception) {
            }
        }
        tts = null
        val d = onDone
        onDone = null
        d?.invoke()
    }
}

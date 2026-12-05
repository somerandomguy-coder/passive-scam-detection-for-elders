package au.pausentry.pausentry

import android.app.Activity
import android.content.Intent
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * UX experiment "The Pause": helpers for the warning screens.
 *  - speak / stopSpeaking: Android's own TextToSpeech, on the phone. Only the
 *    screen's sentences (engine / template text), never the message.
 *  - askSomeone: Android's share sheet with one fixed sentence. The user
 *    picks who gets it. No message text, links or numbers are added here.
 * Nothing is stored, logged or sent by this class.
 */
class TakeoverTools(private val activity: Activity, messenger: BinaryMessenger) {
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pending: String? = null

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "speak" -> {
                    speak((call.arguments as? String).orEmpty().take(MAX_SPOKEN))
                    result.success(null)
                }
                "stopSpeaking" -> {
                    stop()
                    result.success(null)
                }
                "askSomeone" -> {
                    // Always this fixed sentence, whatever the caller sends,
                    // so message text can never be shared from here.
                    askSomeone(ASK_TEXT)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun speak(text: String) {
        if (text.isBlank()) return
        val t = tts
        if (t != null && ttsReady) {
            t.speak(text, TextToSpeech.QUEUE_FLUSH, null, UTTERANCE)
            return
        }
        pending = text
        if (t != null) return // still starting
        tts = TextToSpeech(activity) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            if (!ttsReady) return@TextToSpeech
            tts?.apply {
                val au = Locale.forLanguageTag("en-AU")
                if (setLanguage(au) < TextToSpeech.LANG_AVAILABLE) setLanguage(Locale.ENGLISH)
                setSpeechRate(0.85f) // a little slower than normal
                pending?.let { speak(it, TextToSpeech.QUEUE_FLUSH, null, UTTERANCE) }
            }
            pending = null
        }
    }

    fun stop() {
        pending = null
        tts?.stop()
    }

    fun release() {
        stop()
        tts?.shutdown()
        tts = null
        ttsReady = false
    }

    private fun askSomeone(text: String) {
        val send = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, text)
        try {
            activity.startActivity(Intent.createChooser(send, "Ask someone you trust"))
        } catch (_: Exception) {
            // No app can share text: nothing to do.
        }
    }

    companion object {
        const val CHANNEL = "au.pausentry/takeover"
        private const val UTTERANCE = "pausentry_warning"
        private const val MAX_SPOKEN = 2_000
        /** Same as kAskSomeoneText in lib/ui/takeover/takeover_api.dart. */
        private const val ASK_TEXT =
            "Pausentry warned me about a message that may be a scam. Can you help me check it?"
    }
}

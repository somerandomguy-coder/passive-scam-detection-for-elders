package au.pausentry.pausentry

import android.content.Intent
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * The small chat panel that opens when the user taps Pausentry's bubble.
 *
 * A second FlutterActivity running its own Dart entrypoint, `bubbleMain`
 * (lib/main.dart). DECISION: a separate activity, not MainActivity with a
 * compact route, because a bubble activity must be documentLaunchMode
 * "always" + allowEmbedded, which would break MainActivity as the launcher
 * (singleTop, share target, full-screen STOP over the lock screen).
 *
 * It shows engine sentences only, and only if the secret token matches
 * (so another app can't make this panel display its text). Read aloud
 * uses Android's TextToSpeech: on the phone, no new package.
 */
class BubbleActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingSpeech: String? = null

    override fun getDartEntrypointFunctionName(): String = "bubbleMain"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPayload" -> result.success(payload(intent))
                "speak" -> {
                    speak((call.arguments as? String).orEmpty())
                    result.success(null)
                }
                "stopSpeaking" -> {
                    pendingSpeech = null
                    tts?.stop()
                    result.success(null)
                }
                "openFullCheck" -> {
                    openFullCheck(call.arguments == true)
                    result.success(null)
                }
                "done" -> {
                    // Removing the notification removes the bubble.
                    PausentryBubble.cancel(this)
                    result.success(null)
                    finish()
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        channel?.invokeMethod("payloadChanged", payload(intent))
    }

    /** Engine sentences only, and only from our own bubble (token). */
    private fun payload(i: Intent?): Map<String, Any?>? {
        if (i == null || !MessageCheckNotifications.hasValidToken(this, i)) return null
        val p = MessageCheckNotifications.readAlertPayload(this, i) ?: return null
        p["practice"] = i.getBooleanExtra(PausentryBubble.EXTRA_PRACTICE, false)
        return p
    }

    /** "Open Pausentry": the full warning screen in the main app. */
    private fun openFullCheck(acted: Boolean) {
        val src = intent ?: return
        val practice = src.getBooleanExtra(PausentryBubble.EXTRA_PRACTICE, false)
        val i = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            src.extras?.let { putExtras(it) }
            putExtra(MessageCheckNotifications.EXTRA_ACTED, acted)
            if (practice) putExtra(MessageCheckNotifications.EXTRA_OPEN,
                MessageCheckNotifications.OPEN_SETTINGS)
        }
        startActivity(i)
    }

    private fun speak(text: String) {
        if (text.isBlank()) return
        val engine = tts
        if (engine != null && ttsReady) {
            say(engine, text)
            return
        }
        pendingSpeech = text
        if (engine != null) return
        tts = TextToSpeech(this) { status ->
            val t = tts ?: return@TextToSpeech
            ttsReady = status == TextToSpeech.SUCCESS
            if (!ttsReady) {
                done()
                return@TextToSpeech
            }
            for (loc in listOf(Locale("en", "AU"), Locale.UK, Locale.getDefault())) {
                if (t.setLanguage(loc) >= TextToSpeech.LANG_AVAILABLE) break
            }
            t.setSpeechRate(0.9f) // a little slower, calmer
            t.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {}
                override fun onDone(utteranceId: String?) = done()
                @Deprecated("Framework callback")
                override fun onError(utteranceId: String?) = done()
            })
            pendingSpeech?.let { say(t, it) }
            pendingSpeech = null
        }
    }

    private fun say(t: TextToSpeech, text: String) {
        t.speak(text, TextToSpeech.QUEUE_FLUSH, Bundle(), "pausentry_bubble")
    }

    private fun done() {
        runOnUiThread { channel?.invokeMethod("speechDone", null) }
    }

    override fun onStop() {
        super.onStop()
        tts?.stop() // collapsing the bubble stops reading
    }

    override fun onDestroy() {
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }

    companion object {
        const val CHANNEL = "au.pausentry/bubble"
    }
}

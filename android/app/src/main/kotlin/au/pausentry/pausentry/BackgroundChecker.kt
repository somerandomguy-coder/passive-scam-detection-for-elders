package au.pausentry.pausentry

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Runs Pausentry's real Dart engine in the background (a headless Flutter
 * engine, `backgroundMain` in lib/main.dart), so every new message is
 * checked with the full rules and fact checks, without the user doing
 * anything. Text goes to Dart in memory, inside this app's process only.
 * The reply holds only engine/template sentences, never the message text.
 * Main thread only (NotificationListenerService callbacks are).
 */
object BackgroundChecker {
    private const val CHANNEL = "au.pausentry/background"
    private const val TIMEOUT_MS = 8_000L

    /** Engine/template sentences for one message. */
    data class Result(
        val band: String,
        val headline: String,
        val reasons: List<String>,
        val action: String?,
        val actedHeadline: String?,
        val actedSteps: List<String>,
    )

    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private val waiting = ArrayDeque<() -> Unit>()
    private val main = Handler(Looper.getMainLooper())

    private fun start(ctx: Context) {
        if (engine != null) return
        val app = ctx.applicationContext
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)
        val e = FlutterEngine(app)
        val ch = MethodChannel(e.dartExecutor.binaryMessenger, CHANNEL)
        ch.setMethodCallHandler { call, result ->
            if (call.method == "ready") {
                ready = true
                while (waiting.isNotEmpty()) waiting.removeFirst().invoke()
            }
            result.success(null)
        }
        engine = e
        channel = ch
        e.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "backgroundMain"))
    }

    /**
     * Checks [text] with the real engine. [done] gets null if the engine
     * isn't available or too slow; the caller then falls back to demo rules.
     */
    fun check(ctx: Context, text: String, isSms: Boolean, done: (Result?) -> Unit) {
        var finished = false
        fun finish(r: Result?) {
            if (finished) return
            finished = true
            done(r)
        }
        main.postDelayed({ finish(null) }, TIMEOUT_MS)
        try {
            start(ctx)
        } catch (_: Exception) {
            finish(null)
            return
        }
        val send = {
            channel?.invokeMethod("check",
                mapOf("text" to text, "channel" to if (isSms) "sms" else "chat"),
                object : MethodChannel.Result {
                    override fun success(r: Any?) = finish(parse(r))
                    override fun error(code: String, msg: String?, details: Any?) = finish(null)
                    override fun notImplemented() = finish(null)
                }) ?: finish(null)
        }
        if (ready) send() else waiting.addLast(send)
    }

    private fun parse(r: Any?): Result? {
        val m = r as? Map<*, *> ?: return null
        val band = m["band"] as? String ?: return null
        val headline = m["headline"] as? String ?: return null
        fun list(k: String) = (m[k] as? List<*>)?.filterIsInstance<String>() ?: emptyList()
        return Result(band, headline, list("reasons"), m["action"] as? String,
            m["actedHeadline"] as? String, list("actedSteps"))
    }
}

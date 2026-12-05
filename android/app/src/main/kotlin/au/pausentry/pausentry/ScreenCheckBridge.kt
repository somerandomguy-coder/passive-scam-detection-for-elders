package au.pausentry.pausentry

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.app.StatusBarManager
import android.content.ComponentName
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * The app side of "Check my screen" (channel au.pausentry/screen_check):
 * setting up the tile and the helper notification, handing the words read
 * from the screen to Dart once, leaving the app, and reading a verdict
 * aloud with the phone's own voice. No message text is stored or logged.
 */
class ScreenCheckBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, CHANNEL)
    private var pendingHelper: MethodChannel.Result? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var toSay: String? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getSetup" -> result.success(setup())
                "setHelper" -> setHelper(call.arguments == true, result)
                "addTile" -> addTile(result)
                "takeScreenText" -> ScreenReader.take { text, problem ->
                    result.success(mapOf("text" to text, "problem" to problem))
                }
                "leaveApp" -> {
                    activity.moveTaskToBack(true)
                    result.success(null)
                }
                "speak" -> {
                    speak(call.arguments as? String ?: "")
                    result.success(null)
                }
                "stopSpeaking" -> {
                    stopSpeaking()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun setup(): Map<String, Any?> = mapOf(
        "supported" to true,
        "helperOn" to ScreenCheckHelper.isShowing(activity),
        "canAddTile" to (Build.VERSION.SDK_INT >= 33),
        "tileAdded" to ScreenCheckHelper.prefs(activity)
            .getBoolean(ScreenCheckHelper.TILE_ADDED, false),
    )

    private fun setHelper(on: Boolean, result: MethodChannel.Result) {
        if (!on) {
            ScreenCheckHelper.hide(activity)
            result.success(setup())
            return
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED) {
            pendingHelper?.success(setup())
            pendingHelper = result
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
            return
        }
        showHelper()
        result.success(setup())
    }

    private fun showHelper() {
        val nm = activity.getSystemService(NotificationManager::class.java)
        if (nm.areNotificationsEnabled()) ScreenCheckHelper.show(activity)
    }

    /** Returns true if it handled the result. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQ_NOTIFY) return false
        val r = pendingHelper ?: return true
        pendingHelper = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) showHelper()
        r.success(setup())
        return true
    }

    /** Android 13+: Android's own "Add tile?" prompt, one tap for the user. */
    private fun addTile(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) {
            result.success("unsupported")
            return
        }
        var answered = false
        try {
            activity.getSystemService(StatusBarManager::class.java).requestAddTileService(
                ComponentName(activity, ScreenCheckTile::class.java),
                "Is this a scam?",
                Icon.createWithResource(activity, R.drawable.ic_stat_pausentry),
                activity.mainExecutor,
            ) { code ->
                if (answered) return@requestAddTileService
                answered = true
                val added = code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED ||
                    code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED
                if (added) {
                    ScreenCheckHelper.prefs(activity).edit()
                        .putBoolean(ScreenCheckHelper.TILE_ADDED, true).apply()
                }
                result.success(when (code) {
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "added"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "already"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "not_added"
                    else -> "failed"
                })
            }
        } catch (_: Exception) {
            if (!answered) result.success("failed")
        }
    }

    // ---------- Read aloud (the phone's own voice, engine sentences only) ----------

    private fun speak(text: String) {
        if (text.isBlank()) return
        val t = tts
        if (t != null && ttsReady) {
            t.speak(text, TextToSpeech.QUEUE_FLUSH, null, "verdict")
            return
        }
        toSay = text
        if (t != null) return
        tts = TextToSpeech(activity) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            if (ttsReady) {
                tts?.language = Locale("en", "AU")
                tts?.setSpeechRate(0.9f)
                toSay?.let { tts?.speak(it, TextToSpeech.QUEUE_FLUSH, null, "verdict") }
            }
            toSay = null
        }
    }

    fun stopSpeaking() {
        toSay = null
        tts?.stop()
    }

    fun release() {
        tts?.shutdown()
        tts = null
        ttsReady = false
    }

    companion object {
        const val CHANNEL = "au.pausentry/screen_check"
        private const val REQ_NOTIFY = 7501
    }
}

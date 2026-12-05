package au.pausentry.pausentry

import android.Manifest
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var launchPayload: Map<String, Any?>? = null
    private var inputs: InputTools? = null

    private val listener by lazy { ComponentName(this, MessageCheckService::class.java) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        launchPayload = payloadOf(intent)
        showOverLockScreenIfAlert(intent)
        inputs = InputTools(this, flutterEngine.dartExecutor.binaryMessenger)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        MessageChecks.onChanged = { runOnUiThread { ch.invokeMethod("stateChanged", null) } }
        // Make sure the evening summary alarm exists (e.g. after an update).
        DailySummary.sync(this)
        ch.setMethodCallHandler { call, result ->
            val prefs = MessageCheckPrefs(this)
            when (call.method) {
                "getStatus" -> result.success(status())
                "takeLaunchPayload" -> {
                    result.success(launchPayload)
                    launchPayload = null
                }
                "openAccessSettings" -> {
                    openAccessSettings()
                    result.success(null)
                }
                "requestPostNotifications" -> requestPostNotifications(result)
                "alertClosed" -> {
                    leaveLockScreen()
                    result.success(null)
                }
                "setEnabled" -> {
                    val on = call.arguments as Boolean
                    if (on) {
                        prefs.enabled = true
                        prefs.paused = false
                        if (accessGranted()) NotificationListenerService.requestRebind(listener)
                        MessageCheckNotifications.refreshStatus(this)
                        DailySummary.sync(this)
                    } else {
                        MessageChecks.apply(this, StatusActionReceiver.TURN_OFF)
                    }
                    result.success(status())
                }
                "setPaused" -> {
                    MessageChecks.apply(this,
                        if (call.arguments as Boolean) StatusActionReceiver.PAUSE
                        else StatusActionReceiver.RESUME)
                    result.success(status())
                }
                "setSummary" -> {
                    prefs.summaryOn = call.arguments as Boolean
                    DailySummary.sync(this)
                    result.success(status())
                }
                "showSummaryNow" -> {
                    // Trial: lets testers see the evening summary straight away.
                    DailySummary.show(this, force = true)
                    result.success(null)
                }
                "setApps" -> {
                    @Suppress("UNCHECKED_CAST")
                    val apps = (call.arguments as List<String>)
                        .filter { it in MessageCheckPrefs.KNOWN_APPS }.toSet()
                    prefs.apps = apps
                    result.success(status())
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        showOverLockScreenIfAlert(intent)
        payloadOf(intent)?.let { channel?.invokeMethod("openPayload", it) }
    }

    /**
     * A full-screen scam warning may open us while the phone is locked: show
     * the warning over the lock screen and wake the screen. Only for that
     * case, and undone when we leave (see onStop), so Pausentry is never
     * left usable over the lock screen.
     */
    private fun showOverLockScreenIfAlert(i: Intent?) {
        if (i?.getStringExtra(MessageCheckNotifications.EXTRA_OPEN) !=
            MessageCheckNotifications.OPEN_ALERT) return
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
    }

    /** Stop showing over the lock screen; if locked, the lock screen returns. */
    private fun leaveLockScreen() {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        }
    }

    override fun onStop() {
        super.onStop()
        leaveLockScreen()
        inputs?.release() // never keep the microphone in the background
    }

    @Deprecated("Framework callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (inputs?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onResume() {
        super.onResume()
        // The user may have changed Notification access in Settings.
        channel?.invokeMethod("stateChanged", null)
    }

    private fun status(): Map<String, Any?> {
        val prefs = MessageCheckPrefs(this)
        return mapOf(
            "accessGranted" to accessGranted(),
            "notificationsAllowed" to notificationsAllowed(),
            "fullScreenAllowed" to InputTools.canFullScreen(this),
            "enabled" to prefs.enabled,
            "paused" to prefs.paused,
            "apps" to prefs.apps.toList(),
            "summaryOn" to prefs.summaryOn,
            // Numbers only: what Home shows as "Today: ...".
            "today" to prefs.today().let {
                mapOf("checked" to it.checked, "stop" to it.stop,
                    "check" to it.check, "unreadable" to it.unreadable)
            },
            "knownApps" to MessageCheckPrefs.KNOWN_APPS.map { (id, label) ->
                mapOf("id" to id, "label" to label)
            },
        )
    }

    private fun accessGranted(): Boolean {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        return if (Build.VERSION.SDK_INT >= 27) {
            nm.isNotificationListenerAccessGranted(listener)
        } else {
            Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
                ?.contains(listener.flattenToString()) == true
        }
    }

    private fun notificationsAllowed(): Boolean =
        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).areNotificationsEnabled()

    private fun openAccessSettings() {
        val detail = if (Build.VERSION.SDK_INT >= 30) {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                    listener.flattenToString())
        } else null
        try {
            startActivity(detail ?: Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        } catch (_: Exception) {
            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        }
    }

    private fun requestPostNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED) {
            result.success(notificationsAllowed())
            return
        }
        pendingPermission = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
    }

    @Deprecated("Framework callback")
    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (inputs?.onRequestPermissionsResult(requestCode, grantResults) == true) return
        if (requestCode == REQ_NOTIFY) {
            pendingPermission?.success(notificationsAllowed())
            pendingPermission = null
        }
    }

    /** What a tapped Pausentry notification asked to open. Never message text. */
    private fun payloadOf(i: Intent?): Map<String, Any?>? {
        if (i == null) return null
        // Text the user chose to send us: "Check with Pausentry" in the
        // text-selection menu, or Share -> Pausentry. Held in memory only.
        val shared = when (i.action) {
            Intent.ACTION_PROCESS_TEXT ->
                i.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString()
            Intent.ACTION_SEND ->
                if (i.type?.startsWith("text/") == true)
                    i.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() else null
            else -> null
        }
        if (!shared.isNullOrBlank()) {
            return mapOf("open" to MessageCheckNotifications.OPEN_SHARED,
                "sharedText" to shared.take(MAX_SHARED))
        }

        val open = i.getStringExtra(MessageCheckNotifications.EXTRA_OPEN) ?: return null
        val payload = mutableMapOf<String, Any?>(
            "open" to open,
            "ruleIds" to i.getStringArrayExtra(MessageCheckNotifications.EXTRA_RULE_IDS)?.toList(),
            "band" to i.getStringExtra(MessageCheckNotifications.EXTRA_BAND),
            "appLabel" to i.getStringExtra(MessageCheckNotifications.EXTRA_APP_LABEL),
            "acted" to i.getBooleanExtra(MessageCheckNotifications.EXTRA_ACTED, false),
        )
        // Engine sentences only from our own warnings (secret token).
        val token = i.getStringExtra(MessageCheckNotifications.EXTRA_TOKEN)
        if (token != null && token == MessageCheckPrefs(this).token) {
            payload["headline"] = i.getStringExtra(MessageCheckNotifications.EXTRA_HEADLINE)
            payload["reasons"] = i.getStringArrayExtra(MessageCheckNotifications.EXTRA_REASONS)?.toList()
            payload["action"] = i.getStringExtra(MessageCheckNotifications.EXTRA_ACTION)
            payload["actedHeadline"] = i.getStringExtra(MessageCheckNotifications.EXTRA_ACTED_HEADLINE)
            payload["actedSteps"] = i.getStringArrayExtra(MessageCheckNotifications.EXTRA_ACTED_STEPS)?.toList()
        }
        return payload.also {
            // Tapping a button doesn't auto-dismiss, so clear the warning here.
            val id = i.getIntExtra(MessageCheckNotifications.EXTRA_NOTIFICATION_ID, -1)
            if (id >= 0) MessageCheckNotifications.cancel(this, id)
        }
    }

    companion object {
        const val CHANNEL = "au.pausentry/message_checks"
        private const val REQ_NOTIFY = 4201
        private const val MAX_SHARED = 5_000
    }
}

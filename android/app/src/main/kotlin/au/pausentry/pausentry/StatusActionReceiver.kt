package au.pausentry.pausentry

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Pause / Resume / Turn off buttons on the status notification. */
class StatusActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val what = intent.action ?: return
        if (what == DISMISS_WARNING) {
            // "I won't reply" on a STOP warning: clear it. Nothing else.
            val id = intent.getIntExtra(MessageCheckNotifications.EXTRA_NOTIFICATION_ID, -1)
            if (id >= 0) MessageCheckNotifications.cancel(context, id)
            return
        }
        MessageChecks.apply(context, what)
    }

    companion object {
        const val PAUSE = "au.pausentry.pausentry.PAUSE_CHECKS"
        const val RESUME = "au.pausentry.pausentry.RESUME_CHECKS"
        const val TURN_OFF = "au.pausentry.pausentry.TURN_OFF_CHECKS"
        const val DISMISS_WARNING = "au.pausentry.pausentry.DISMISS_WARNING"
    }
}

/** One place that changes message-check state, used by the app and the notification. */
object MessageChecks {
    /** Called whenever state changes, so an open app screen can refresh. */
    @Volatile var onChanged: (() -> Unit)? = null

    fun apply(ctx: Context, what: String) {
        val prefs = MessageCheckPrefs(ctx)
        when (what) {
            StatusActionReceiver.PAUSE -> prefs.paused = true
            StatusActionReceiver.RESUME -> prefs.paused = false
            StatusActionReceiver.TURN_OFF -> {
                prefs.enabled = false
                prefs.paused = false
                // Ask Android to disconnect our listener now. Full removal of
                // Notification access is done by the user in Settings.
                MessageCheckService.instance?.disconnect()
            }
        }
        MessageCheckNotifications.refreshStatus(ctx)
        onChanged?.invoke()
    }
}

package au.pausentry.pausentry

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Pause / Resume / Turn off buttons on the status notification. */
class StatusActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        MessageChecks.apply(context, intent.action ?: return)
    }

    companion object {
        const val PAUSE = "au.pausentry.pausentry.PAUSE_CHECKS"
        const val RESUME = "au.pausentry.pausentry.RESUME_CHECKS"
        const val TURN_OFF = "au.pausentry.pausentry.TURN_OFF_CHECKS"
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
        DailySummary.sync(ctx)
        onChanged?.invoke()
    }
}

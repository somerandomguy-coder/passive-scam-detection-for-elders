package au.pausentry.pausentry

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent

/**
 * Pausentry's own notifications for message checks:
 *  - STATUS: an ongoing "Message checks are on / paused" notification with
 *    Pause/Resume and Turn off buttons, so the active state is always visible.
 *  - ALERT: "This message looks like a scam. Tap to see why." It never
 *    contains the message text; tapping opens the verdict in Pausentry.
 * No drawing over other apps.
 */
object MessageCheckNotifications {
    private const val STATUS_CHANNEL = "message_checks_status"
    private const val ALERT_CHANNEL = "message_checks_alerts"
    const val STATUS_ID = 1001

    const val EXTRA_OPEN = "pausentry_open"
    const val OPEN_SETTINGS = "message_checks"
    const val OPEN_ALERT = "alert"
    const val EXTRA_RULE_IDS = "pausentry_rule_ids"
    const val EXTRA_BAND = "pausentry_band"
    const val EXTRA_APP_LABEL = "pausentry_app_label"

    private fun nm(ctx: Context) =
        ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun ensureChannels(ctx: Context) {
        val nm = nm(ctx)
        nm.createNotificationChannel(
            NotificationChannel(STATUS_CHANNEL, "Message checks status",
                NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shows when message checks are on or paused."
                setShowBadge(false)
            })
        nm.createNotificationChannel(
            NotificationChannel(ALERT_CHANNEL, "Scam warnings",
                NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Warns you when a message looks like a scam."
            })
    }

    /** Shows, updates or removes the status notification to match prefs. */
    fun refreshStatus(ctx: Context) {
        val prefs = MessageCheckPrefs(ctx)
        if (!prefs.enabled) {
            nm(ctx).cancel(STATUS_ID)
            return
        }
        ensureChannels(ctx)
        val paused = prefs.paused
        val b = Notification.Builder(ctx, STATUS_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(if (paused) "Message checks are paused" else "Message checks are on")
            .setContentText(
                if (paused) "Pausentry is not checking your messages."
                else "Pausentry checks new messages on this phone. Nothing is saved.")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openApp(ctx, OPEN_SETTINGS, 1))
            .addAction(Notification.Action.Builder(null,
                if (paused) "Resume" else "Pause",
                action(ctx, if (paused) StatusActionReceiver.RESUME else StatusActionReceiver.PAUSE, 2)
            ).build())
            .addAction(Notification.Action.Builder(null, "Turn off",
                action(ctx, StatusActionReceiver.TURN_OFF, 3)).build())
        nm(ctx).notify(STATUS_ID, b.build())
    }

    fun postAlert(ctx: Context, match: DemoRules.Match, appLabel: String, requestCode: Int) {
        ensureChannels(ctx)
        val stop = match.band == "STOP" || match.band == "PROTECT"
        val title = if (stop) "STOP. A message looks like a scam" else "CHECK this message first"
        val intent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_OPEN, OPEN_ALERT)
            putExtra(EXTRA_RULE_IDS, match.ruleIds.toTypedArray())
            putExtra(EXTRA_BAND, match.band)
            putExtra(EXTRA_APP_LABEL, appLabel)
        }
        val pi = PendingIntent.getActivity(ctx, 10_000 + requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = Notification.Builder(ctx, ALERT_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle(title)
            .setContentText("A new message in $appLabel. Tap to see why. (Simulated check)")
            .setCategory(Notification.CATEGORY_RECOMMENDATION)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm(ctx).notify(20_000 + (requestCode and 0xffff), n)
    }

    private fun openApp(ctx: Context, open: String, code: Int): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_OPEN, open)
        }
        return PendingIntent.getActivity(ctx, code, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun action(ctx: Context, what: String, code: Int): PendingIntent {
        val i = Intent(ctx, StatusActionReceiver::class.java).setAction(what)
        return PendingIntent.getBroadcast(ctx, code, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}

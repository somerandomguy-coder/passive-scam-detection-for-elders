package au.pausentry.pausentry

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences

/**
 * The opt-in "Check my screen" button that sits quietly in the
 * notification shade (Quick Settings tiles are hard to find). Tapping the
 * notification or its button starts one screen check. It never alerts,
 * makes no sound and holds no message text.
 */
object ScreenCheckHelper {
    private const val CHANNEL = "screen_check_button"
    private const val NOTIFICATION_ID = 7302
    const val TILE_ADDED = "tile_added"

    fun prefs(ctx: Context): SharedPreferences =
        ctx.getSharedPreferences("screen_check", Context.MODE_PRIVATE)

    fun isShowing(ctx: Context): Boolean =
        ctx.getSystemService(NotificationManager::class.java)
            .activeNotifications.any { it.id == NOTIFICATION_ID }

    fun show(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL,
            "Check my screen button", NotificationManager.IMPORTANCE_LOW).apply {
            description = "A quiet button to check the message on your screen."
            setShowBadge(false)
            setSound(null, null)
        })
        val pi = PendingIntent.getActivity(ctx, 7303,
            Intent(ctx, ScreenCheckActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setContentTitle("Is this a scam?")
            .setContentText("Open the message, then tap here.")
            .setContentIntent(pi)
            .addAction(Notification.Action.Builder(null, "Check my screen", pi).build())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .build()
        nm.notify(NOTIFICATION_ID, n)
    }

    fun hide(ctx: Context) =
        ctx.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
}

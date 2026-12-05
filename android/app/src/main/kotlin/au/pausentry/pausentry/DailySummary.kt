package au.pausentry.pausentry

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.json.JSONObject
import java.util.Calendar

/**
 * "Set and forget": a gentle evening notification, "Pausentry today", built
 * from today's counts only (never a message, sender or link). Wording comes
 * from assets/data/templates/daily_summary.en-AU.json, the same file the app
 * uses (lib/ui/zero_ui/daily_summary.dart), and never says "safe".
 *
 * Scheduled with AlarmManager.setInexactRepeating (no exact-alarm
 * permission, no WorkManager dependency): Android may shift it a little to
 * save battery, which is fine for a summary.
 */
object DailySummary {
    private const val CHANNEL = "daily_summary"
    const val NOTIFICATION_ID = 1002
    /** Around 6 pm local time. */
    private const val HOUR = 18
    /** If Android delivers very late (after this hour) or early, skip that day. */
    private val SHOW_HOURS = 17..22
    private const val ASSET = "flutter_assets/assets/data/templates/daily_summary.en-AU.json"

    const val ACTION_SHOW = "au.pausentry.pausentry.SHOW_DAILY_SUMMARY"
    const val ACTION_SUMMARY_OFF = "au.pausentry.pausentry.DAILY_SUMMARY_OFF"

    @Volatile private var root: JSONObject? = null

    private fun section(ctx: Context, name: String): JSONObject? = try {
        (root ?: JSONObject(ctx.assets.open(ASSET).bufferedReader().use { it.readText() })
            .also { root = it }).getJSONObject(name)
    } catch (_: Exception) {
        null
    }

    private fun copy(ctx: Context) = section(ctx, "summary")

    /** "Today: 14 messages checked · 1 warning". Mirrors homeLine() in daily_summary.dart. */
    fun homeLine(ctx: Context, t: MessageCheckPrefs.Today): String? {
        val c = section(ctx, "home") ?: return null
        fun n(base: String, count: Int) = when (count) {
            0 -> c.getString("${base}_none")
            1 -> c.getString("${base}_one")
            else -> c.getString("${base}_many").replace("{n}", "$count")
        }
        return c.getString("prefix") + n("checked", t.checked) + " · " + n("warnings", t.warnings)
    }

    /** Title and body for [t]. Mirrors summaryLines() in daily_summary.dart. */
    fun text(ctx: Context, t: MessageCheckPrefs.Today, paused: Boolean): Pair<String, String>? {
        val c = copy(ctx) ?: return null
        fun s(key: String) = c.getString(key)
        fun n(base: String, count: Int) =
            (if (count == 1) s("${base}_one") else s("${base}_many")).replace("{n}", "$count")
        val lines = mutableListOf<String>()
        if (paused) {
            if (t.checked > 0) lines += n("checked", t.checked)
            lines += s("paused")
            if (t.unreadable > 0) lines += n("unreadable", t.unreadable)
            return s("title_paused") to lines.joinToString(" ")
        }
        if (t.checked == 0 && t.unreadable == 0) {
            lines += s("none_checked")
        } else {
            if (t.checked > 0) lines += n("checked", t.checked)
            if (t.warnings == 0) {
                if (t.checked > 0) lines += s("quiet")
            } else {
                if (t.stop > 0) lines += n("stop", t.stop)
                if (t.check > 0) lines += n("check", t.check)
                lines += s("after_warning")
            }
            if (t.unreadable > 0) lines += n("unreadable", t.unreadable)
        }
        return s("title") to lines.joinToString(" ")
    }

    private fun alarmIntent(ctx: Context): PendingIntent =
        PendingIntent.getBroadcast(ctx, 0,
            Intent(ctx, DailySummaryReceiver::class.java).setAction(ACTION_SHOW),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /** Schedules (or cancels) the daily alarm to match the user's choices. */
    fun sync(ctx: Context) {
        val prefs = MessageCheckPrefs(ctx)
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = alarmIntent(ctx)
        am.cancel(pi)
        if (!prefs.enabled || !prefs.summaryOn) {
            cancelShown(ctx)
            return
        }
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, HOUR)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        am.setInexactRepeating(AlarmManager.RTC_WAKEUP, next.timeInMillis,
            AlarmManager.INTERVAL_DAY, pi)
    }

    fun cancelShown(ctx: Context) =
        (ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .cancel(NOTIFICATION_ID)

    /** Posts the summary now (if checks and the summary are on). */
    fun show(ctx: Context, force: Boolean = false) {
        val prefs = MessageCheckPrefs(ctx)
        if (!prefs.enabled || !prefs.summaryOn) return
        if (!force && Calendar.getInstance().get(Calendar.HOUR_OF_DAY) !in SHOW_HOURS) return
        val (title, body) = text(ctx, prefs.today(), prefs.paused) ?: return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "Evening summary",
                NotificationManager.IMPORTANCE_LOW).apply {
                description = "Once a day: how many messages Pausentry checked. Counts only."
                setShowBadge(false)
            })
        val open = PendingIntent.getActivity(ctx, 90_001,
            Intent(ctx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val b = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setColor(0xFF1F4E79.toInt())
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setSubText("Pausentry · trial")
            .setCategory(Notification.CATEGORY_STATUS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setContentIntent(open)
        if (prefs.paused) {
            b.addAction(Notification.Action.Builder(null, "Resume",
                PendingIntent.getBroadcast(ctx, 90_002,
                    Intent(ctx, StatusActionReceiver::class.java)
                        .setAction(StatusActionReceiver.RESUME),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build())
        }
        b.addAction(Notification.Action.Builder(null, "Stop these summaries",
            PendingIntent.getBroadcast(ctx, 90_003,
                Intent(ctx, DailySummaryReceiver::class.java).setAction(ACTION_SUMMARY_OFF),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build())
        nm.notify(NOTIFICATION_ID, b.build())
    }
}

/** The evening alarm, "Stop these summaries", and re-scheduling after a restart or update. */
class DailySummaryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            DailySummary.ACTION_SHOW -> DailySummary.show(context)
            DailySummary.ACTION_SUMMARY_OFF -> {
                MessageCheckPrefs(context).summaryOn = false
                DailySummary.sync(context)
                MessageChecks.onChanged?.invoke()
            }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                DailySummary.sync(context)
                MessageCheckNotifications.refreshStatus(context)
            }
        }
    }
}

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
    // v2: channel settings (vibration) can't change once created, so new id.
    private const val ALERT_CHANNEL = "scam_warnings_v2"
    private const val OLD_ALERT_CHANNEL = "message_checks_alerts"
    private const val UNREADABLE_CHANNEL = "unreadable_messages"
    private const val CHECK_CHANNEL = "check_messages"
    const val STATUS_ID = 1001
    private const val UNREADABLE_ID_BASE = 3000
    const val EXTRA_NOTIFICATION_ID = "pausentry_notification_id"

    const val EXTRA_OPEN = "pausentry_open"
    const val OPEN_SETTINGS = "message_checks"
    const val OPEN_ALERT = "alert"
    const val EXTRA_RULE_IDS = "pausentry_rule_ids"
    const val EXTRA_BAND = "pausentry_band"
    const val EXTRA_APP_LABEL = "pausentry_app_label"
    const val EXTRA_ACTED = "pausentry_acted"
    const val EXTRA_TOKEN = "pausentry_token"
    const val EXTRA_HEADLINE = "pausentry_headline"
    const val EXTRA_REASONS = "pausentry_reasons"
    const val EXTRA_ACTION = "pausentry_action"
    const val EXTRA_ACTED_HEADLINE = "pausentry_acted_headline"
    const val EXTRA_ACTED_STEPS = "pausentry_acted_steps"
    const val EXTRA_SHARED_TEXT = "pausentry_shared_text"
    const val OPEN_SHARED = "shared"
    const val OPEN_PASTE = "paste"

    /** Band colours, same as lib/ui/band_style.dart borders. Never green. */
    private const val STOP_COLOR = 0xFFB34700.toInt()
    private const val CHECK_COLOR = 0xFF8A6100.toInt()
    private val VIBRATE = longArrayOf(0, 400, 200, 400)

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
        nm.deleteNotificationChannel(OLD_ALERT_CHANNEL)
        nm.createNotificationChannel(
            NotificationChannel(ALERT_CHANNEL, "Scam warnings",
                NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Pops up when a message looks like a scam."
                enableVibration(true)
                vibrationPattern = VIBRATE
                enableLights(true)
                lightColor = STOP_COLOR
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
        nm.createNotificationChannel(
            NotificationChannel(CHECK_CHANNEL, "Messages to check first",
                NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "When a message might be a scam and is worth checking before you reply."
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
        nm.createNotificationChannel(
            NotificationChannel(UNREADABLE_CHANNEL, "Messages Pausentry couldn't read",
                NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "A gentle reminder when an app hides a message, so Pausentry can't check it."
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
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
            .setSmallIcon(R.drawable.ic_stat_pausentry)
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

    /**
     * The scam warning. Heads-up (pops up over the top of the screen, like a
     * message does; this is Android's own notification, not an overlay),
     * vibrates, and says why and what to do right in the notification.
     * It NEVER contains the message text, so it's fine on the lock screen.
     */
    /**
     * What a warning says. From the real engine ([fromEngine]) or, if that
     * isn't available, the demo phrase rules ([fromDemo]). Only engine or
     * data-file sentences; never the message text.
     */
    data class Alert(
        val band: String,
        val why: String,
        val todo: String,
        val ruleIds: List<String> = emptyList(),
        val headline: String? = null,
        val reasons: List<String> = emptyList(),
        val actedHeadline: String? = null,
        val actedSteps: List<String> = emptyList(),
    ) {
        companion object {
            fun fromEngine(r: BackgroundChecker.Result) = Alert(
                band = r.band,
                why = r.reasons.firstOrNull() ?: "",
                todo = r.action ?: "",
                headline = r.headline,
                reasons = r.reasons,
                actedHeadline = r.actedHeadline,
                actedSteps = r.actedSteps,
            )

            fun fromDemo(m: DemoRules.Match) =
                Alert(band = m.band, why = m.plain, todo = m.action, ruleIds = m.ruleIds)
        }
    }

    fun postAlert(ctx: Context, alert: Alert, appLabel: String, requestCode: Int) {
        ensureChannels(ctx)
        val stop = alert.band == "STOP" || alert.band == "PROTECT"
        val title = if (stop) "STOP. This $appLabel message looks like a scam"
            else "CHECK this $appLabel message before you reply"
        val why = alert.why.ifEmpty { "It has signs that scammers use." }
        val todo = alert.todo.ifEmpty { "Don't reply, tap links or pay yet. Check it yourself first." }
        val id = 20_000 + (requestCode and 0xffff)

        // "A friend in a bubble" (UX experiment): if the user allows
        // Pausentry's bubble, the warning arrives as a chat head instead of
        // a heads-up. A STOP on a LOCKED phone keeps the full-screen alert
        // (a bubble can't show over the lock screen). Demo-rule alerts (no
        // engine sentences) keep the old path. See docs/ux-experiments/bubble.md.
        if (alert.headline != null && PausentryBubble.shouldBubble(ctx, stop)) {
            if (PausentryBubble.post(ctx, alert, appLabel)) return
        }

        fun open(code: Int, acted: Boolean, destination: String = OPEN_ALERT): PendingIntent {
            val intent = Intent(ctx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putAlertExtras(ctx, this, alert, appLabel, acted, id)
                putExtra(EXTRA_OPEN, destination)
            }
            return PendingIntent.getActivity(ctx, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        // CHECK is a quieter notification (no pop-up): many ordinary
        // messages mention money. STOP pops up and can go full screen.
        val n = Notification.Builder(ctx, if (stop) ALERT_CHANNEL else CHECK_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setColor(if (stop) STOP_COLOR else CHECK_COLOR)
            .setContentTitle(title)
            .setContentText(todo)
            .setStyle(Notification.BigTextStyle()
                .setBigContentTitle(title)
                .bigText("$why\n\nWhat to do: $todo")
                .setSummaryText("Pausentry · trial check"))
            .setSubText("Pausentry · trial check")
            .setCategory(if (stop) Notification.CATEGORY_ALARM else Notification.CATEGORY_RECOMMENDATION)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(true)
            .setAutoCancel(true)
            .setContentIntent(open(10_000 + (requestCode and 0xffff), acted = false))
            .apply {
                // STOP: full-screen alert. Android opens Pausentry's STOP
                // screen (over the lock screen if locked); if the phone is
                // in use it shows as a large pop-up instead. Not an overlay:
                // needs no "display over other apps" permission.
                if (stop && InputTools.canFullScreen(ctx)) {
                    setFullScreenIntent(open(60_000 + (requestCode and 0xffff), acted = false), true)
                }
            }
            .addAction(Notification.Action.Builder(null, "See why",
                open(30_000 + (requestCode and 0xffff), acted = false)).build())
            .addAction(Notification.Action.Builder(null, "I already replied or paid",
                open(40_000 + (requestCode and 0xffff), acted = true)).build())
            .addAction(Notification.Action.Builder(null, "Paste for a full check",
                open(70_000 + (requestCode and 0xffff), acted = false,
                    destination = OPEN_PASTE)).build())
            .build()
        nm(ctx).notify(id, n)
    }

    /**
     * Puts what a warning screen needs on [intent]. Engine sentences go only
     * with the secret token, so another app can't make us display its text.
     */
    fun putAlertExtras(
        ctx: Context, intent: Intent, alert: Alert, appLabel: String,
        acted: Boolean, notificationId: Int,
    ) {
        intent.putExtra(EXTRA_OPEN, OPEN_ALERT)
        intent.putExtra(EXTRA_RULE_IDS, alert.ruleIds.toTypedArray())
        intent.putExtra(EXTRA_BAND, alert.band)
        if (alert.headline != null) {
            intent.putExtra(EXTRA_TOKEN, MessageCheckPrefs(ctx).token)
            intent.putExtra(EXTRA_HEADLINE, alert.headline)
            intent.putExtra(EXTRA_REASONS, alert.reasons.toTypedArray())
            intent.putExtra(EXTRA_ACTION, alert.todo)
            intent.putExtra(EXTRA_ACTED_HEADLINE, alert.actedHeadline)
            intent.putExtra(EXTRA_ACTED_STEPS, alert.actedSteps.toTypedArray())
        }
        intent.putExtra(EXTRA_APP_LABEL, appLabel)
        intent.putExtra(EXTRA_ACTED, acted)
        intent.putExtra(EXTRA_NOTIFICATION_ID, notificationId)
    }

    /**
     * Reads a warning back from an intent, for the Dart side. Never message
     * text: engine sentences only, and only if the token matches.
     */
    fun readAlertPayload(ctx: Context, i: Intent): MutableMap<String, Any?>? {
        val open = i.getStringExtra(EXTRA_OPEN) ?: return null
        val payload = mutableMapOf<String, Any?>(
            "open" to open,
            "ruleIds" to i.getStringArrayExtra(EXTRA_RULE_IDS)?.toList(),
            "band" to i.getStringExtra(EXTRA_BAND),
            "appLabel" to i.getStringExtra(EXTRA_APP_LABEL),
            "acted" to i.getBooleanExtra(EXTRA_ACTED, false),
        )
        if (hasValidToken(ctx, i)) {
            payload["headline"] = i.getStringExtra(EXTRA_HEADLINE)
            payload["reasons"] = i.getStringArrayExtra(EXTRA_REASONS)?.toList()
            payload["action"] = i.getStringExtra(EXTRA_ACTION)
            payload["actedHeadline"] = i.getStringExtra(EXTRA_ACTED_HEADLINE)
            payload["actedSteps"] = i.getStringArrayExtra(EXTRA_ACTED_STEPS)?.toList()
        }
        return payload
    }

    fun hasValidToken(ctx: Context, i: Intent): Boolean {
        val token = i.getStringExtra(EXTRA_TOKEN)
        return token != null && token == MessageCheckPrefs(ctx).token
    }

    /**
     * When an app hides the message (or only says "sent a photo"), we can't
     * check it. Instead of silence: a quiet reminder that opens the paste
     * check. Rate-limited by the caller. No verdict is implied.
     */
    fun postUnreadable(ctx: Context, appLabel: String, requestCode: Int) {
        ensureChannels(ctx)
        val i = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_OPEN, OPEN_PASTE)
            putExtra(EXTRA_APP_LABEL, appLabel)
        }
        val pi = PendingIntent.getActivity(ctx, 50_000 + (requestCode and 0xffff), i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val text = "$appLabel didn't show the words, so Pausentry couldn't check it. " +
            "If it asks for money, a code or your login, copy it into Pausentry first."
        val n = Notification.Builder(ctx, UNREADABLE_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setColor(0xFF555555.toInt())
            .setContentTitle("New $appLabel message: check before you reply")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setSubText("Pausentry · trial check")
            .setCategory(Notification.CATEGORY_RECOMMENDATION)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .addAction(Notification.Action.Builder(null, "Check it", pi).build())
            .build()
        nm(ctx).notify(UNREADABLE_ID_BASE + (requestCode and 0xff), n)
    }

    fun cancel(ctx: Context, id: Int) = nm(ctx).cancel(id)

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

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
    // v3 ("The Pause" takeover): channel settings (vibration) can't change
    // once created, so a new id; the older ones are deleted.
    private const val ALERT_CHANNEL = "scam_takeover_v3"
    private val OLD_ALERT_CHANNELS = listOf("message_checks_alerts", "scam_warnings_v2")
    /** Quiet "choose what to do" reminder once a STOP warning is open. */
    private const val REMINDER_CHANNEL = "scam_warning_open"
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
    const val EXTRA_ASK = "pausentry_ask"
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
    // Three long buzzes: hard to miss, not frantic.
    private val VIBRATE = longArrayOf(0, 700, 300, 700, 300, 700)

    /**
     * STOP warnings repeat their sound and vibration until the user opens
     * the warning, pulls down the notification shade or chooses an option
     * (Notification.FLAG_INSISTENT). Prototype setting; see
     * docs/ux-experiments/takeover.md for the risk.
     */
    private const val INSISTENT = true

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
        OLD_ALERT_CHANNELS.forEach(nm::deleteNotificationChannel)
        nm.createNotificationChannel(
            NotificationChannel(ALERT_CHANNEL, "Scam warnings (STOP)",
                NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Fills the screen when a message looks like a scam. " +
                    "Keeps buzzing until you choose what to do."
                enableVibration(true)
                vibrationPattern = VIBRATE
                enableLights(true)
                lightColor = STOP_COLOR
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
        nm.createNotificationChannel(
            NotificationChannel(REMINDER_CHANNEL, "Open scam warnings",
                NotificationManager.IMPORTANCE_LOW).apply {
                description = "A quiet reminder of a scam warning you haven't answered yet."
                setSound(null, null)
                enableVibration(false)
                setShowBadge(true)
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

        fun open(
            code: Int, acted: Boolean, destination: String = OPEN_ALERT, ask: Boolean = false,
        ): PendingIntent {
            val intent = Intent(ctx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_OPEN, destination)
                putExtra(EXTRA_RULE_IDS, alert.ruleIds.toTypedArray())
                putExtra(EXTRA_BAND, alert.band)
                if (alert.headline != null) {
                    // Engine sentences, shown by the app only if the token
                    // matches (so another app can't make us display text).
                    putExtra(EXTRA_TOKEN, MessageCheckPrefs(ctx).token)
                    putExtra(EXTRA_HEADLINE, alert.headline)
                    putExtra(EXTRA_REASONS, alert.reasons.toTypedArray())
                    putExtra(EXTRA_ACTION, alert.todo)
                    putExtra(EXTRA_ACTED_HEADLINE, alert.actedHeadline)
                    putExtra(EXTRA_ACTED_STEPS, alert.actedSteps.toTypedArray())
                }
                putExtra(EXTRA_APP_LABEL, appLabel)
                putExtra(EXTRA_ACTED, acted)
                putExtra(EXTRA_ASK, ask)
                putExtra(EXTRA_NOTIFICATION_ID, id)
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
            .setContentIntent(open(10_000 + (requestCode and 0xffff), acted = false))
            .apply {
                if (stop) {
                    // "The Pause": the whole screen becomes the warning.
                    // Locked or screen off: Android opens Pausentry's STOP
                    // screen over the lock screen. Phone in use: Android
                    // shows a large pop-up (heads-up) instead; it stays until
                    // the user acts, keeps buzzing (INSISTENT) and can't be
                    // swiped away while locked (ongoing). Not an overlay: no
                    // "display over other apps" permission.
                    if (InputTools.canFullScreen(ctx)) {
                        setFullScreenIntent(open(60_000 + (requestCode and 0xffff), acted = false), true)
                    }
                    setOngoing(true)
                    setAutoCancel(false)
                    // The same three choices as the full-screen warning.
                    addAction(Notification.Action.Builder(null, "I won't reply",
                        dismiss(ctx, id, 90_000 + (requestCode and 0xffff))).build())
                    addAction(Notification.Action.Builder(null, "Ask someone I trust",
                        open(80_000 + (requestCode and 0xffff), acted = false, ask = true)).build())
                    addAction(Notification.Action.Builder(null, "I already replied or paid",
                        open(40_000 + (requestCode and 0xffff), acted = true)).build())
                } else {
                    // CHECK: quieter, no takeover.
                    setAutoCancel(true)
                    addAction(Notification.Action.Builder(null, "See why",
                        open(30_000 + (requestCode and 0xffff), acted = false)).build())
                    addAction(Notification.Action.Builder(null, "I already replied or paid",
                        open(40_000 + (requestCode and 0xffff), acted = true)).build())
                    addAction(Notification.Action.Builder(null, "Paste for a full check",
                        open(70_000 + (requestCode and 0xffff), acted = false,
                            destination = OPEN_PASTE)).build())
                }
            }
            .build()
        if (stop && INSISTENT) n.flags = n.flags or Notification.FLAG_INSISTENT
        nm(ctx).notify(id, n)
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

    /**
     * The STOP warning is open on screen: stop the loud, repeating alert and
     * leave a quiet reminder in its place, until the user picks one of the
     * three choices. Tapping the reminder opens the warning again.
     * [opened] is the intent that opened the warning (our own extras only).
     */
    fun postReminder(ctx: Context, id: Int, opened: Intent) {
        ensureChannels(ctx)
        nm(ctx).cancel(id) // stops the repeating sound and vibration
        val label = opened.getStringExtra(EXTRA_APP_LABEL) ?: "a messaging app"
        val again = Intent(opened).apply {
            action = null
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_ACTED, false)
            putExtra(EXTRA_ASK, false)
        }
        val pi = PendingIntent.getActivity(ctx, 85_000 + (id and 0xffff), again,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val title = "STOP warning: choose what to do"
        val text = "A $label message looked like a scam. Tap to see your choices."
        val n = Notification.Builder(ctx, REMINDER_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setColor(STOP_COLOR)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setSubText("Pausentry · trial check")
            .setCategory(Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pi)
            .addAction(Notification.Action.Builder(null, "I won't reply",
                dismiss(ctx, id, 95_000 + (id and 0xffff))).build())
            .build()
        nm(ctx).notify(id, n)
    }

    /** "I won't reply" on the notification: just clear the warning. */
    private fun dismiss(ctx: Context, id: Int, code: Int): PendingIntent {
        val i = Intent(ctx, StatusActionReceiver::class.java)
            .setAction(StatusActionReceiver.DISMISS_WARNING)
            .putExtra(EXTRA_NOTIFICATION_ID, id)
        return PendingIntent.getBroadcast(ctx, code, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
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

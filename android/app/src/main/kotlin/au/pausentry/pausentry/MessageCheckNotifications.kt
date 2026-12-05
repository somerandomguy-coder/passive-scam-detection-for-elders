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
    const val EXTRA_WHY = "pausentry_why"
    const val EXTRA_ACTED_HEADLINE = "pausentry_acted_headline"
    const val EXTRA_ACTED_STEPS = "pausentry_acted_steps"
    const val EXTRA_SHARED_TEXT = "pausentry_shared_text"
    const val OPEN_SHARED = "shared"
    const val OPEN_PASTE = "paste"

    /** Band colours, same as lib/ui/band_style.dart borders. Never green. */
    private const val STOP_COLOR = 0xFFB34700.toInt()
    private const val CHECK_COLOR = 0xFF8A6100.toInt()
    private const val PROTECT_COLOR = 0xFFB00020.toInt()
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
            .setContentTitle(if (paused) "Pausentry is paused" else "Pausentry is checking your messages")
            .setContentText(
                if (paused) "New messages are not being checked."
                else DailySummary.homeLine(ctx, prefs.today())
                    ?: "New messages are checked on this phone. Nothing is saved.")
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
        val stop: Boolean get() = band == "STOP" || band == "PROTECT"

        /** Carried inside our own notification buttons (memory only, never on disk). */
        fun toIntent(i: Intent): Intent = i
            .putExtra(EXTRA_BAND, band)
            .putExtra(EXTRA_WHY, why)
            .putExtra(EXTRA_ACTION, todo)
            .putExtra(EXTRA_RULE_IDS, ruleIds.toTypedArray())
            .putExtra(EXTRA_HEADLINE, headline)
            .putExtra(EXTRA_REASONS, reasons.toTypedArray())
            .putExtra(EXTRA_ACTED_HEADLINE, actedHeadline)
            .putExtra(EXTRA_ACTED_STEPS, actedSteps.toTypedArray())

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

            fun fromDemo(m: DemoRules.Match, rules: DemoRules) = Alert(
                band = m.band, why = m.plain, todo = m.action, ruleIds = m.ruleIds,
                actedHeadline = rules.actedHeadline.ifEmpty { null },
                actedSteps = rules.actedSteps,
            )

            fun fromIntent(i: Intent): Alert? {
                val band = i.getStringExtra(EXTRA_BAND) ?: return null
                return Alert(
                    band = band,
                    why = i.getStringExtra(EXTRA_WHY) ?: "",
                    todo = i.getStringExtra(EXTRA_ACTION) ?: "",
                    ruleIds = i.getStringArrayExtra(EXTRA_RULE_IDS)?.toList() ?: emptyList(),
                    headline = i.getStringExtra(EXTRA_HEADLINE),
                    reasons = i.getStringArrayExtra(EXTRA_REASONS)?.toList() ?: emptyList(),
                    actedHeadline = i.getStringExtra(EXTRA_ACTED_HEADLINE),
                    actedSteps = i.getStringArrayExtra(EXTRA_ACTED_STEPS)?.toList() ?: emptyList(),
                )
            }
        }
    }

    /**
     * The three faces of one warning. Each button re-posts the SAME
     * notification (same id) in place, so the person never has to open the
     * app. Android shows at most 3 buttons, so each face has at most 3:
     *  - WARN:  [Why?] [I replied or paid] [OK]
     *  - WHY:   [Read aloud] [I replied or paid] [OK]
     *  - ACTED: [Read aloud] [OK]           (red: recovery steps)
     * "I replied or paid" is on both of the first two faces because it is
     * the one that matters most if it's true. Read aloud sits with the full
     * reasons so it reads the whole explanation. Tapping the body still
     * opens the full verdict in the app.
     */
    enum class Face { WARN, WHY, ACTED }

    /** Fallback copy if no acted steps came with the alert. No numbers, no links. */
    private const val ACTED_HEADLINE = "Act now. You can still protect yourself."
    private val ACTED_STEPS = listOf(
        "If you gave bank details or paid, call your bank now. Use the number on your card or in your banking app.",
        "Tell someone you trust. This happens to many people. It is not your fault.",
    )

    fun notificationId(requestCode: Int) = 20_000 + (requestCode and 0xffff)

    /** What a face says: title, short line, full text. Engine sentences only. */
    fun faceText(alert: Alert, appLabel: String, face: Face): Triple<String, String, String> {
        val why = alert.why.ifEmpty { "It has signs that scammers use." }
        val todo = alert.todo.ifEmpty { "Don't reply, tap links or pay yet. Check it yourself first." }
        return when (face) {
            Face.WARN -> {
                val title = if (alert.stop) "STOP. This $appLabel message looks like a scam"
                    else "CHECK this $appLabel message before you reply"
                Triple(title, todo, "$why\n\nWhat to do: $todo")
            }
            Face.WHY -> {
                val title = if (alert.stop) "Why this looks like a scam" else "Why to check this first"
                val reasons = alert.reasons.ifEmpty { listOf(why) }
                val lines = buildString {
                    alert.headline?.let { append(it).append("\n\n") }
                    reasons.forEach { append("• ").append(it).append('\n') }
                    append("\nWhat to do: ").append(todo)
                }
                Triple(title, reasons.first(), lines)
            }
            Face.ACTED -> {
                val title = alert.actedHeadline ?: ACTED_HEADLINE
                val steps = alert.actedSteps.ifEmpty { ACTED_STEPS }
                val lines = steps.mapIndexed { i, s -> "${i + 1}. $s" }.joinToString("\n")
                Triple(title, steps.first(), lines)
            }
        }
    }

    /** What "Read aloud" says for a face. */
    fun spoken(alert: Alert, appLabel: String, face: Face): String {
        val (title, _, body) = faceText(alert, appLabel, face)
        return "$title. " + body.replace("• ", "").replace("\n", " ")
    }

    /**
     * The scam warning. Heads-up (pops up over the top of the screen, like a
     * message does; this is Android's own notification, not an overlay),
     * vibrates, and says why and what to do right in the notification.
     * It NEVER contains the message text, so it's fine on the lock screen.
     * [face] other than WARN is an in-place update: it doesn't buzz again.
     */
    fun postAlert(ctx: Context, alert: Alert, appLabel: String, requestCode: Int) =
        post(ctx, alert, appLabel, notificationId(requestCode), Face.WARN, first = true)

    /** Re-posts warning [id] in place showing [face] (from a notification button). */
    fun updateAlert(ctx: Context, alert: Alert, appLabel: String, id: Int, face: Face) =
        post(ctx, alert, appLabel, id, face, first = false)

    private fun post(
        ctx: Context, alert: Alert, appLabel: String, id: Int, face: Face, first: Boolean,
    ) {
        ensureChannels(ctx)
        val stop = alert.stop
        val (title, short, big) = faceText(alert, appLabel, face)

        fun open(code: Int, acted: Boolean): PendingIntent {
            val intent = Intent(ctx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_OPEN, OPEN_ALERT)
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
                putExtra(EXTRA_NOTIFICATION_ID, id)
            }
            return PendingIntent.getActivity(ctx, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        /** A button handled by AlertActionReceiver, without opening the app. */
        fun button(label: String, what: String, toFace: Face): Notification.Action {
            val i = alert.toIntent(Intent(ctx, AlertActionReceiver::class.java).setAction(what))
                .putExtra(EXTRA_APP_LABEL, appLabel)
                .putExtra(EXTRA_NOTIFICATION_ID, id)
                .putExtra(AlertActionReceiver.EXTRA_FACE, toFace.name)
            // One PendingIntent per (warning, button): request code = id,
            // and the action string tells the buttons apart.
            return Notification.Action.Builder(null, label,
                PendingIntent.getBroadcast(ctx, id, i,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build()
        }

        val color = when {
            face == Face.ACTED -> PROTECT_COLOR
            stop -> STOP_COLOR
            else -> CHECK_COLOR
        }
        // CHECK is a quieter notification (no pop-up): many ordinary
        // messages mention money. STOP pops up and can go full screen.
        val b = Notification.Builder(ctx, if (stop) ALERT_CHANNEL else CHECK_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setColor(color)
            .setContentTitle(title)
            .setContentText(short)
            .setStyle(Notification.BigTextStyle()
                .setBigContentTitle(title)
                .bigText(big)
                .setSummaryText("Pausentry · trial check"))
            .setSubText("Pausentry · trial check")
            .setCategory(if (stop) Notification.CATEGORY_ALARM else Notification.CATEGORY_RECOMMENDATION)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(true)
            .setAutoCancel(true)
            // Updates (Why? / I replied) change the words, not buzz again.
            .setOnlyAlertOnce(true)
            .setContentIntent(open(10_000 + (id and 0xffff), acted = face == Face.ACTED))
        // STOP: full-screen alert, first time only. Android opens
        // Pausentry's STOP screen (over the lock screen if locked); if the
        // phone is in use it shows as a large pop-up instead. Not an
        // overlay: needs no "display over other apps" permission.
        if (first && stop && InputTools.canFullScreen(ctx)) {
            b.setFullScreenIntent(open(60_000 + (id and 0xffff), acted = false), true)
        }
        when (face) {
            Face.WARN -> {
                b.addAction(button("Why?", AlertActionReceiver.WHY, Face.WHY))
                b.addAction(button("I replied or paid", AlertActionReceiver.ACTED, Face.ACTED))
                b.addAction(button("OK", AlertActionReceiver.OK, Face.WARN))
            }
            Face.WHY -> {
                b.addAction(button("Read aloud", AlertActionReceiver.SPEAK, Face.WHY))
                b.addAction(button("I replied or paid", AlertActionReceiver.ACTED, Face.ACTED))
                b.addAction(button("OK", AlertActionReceiver.OK, Face.WHY))
            }
            Face.ACTED -> {
                b.addAction(button("Read aloud", AlertActionReceiver.SPEAK, Face.ACTED))
                b.addAction(button("OK", AlertActionReceiver.OK, Face.ACTED))
            }
        }
        nm(ctx).notify(id, b.build())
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

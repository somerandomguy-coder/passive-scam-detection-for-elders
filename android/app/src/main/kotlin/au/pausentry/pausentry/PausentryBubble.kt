package au.pausentry.pausentry

import android.app.Activity
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.os.Build
import android.provider.Settings

/**
 * UX experiment "A friend in a bubble": a scam warning arrives as a
 * Messenger-style chat head, using Android's OFFICIAL Bubbles API
 * (Notification.BubbleMetadata, Android 11+).
 *
 * This is a notification that Android chooses to show as a bubble. It is
 * NOT a "display over other apps" overlay and needs no SYSTEM_ALERT_WINDOW.
 * The user decides whether Pausentry may bubble (Settings > Notifications >
 * Bubbles; Samsung: "Floating notifications"). If not, warnings fall back to
 * the heads-up / full-screen alert in [MessageCheckNotifications.postAlert].
 *
 * What it shows: engine sentences only (headline, reasons, one action),
 * never the message text. The bubble screen ([BubbleActivity]) displays them
 * only if the secret token matches.
 *
 * Android's bubble rules this file meets:
 *  - a long-lived dynamic shortcut with a Person ("Pausentry");
 *  - Notification.MessagingStyle, CATEGORY_MESSAGE, setShortcutId;
 *  - a bubble activity that is resizeable, embedded and documentLaunchMode
 *    "always" (see AndroidManifest.xml);
 *  - a MUTABLE PendingIntent for the bubble (required from Android 12).
 */
object PausentryBubble {
    const val SHORTCUT_ID = "pausentry_friend"
    private const val CHANNEL = "pausentry_friend"

    /** One friend, one bubble: the newest warning replaces the last one. */
    const val NOTIFICATION_ID = 2500
    const val EXTRA_PRACTICE = "pausentry_practice"

    private fun nm(ctx: Context) =
        ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** Bubbles exist from Android 11 (API 30). */
    fun supported(): Boolean = Build.VERSION.SDK_INT >= 30

    /**
     * True if Android will show Pausentry's warning as a bubble right now.
     * Android 12+: bubbles on for the phone, and Pausentry set to "All
     * conversations can bubble", or "Selected" with our conversation chosen.
     */
    fun allowed(ctx: Context): Boolean {
        if (!supported()) return false
        val nm = nm(ctx)
        if (!nm.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 31) {
            if (!nm.areBubblesEnabled()) return false
            return when (nm.bubblePreference) {
                NotificationManager.BUBBLE_PREFERENCE_ALL -> true
                NotificationManager.BUBBLE_PREFERENCE_SELECTED -> conversationCanBubble(ctx)
                else -> false
            }
        }
        @Suppress("DEPRECATION")
        return nm.areBubblesAllowed() || conversationCanBubble(ctx)
    }

    private fun conversationCanBubble(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        val ch = nm(ctx).getNotificationChannel(CHANNEL, SHORTCUT_ID) ?: return false
        // Only the conversation's own channel says whether the user chose it.
        return ch.conversationId == SHORTCUT_ID && ch.canBubble()
    }

    /**
     * Should this warning be a bubble? Yes if bubbles are allowed, except a
     * STOP while the phone is locked and full-screen alerts are allowed:
     * then the full-screen alert wins, because a bubble can't show over the
     * lock screen. DECISION: safer = more visible for STOP.
     */
    fun shouldBubble(ctx: Context, stop: Boolean): Boolean {
        if (!allowed(ctx)) return false
        if (stop && locked(ctx) && InputTools.canFullScreen(ctx)) return false
        return true
    }

    private fun locked(ctx: Context): Boolean =
        (ctx.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked

    private fun ensureChannel(ctx: Context) {
        nm(ctx).createNotificationChannel(
            NotificationChannel(CHANNEL, "Pausentry friend (bubble)",
                NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Pausentry taps you on the shoulder in a small bubble " +
                    "when a message looks like a scam."
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setAllowBubbles(true)
            })
    }

    private fun avatar(ctx: Context) = Icon.createWithResource(ctx, R.drawable.bubble_avatar)

    private fun friend(ctx: Context) = Person.Builder()
        .setName("Pausentry")
        .setKey(SHORTCUT_ID)
        .setIcon(avatar(ctx))
        .setBot(true)
        .setImportant(true)
        .build()

    /** The long-lived conversation shortcut Android needs for a bubble. */
    private fun ensureShortcut(ctx: Context) {
        if (Build.VERSION.SDK_INT < 30) return
        val open = Intent(ctx, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .putExtra(MessageCheckNotifications.EXTRA_OPEN, MessageCheckNotifications.OPEN_SETTINGS)
        val shortcut = ShortcutInfo.Builder(ctx, SHORTCUT_ID)
            .setShortLabel("Pausentry")
            .setLongLabel("Pausentry, your second opinion")
            .setIcon(avatar(ctx))
            .setPerson(friend(ctx))
            .setLongLived(true)
            .setCategories(setOf("android.shortcut.conversation"))
            .setIntent(open)
            .build()
        try {
            ctx.getSystemService(ShortcutManager::class.java).pushDynamicShortcut(shortcut)
        } catch (_: Exception) {
            // Rate-limited or launcher refused: the bubble may not show; the
            // notification still does.
        }
    }

    /**
     * Posts the warning as a bubble. Returns false if it couldn't (old
     * Android), so the caller falls back to the heads-up alert.
     * [practice]: the "Show me" bubble from settings; no verdict at all.
     */
    fun post(
        ctx: Context,
        alert: MessageCheckNotifications.Alert,
        appLabel: String,
        practice: Boolean = false,
    ): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        ensureChannel(ctx)
        ensureShortcut(ctx)
        val stop = alert.band == "STOP" || alert.band == "PROTECT"
        val id = NOTIFICATION_ID

        fun extras(i: Intent) {
            MessageCheckNotifications.putAlertExtras(ctx, i, alert, appLabel, false, id)
            if (practice) {
                i.putExtra(EXTRA_PRACTICE, true)
                i.putExtra(MessageCheckNotifications.EXTRA_TOKEN, MessageCheckPrefs(ctx).token)
            }
        }

        // The bubble opens BubbleActivity: the small chat panel.
        val bubbleIntent = Intent(ctx, BubbleActivity::class.java).also(::extras)
        val bubblePi = PendingIntent.getActivity(ctx, 81_000, bubbleIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE)
        // Tapping the notification in the shade opens the full warning.
        val openIntent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            extras(this)
            if (practice) putExtra(MessageCheckNotifications.EXTRA_OPEN,
                MessageCheckNotifications.OPEN_SETTINGS)
        }
        val openPi = PendingIntent.getActivity(ctx, 82_000, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        val title = when {
            practice -> "Hi, I'm Pausentry"
            stop -> "STOP. This $appLabel message looks like a scam"
            else -> "CHECK this $appLabel message before you reply"
        }
        // Engine sentences only. Never the message text.
        val line = if (practice) "This is a practice. Tap me to see how I help."
            else listOfNotNull(alert.headline, alert.todo.ifEmpty { null }).joinToString(" ")

        val me = Person.Builder().setName("You").build()
        val style = Notification.MessagingStyle(me)
            .setConversationTitle(title)
            .addMessage(line, System.currentTimeMillis(), friend(ctx))

        val bubble = Notification.BubbleMetadata.Builder(bubblePi, avatar(ctx))
            .setDesiredHeight(640)
            .setAutoExpandBubble(practice) // only works while Pausentry is open
            .setSuppressNotification(false)
            .build()

        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pausentry)
            .setColor(if (stop) 0xFFB34700.toInt() else 0xFF8A6100.toInt())
            .setContentTitle(title)
            .setContentText(line)
            .setStyle(style)
            .setShortcutId(SHORTCUT_ID)
            .setLocusId(android.content.LocusId(SHORTCUT_ID))
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setBubbleMetadata(bubble)
            .setContentIntent(openPi)
            .setSubText("Pausentry · trial check")
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(true)
            .apply {
                // CHECK is gentle: no sound or buzz. STOP alerts as usual.
                // (How NotificationCompat.setSilent works: a group whose
                // summary alone may alert; we post no summary.)
                if (!stop) {
                    setGroup("pausentry_friend_quiet")
                    setGroupAlertBehavior(Notification.GROUP_ALERT_SUMMARY)
                }
            }
            .build()
        nm(ctx).notify(id, n)
        return true
    }

    /** The "Show me" bubble: what a warning will look like. No verdict. */
    fun postPractice(ctx: Context): Boolean = post(
        ctx,
        MessageCheckNotifications.Alert(band = "CHECK", why = "", todo = "", headline = "practice"),
        appLabel = "Pausentry",
        practice = true,
    )

    fun cancel(ctx: Context) = nm(ctx).cancel(NOTIFICATION_ID)

    /** One tap to Pausentry's bubble setting (Samsung: Floating notifications). */
    fun openSettings(activity: Activity) {
        val pkg = activity.packageName
        val tries = buildList {
            if (Build.VERSION.SDK_INT >= 29) {
                add(Intent(Settings.ACTION_APP_NOTIFICATION_BUBBLE_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, pkg))
            }
            add(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, pkg))
        }
        for (i in tries) {
            try {
                activity.startActivity(i)
                return
            } catch (_: Exception) {
                // Try the next one.
            }
        }
    }
}

package au.pausentry.pausentry

import android.app.Notification
import android.os.Build
import android.os.Bundle
import android.os.Parcelable
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Message checks (proof of concept). Android's Notification access lets this
 * service see notifications. It:
 *  - does nothing unless the user turned checks on and has not paused them;
 *  - ignores every app except the messaging apps the user chose;
 *  - reads only the text a messaging app puts in its notification (no screen
 *    content, no typed input, no passwords/PINs: those are never in a
 *    notification; Android 15+ also hides one-time codes from us);
 *  - checks it on the phone with the real deterministic engine (demo phrase
 *    rules as a fallback);
 *  - never stores, logs or sends the text. Only today's counts (numbers) are
 *    kept, in MessageCheckPrefs.
 */
class MessageCheckService : NotificationListenerService() {

    /** Recently alerted notification keys, in memory only, to avoid repeats. */
    private val recent = LinkedHashSet<Int>()

    /** Messages already counted today, as hashes in memory only, so an app
     *  re-posting the same notification isn't counted twice. */
    private val counted = LinkedHashSet<Int>()

    /** When we last nudged about an unreadable message, per app (memory only). */
    private val lastNudge = HashMap<String, Long>()

    override fun onListenerConnected() {
        instance = this
        val prefs = MessageCheckPrefs(this)
        if (!prefs.enabled) {
            // Access is granted but checks are off: stay idle.
            return
        }
        MessageCheckNotifications.refreshStatus(this)
        // Proactive: check messages that arrived before checks started.
        if (prefs.active) checkWaiting()
    }

    override fun onListenerDisconnected() {
        if (instance === this) instance = null
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val prefs = MessageCheckPrefs(this)
        if (!prefs.active) return
        if (sbn.packageName == packageName) return
        if (sbn.packageName !in prefs.apps && !isDebugTestSource(sbn.packageName)) return
        val n = sbn.notification ?: return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        // Ongoing ones (calls, uploads, "chat heads active") aren't messages.
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0) return

        val label = MessageCheckPrefs.KNOWN_APPS[sbn.packageName]
            ?: if (sbn.packageName == "com.android.shell") "Test" else "a messaging app"
        val rules = try {
            DemoRules.load(this)
        } catch (_: Exception) {
            return
        }

        // Local variables only. Never stored, logged or sent anywhere.
        val parts = messageParts(n)
        if (parts.isNotEmpty() && parts.all { rules.isTooShort(it) && !rules.isUnreadable(it) }) return
        if (parts.isEmpty() || parts.all { rules.isUnreadable(it) }) {
            countOnce(MessageCheckPrefs.COUNT_UNREADABLE, (sbn.key + parts).hashCode())
            // The app hid the message (or it's only a photo, or Android hid
            // a code). We can't check it, so nudge gently instead of staying
            // silent, at most once per app per quiet period.
            val now = System.currentTimeMillis()
            val last = lastNudge[sbn.packageName] ?: 0L
            if (now - last >= NUDGE_GAP_MS) {
                lastNudge[sbn.packageName] = now
                MessageCheckNotifications.postUnreadable(this, label, sbn.packageName.hashCode())
            }
            return
        }
        val text = parts.joinToString("\n")
        val key = sbn.key
        val isSms = sbn.packageName in SMS_APPS || sbn.packageName == "com.android.shell"
        countOnce(MessageCheckPrefs.COUNT_CHECKED, (key + text).hashCode())

        // The REAL engine, in the background. If it isn't available in
        // time, fall back to the demo phrase rules so we still warn.
        BackgroundChecker.check(this, text, isSms) { result ->
            val alert = if (result != null) {
                if (result.band == "NO_STRONG_SIGNS") null
                else MessageCheckNotifications.Alert.fromEngine(result)
            } else {
                rules.match(text)?.let { MessageCheckNotifications.Alert.fromDemo(it, rules) }
            } ?: return@check

            val dedupe = (key + alert.band + alert.why).hashCode()
            if (!recent.add(dedupe)) return@check
            if (recent.size > 50) recent.remove(recent.first())
            MessageCheckNotifications.postAlert(this, alert, label, dedupe)
            countOnce(
                if (alert.stop) MessageCheckPrefs.COUNT_STOP else MessageCheckPrefs.COUNT_CHECK,
                dedupe)
        }
    }

    /**
     * Adds one to today's count of [kind] (a number only, see
     * MessageCheckPrefs), unless [hash] was already counted, then updates the
     * status notification and any open app screen.
     */
    private fun countOnce(kind: String, hash: Int) {
        if (!counted.add(kind.hashCode() * 31 + hash)) return
        if (counted.size > 500) counted.remove(counted.first())
        MessageCheckPrefs(this).count(kind)
        MessageCheckNotifications.refreshStatus(this)
        MessageChecks.onChanged?.invoke()
    }

    /** Checks messages already waiting in the notification shade (last day). */
    private fun checkWaiting() {
        val prefs = MessageCheckPrefs(this)
        val now = System.currentTimeMillis()
        // Only ones we haven't looked at yet, so reconnecting doesn't repeat warnings.
        val since = maxOf(now - WAITING_WINDOW_MS, prefs.lastWaitingScan)
        prefs.lastWaitingScan = now
        val waiting = try { activeNotifications } catch (_: Exception) { null } ?: return
        waiting.filter { it.postTime > since }.forEach { onNotificationPosted(it) }
    }

    /** Debug builds only: notifications posted over adb (`cmd notification
     *  post`) count as a messaging app, so the flow can be tested without a
     *  second phone. Release builds never accept them. */
    private fun isDebugTestSource(pkg: String): Boolean =
        pkg == "com.android.shell" &&
            (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0

    fun disconnect() {
        try {
            requestUnbind()
        } catch (_: Exception) {
            // Not bound: nothing to do.
        }
    }

    companion object {
        @Volatile var instance: MessageCheckService? = null

        /** Quiet period between "couldn't read" nudges for the same app. */
        const val NUDGE_GAP_MS = 15 * 60 * 1000L

        /** How far back [checkWaiting] looks. */
        const val WAITING_WINDOW_MS = 24 * 60 * 60 * 1000L

        private val SMS_APPS = setOf(
            "com.samsung.android.messaging",
            "com.google.android.apps.messaging",
        )

        /** The distinct pieces of message text a notification shows. */
        fun messageParts(n: Notification): List<String> {
            val ex = n.extras ?: return emptyList()
            val parts = LinkedHashSet<String>()
            fun add(c: CharSequence?) { c?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let(parts::add) }
            add(ex.getCharSequence(Notification.EXTRA_TEXT))
            add(ex.getCharSequence(Notification.EXTRA_BIG_TEXT))
            ex.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach(::add)
            messages(ex)?.forEach { m -> add((m as? Bundle)?.getCharSequence("text")) }
            return parts.toList()
        }

        /** The message text a notification shows (body, big text, conversation). */
        fun messageText(n: Notification): String? {
            val ex = n.extras ?: return null
            val parts = mutableListOf<CharSequence>()
            ex.getCharSequence(Notification.EXTRA_TEXT)?.let(parts::add)
            ex.getCharSequence(Notification.EXTRA_BIG_TEXT)?.let(parts::add)
            ex.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.let { parts.addAll(it) }
            messages(ex)?.forEach { m ->
                (m as? Bundle)?.getCharSequence("text")?.let(parts::add)
            }
            val text = parts.joinToString("\n").trim()
            return text.ifEmpty { null }
        }

        @Suppress("DEPRECATION")
        private fun messages(ex: Bundle): Array<out Parcelable>? =
            if (Build.VERSION.SDK_INT >= 33) {
                ex.getParcelableArray(Notification.EXTRA_MESSAGES, Parcelable::class.java)
            } else {
                ex.getParcelableArray(Notification.EXTRA_MESSAGES)
            }
    }
}

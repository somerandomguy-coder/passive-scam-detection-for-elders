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
 *  - checks it on the phone with deterministic demo rules;
 *  - never stores, logs or sends the text. Only matched rule ids are kept.
 */
class MessageCheckService : NotificationListenerService() {

    /** Recently alerted notification keys, in memory only, to avoid repeats. */
    private val recent = LinkedHashSet<Int>()

    override fun onListenerConnected() {
        instance = this
        val prefs = MessageCheckPrefs(this)
        if (!prefs.enabled) {
            // Access is granted but checks are off: stay idle.
            return
        }
        MessageCheckNotifications.refreshStatus(this)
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

        // Local variable only. Never stored, logged or sent anywhere.
        val text = messageText(n) ?: return
        val match = try {
            DemoRules.load(this).match(text)
        } catch (_: Exception) {
            null
        } ?: return

        val dedupe = (sbn.key + match.ruleIds.joinToString()).hashCode()
        if (!recent.add(dedupe)) return
        if (recent.size > 50) recent.remove(recent.first())

        val label = MessageCheckPrefs.KNOWN_APPS[sbn.packageName]
            ?: if (sbn.packageName == "com.android.shell") "a test message" else "a messaging app"
        MessageCheckNotifications.postAlert(this, match, label, dedupe)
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

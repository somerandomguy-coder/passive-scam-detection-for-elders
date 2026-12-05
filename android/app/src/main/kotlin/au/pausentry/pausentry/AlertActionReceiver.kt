package au.pausentry.pausentry

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper

/**
 * The buttons on a warning notification, handled without opening the app:
 *  - WHY:   re-post the same notification showing all the reasons;
 *  - ACTED: re-post it in red with the "I already replied or paid" steps;
 *  - SPEAK: read the current face aloud (Android TextToSpeech);
 *  - OK:    dismiss it.
 * Everything it shows or says came with the button (engine / data-file
 * sentences carried in our own PendingIntent). Never the message text.
 * Not exported: only Pausentry's own notifications can reach it.
 */
class AlertActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(MessageCheckNotifications.EXTRA_NOTIFICATION_ID, -1)
        if (id < 0) return
        if (intent.action == OK) {
            Speaker.stop()
            MessageCheckNotifications.cancel(context, id)
            return
        }
        val alert = MessageCheckNotifications.Alert.fromIntent(intent) ?: return
        val label = intent.getStringExtra(MessageCheckNotifications.EXTRA_APP_LABEL) ?: "a messaging app"
        val face = try {
            MessageCheckNotifications.Face.valueOf(
                intent.getStringExtra(EXTRA_FACE) ?: MessageCheckNotifications.Face.WHY.name)
        } catch (_: IllegalArgumentException) {
            MessageCheckNotifications.Face.WHY
        }
        when (intent.action) {
            WHY, ACTED -> MessageCheckNotifications.updateAlert(context, alert, label, id, face)
            SPEAK -> {
                // Keep the receiver alive while the phone speaks (Android
                // allows about 10 seconds), then let go.
                val pending = goAsync()
                var done = false
                val finish = {
                    if (!done) {
                        done = true
                        pending.finish()
                    }
                }
                Handler(Looper.getMainLooper()).postDelayed({ finish() }, SPEAK_LIMIT_MS)
                Speaker.speak(context, MessageCheckNotifications.spoken(alert, label, face)) { finish() }
            }
        }
    }

    companion object {
        const val WHY = "au.pausentry.pausentry.ALERT_WHY"
        const val ACTED = "au.pausentry.pausentry.ALERT_ACTED"
        const val SPEAK = "au.pausentry.pausentry.ALERT_SPEAK"
        const val OK = "au.pausentry.pausentry.ALERT_OK"
        const val EXTRA_FACE = "pausentry_face"
        private const val SPEAK_LIMIT_MS = 9_000L
    }
}

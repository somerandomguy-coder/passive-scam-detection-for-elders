package au.pausentry.pausentry

import android.content.Context

/**
 * The only things message checks store: on/off, paused, and which apps the
 * user chose. Never message text (AGENTS.md rule 4).
 */
class MessageCheckPrefs(context: Context) {
    private val prefs = context.applicationContext
        .getSharedPreferences("message_checks", Context.MODE_PRIVATE)

    var enabled: Boolean
        get() = prefs.getBoolean("enabled", false)
        set(v) = prefs.edit().putBoolean("enabled", v).apply()

    var paused: Boolean
        get() = prefs.getBoolean("paused", false)
        set(v) = prefs.edit().putBoolean("paused", v).apply()

    var apps: Set<String>
        get() = prefs.getStringSet("apps", null)?.toSet() ?: DEFAULT_APPS
        set(v) = prefs.edit().putStringSet("apps", v.toSet()).apply()

    /** True only when the user turned checks on and has not paused them. */
    val active: Boolean get() = enabled && !paused

    companion object {
        /** Messaging apps the user can choose from. Labels are shown in-app. */
        val KNOWN_APPS = linkedMapOf(
            "com.samsung.android.messaging" to "Samsung Messages",
            "com.google.android.apps.messaging" to "Google Messages",
            "com.whatsapp" to "WhatsApp",
            "com.facebook.orca" to "Messenger",
            "com.instagram.android" to "Instagram",
            "org.telegram.messenger" to "Telegram",
            "com.viber.voip" to "Viber",
        )
        val DEFAULT_APPS = setOf(
            "com.samsung.android.messaging",
            "com.google.android.apps.messaging",
            "com.facebook.orca",
            "com.instagram.android",
        )
    }
}

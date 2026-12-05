package au.pausentry.pausentry

import android.content.Context

/**
 * The only things message checks store: on/off, paused, which apps the user
 * chose, the evening-summary switch, and today's counts (four whole numbers
 * and the date). Never message text, senders, links, rule ids or times of
 * single messages (AGENTS.md rule 4). Counts are reset each new day.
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

    /**
     * A random secret, made once. Our warning notifications carry it so the
     * app shows engine sentences only from our own notifications, never from
     * an intent another app made up.
     */
    val token: String
        get() = prefs.getString("token", null) ?: java.util.UUID.randomUUID().toString()
            .also { prefs.edit().putString("token", it).apply() }

    /** When we last checked the waiting notifications (a time, no content). */
    var lastWaitingScan: Long
        get() = prefs.getLong("last_waiting_scan", 0L)
        set(v) = prefs.edit().putLong("last_waiting_scan", v).apply()

    /** The evening "Pausentry today" summary. On by default; the user can turn it off. */
    var summaryOn: Boolean
        get() = prefs.getBoolean("summary_on", true)
        set(v) = prefs.edit().putBoolean("summary_on", v).apply()

    /** Today's numbers. Nothing about any single message. */
    data class Today(
        val checked: Int = 0,
        val stop: Int = 0,
        val check: Int = 0,
        val unreadable: Int = 0,
    ) {
        val warnings: Int get() = stop + check
    }

    fun today(): Today {
        if (prefs.getString("count_day", null) != todayKey()) return Today()
        return Today(
            prefs.getInt("count_checked", 0),
            prefs.getInt("count_stop", 0),
            prefs.getInt("count_check", 0),
            prefs.getInt("count_unreadable", 0),
        )
    }

    /** Adds one to today's [kind] count (one of the COUNT_* names). */
    @Synchronized
    fun count(kind: String) {
        val day = todayKey()
        val e = prefs.edit()
        if (prefs.getString("count_day", null) != day) {
            e.putString("count_day", day)
            COUNTS.forEach { e.putInt(it, 0) }
        }
        val current = if (prefs.getString("count_day", null) == day) prefs.getInt(kind, 0) else 0
        e.putInt(kind, current + 1).apply()
    }

    private fun todayKey(): String = java.time.LocalDate.now().toString()

    /** True only when the user turned checks on and has not paused them. */
    val active: Boolean get() = enabled && !paused

    companion object {
        const val COUNT_CHECKED = "count_checked"
        const val COUNT_STOP = "count_stop"
        const val COUNT_CHECK = "count_check"
        const val COUNT_UNREADABLE = "count_unreadable"
        private val COUNTS = listOf(COUNT_CHECKED, COUNT_STOP, COUNT_CHECK, COUNT_UNREADABLE)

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

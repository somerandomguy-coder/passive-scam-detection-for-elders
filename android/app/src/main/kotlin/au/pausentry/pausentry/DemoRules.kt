package au.pausentry.pausentry

import android.content.Context
import org.json.JSONObject

/**
 * DEMO rule matcher for the message-checks proof of concept.
 * Reads assets/data/demo/message_check_rules.json (bundled by Flutter).
 * Deterministic phrase matching, on the device. The text passed to [match]
 * is never stored or logged; only matched rule ids leave this class.
 */
class DemoRules private constructor(
    val version: String,
    private val rules: List<Rule>,
    private val unreadableExact: Set<String> = emptySet(),
    private val unreadableRegex: List<Regex> = emptyList(),
    private val minLength: Int = 4,
    /** "I already replied or paid" copy from the data file (no numbers, no links). */
    val actedHeadline: String = "",
    val actedSteps: List<String> = emptyList(),
) {

    data class Rule(
        val id: String,
        val band: String,
        val groups: List<List<String>>,
        val needsLink: Boolean,
        val plain: String = "",
        val action: String = "",
    )

    /** [plain]/[action] are the top rule's sentences from the data file. */
    data class Match(
        val ruleIds: List<String>,
        val band: String,
        val plain: String = "",
        val action: String = "",
    )

    /**
     * True when the notification doesn't show the message itself (hidden
     * content, "sent you a photo", "2 new messages", Android hiding a code).
     * We can't check those, so the user gets a gentle "check it yourself"
     * nudge instead of silence. Null/empty text counts as unreadable.
     */
    /** Too short to hold a scam ("ok", "👍"): ignore quietly, no nudge. */
    fun isTooShort(text: String): Boolean =
        normalise(text).trimEnd('.', '!').length < minLength

    fun isUnreadable(text: String?): Boolean {
        if (text == null) return true
        val t = normalise(text).trimEnd('.', '!')
        if (t.isEmpty()) return true
        if (t in unreadableExact) return true
        return unreadableRegex.any { it.matches(t) }
    }

    /** Returns the matching rules (highest band first), or null. */
    fun match(text: String): Match? {
        val t = normalise(text)
        if (t.isEmpty()) return null
        val hasLink = LINK.containsMatchIn(t)
        val hits = rules.filter { r ->
            (!r.needsLink || hasLink) && r.groups.all { g -> g.any { contains(t, it) } }
        }
        if (hits.isEmpty()) return null
        val sorted = hits.sortedByDescending { BAND_ORDER.indexOf(it.band) }
        val top = sorted.first()
        return Match(sorted.map { it.id }, top.band, top.plain, top.action)
    }

    companion object {
        private const val ASSET =
            "flutter_assets/assets/data/demo/message_check_rules.json"
        private val BAND_ORDER = listOf("NO_STRONG_SIGNS", "CHECK", "STOP", "PROTECT")
        private val LINK = Regex(
            """(https?://|www\.|\b[a-z0-9-]+\.(com|au|help|info|xyz|top|net|org|link|site|online|shop|app)\b)"""
        )

        @Volatile private var cached: DemoRules? = null

        fun load(context: Context): DemoRules {
            cached?.let { return it }
            val json = context.assets.open(ASSET).bufferedReader().use { it.readText() }
            return parse(json).also { cached = it }
        }

        fun parse(json: String): DemoRules {
            val root = JSONObject(json)
            val arr = root.getJSONArray("rules")
            val rules = (0 until arr.length()).map { i ->
                val r = arr.getJSONObject(i)
                val groups = r.getJSONArray("groups")
                Rule(
                    id = r.getString("id"),
                    band = r.getString("band"),
                    groups = (0 until groups.length()).map { gi ->
                        val g = groups.getJSONArray(gi)
                        (0 until g.length()).map { g.getString(it).lowercase() }
                    },
                    needsLink = r.optBoolean("needs_link", false),
                    plain = r.optString("plain", ""),
                    action = r.optString("action", ""),
                )
            }
            val u = root.optJSONObject("unreadable")
            val exact = u?.optJSONArray("exact")?.let { a ->
                (0 until a.length()).map { a.getString(it).lowercase() }.toSet()
            } ?: emptySet()
            val regex = u?.optJSONArray("regex")?.let { a ->
                (0 until a.length()).map { Regex(a.getString(it)) }
            } ?: emptyList()
            val acted = root.optJSONObject("already_acted")
            val steps = acted?.optJSONArray("steps")?.let { a ->
                (0 until a.length()).map { a.getString(it) }
            } ?: emptyList()
            return DemoRules(root.optString("version", "demo"), rules, exact, regex,
                u?.optInt("min_length", 4) ?: 4,
                acted?.optString("headline", "") ?: "", steps)
        }

        /** Lowercase, collapse whitespace. */
        fun normalise(s: String): String =
            s.lowercase().replace(Regex("\\s+"), " ").trim()

        /** Single words match whole words ("nab" not in "unable"); phrases match as text. */
        private fun contains(text: String, phrase: String): Boolean =
            if (phrase.contains(' ') || phrase.contains('-')) text.contains(phrase)
            else Regex("\\b${Regex.escape(phrase)}\\b").containsMatchIn(text)
    }
}

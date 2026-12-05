package au.pausentry.pausentry

import android.content.Context
import org.json.JSONObject

/**
 * DEMO rule matcher for the message-checks proof of concept.
 * Reads assets/data/demo/message_check_rules.json (bundled by Flutter).
 * Deterministic phrase matching, on the device. The text passed to [match]
 * is never stored or logged; only matched rule ids leave this class.
 */
class DemoRules private constructor(val version: String, private val rules: List<Rule>) {

    data class Rule(
        val id: String,
        val band: String,
        val groups: List<List<String>>,
        val needsLink: Boolean,
    )

    data class Match(val ruleIds: List<String>, val band: String)

    /** Returns the matching rules (highest band first), or null. */
    fun match(text: String): Match? {
        val t = normalise(text)
        if (t.isEmpty()) return null
        val hasLink = LINK.containsMatchIn(t)
        val hits = rules.filter { r ->
            (!r.needsLink || hasLink) && r.groups.all { g -> g.any { contains(t, it) } }
        }
        if (hits.isEmpty()) return null
        val band = hits.maxByOrNull { BAND_ORDER.indexOf(it.band) }!!.band
        return Match(hits.map { it.id }, band)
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
                )
            }
            return DemoRules(root.optString("version", "demo"), rules)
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

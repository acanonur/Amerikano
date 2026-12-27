package com.amerikano.kut.settings

import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import com.amerikano.core.Action
import com.amerikano.core.BotLevel
import com.amerikano.core.GameJson
import com.amerikano.kut.text.L10n
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer

enum class CardScale(val titleKey: String, val hand: Dp, val meld: Dp, val tray: Dp) {
    normal("settings.cardNormal", 96.dp, 64.dp, 84.dp),
    large("settings.cardLarge", 112.dp, 72.dp, 96.dp),
    extraLarge("settings.cardExtraLarge", 128.dp, 80.dp, 108.dp),
}

enum class GameSpeed(private val waiting: Double, val animation: Float) {
    slow(1.0, 1.35f), normal(0.6, 1.0f), fast(0.3, 0.7f);

    /** Milliseconds a computer waits before a move. A discard gets the longest look: it is the move others can use. */
    fun pause(before: Action): Long {
        val base = when (before) {
            Action.DrawDeck, Action.DrawDiscard -> 900
            is Action.Discard -> 1300
            is Action.Open, is Action.NewGroup -> 1700
            Action.Claim -> 1000
            else -> 1100
        }
        return (base * waiting).toLong()
    }
}

enum class AppLanguage { system, tr, en }

/** Everything the player can choose. Kept on this phone only. Each property is Compose state. */
object AppSettings {
    private var store: SharedPreferences? = null
    private val saved = ArrayList<Saved<*>>()          // must come before the settings below
    private val names = MapSerializer(String.serializer(), String.serializer())

    var cardScale by Saved(CardScale.normal, { p, k -> p.enum<CardScale>(k) }, { e, k, v -> e.putString(k, v.name) }, "cardScale")
    var fourColorDeck by flag("fourColorDeck", true)
    var gameSpeed by Saved(GameSpeed.slow, { p, k -> p.enum<GameSpeed>(k) }, { e, k, v -> e.putString(k, v.name) }, "gameSpeed")
    var language by Saved(AppLanguage.system, { p, k -> p.enum<AppLanguage>(k) }, { e, k, v -> e.putString(k, v.name) }, "language")
    var soundOn by flag("soundOn", true)
    var hapticsOn by flag("hapticsOn", true)
    var hasSeenTutorial by flag("hasSeenTutorial", false)
    /** The last answers in "New game", so the next game starts with the same ones. */
    var lastPlayerCount by number("lastPlayerCount", 4)
    var lastBotLevel by Saved<BotLevel?>(null, { p, k -> p.enum<BotLevel>(k) }, { e, k, v -> e.putString(k, v?.name) }, "lastBotLevel")
    /** Hands per game: 4, 8 or 0 for the whole list. */
    var gameLength by number("gameLength", 4)
    /** "Do you want it?" for every thrown card, not only for the useful ones. */
    var askEveryCard by flag("askEveryCard", false)
    /** People she has reported (see `Blocked`): account → the name at that time. */
    var blocked by Saved<Map<String, String>>(
        emptyMap(), { p, k -> p.getString(k, null)?.let { runCatching { GameJson.decodeFromString(names, it) }.getOrNull() } },
        { e, k, v -> e.putString(k, GameJson.encodeToString(names, v)) }, "blocked",
    )

    fun load(context: Context) {
        store = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
        for (s in saved) s.read()
        applyLanguage(context.resources.configuration)
    }

    fun choose(language: AppLanguage) { this.language = language; applyLanguage(null) }

    private var phoneIsTurkish = true

    /** `phone`: the phone's settings, when they are new. They count while the language is "same as the phone". */
    fun applyLanguage(phone: Configuration?) {
        if (phone != null) phoneIsTurkish = phone.locales[0].language == "tr"
        L10n.turkish = when (language) {
            AppLanguage.tr -> true
            AppLanguage.en -> false
            AppLanguage.system -> phoneIsTurkish
        }
    }

    // MARK: Plumbing

    private inline fun <reified E : Enum<E>> SharedPreferences.enum(key: String): E? =
        getString(key, null)?.let { name -> enumValues<E>().firstOrNull { it.name == name } }
    private fun flag(key: String, default: Boolean) = Saved(default, { p, k -> p.getBoolean(k, default) }, { e, k, v -> e.putBoolean(k, v) }, key)
    private fun number(key: String, default: Int) = Saved(default, { p, k -> p.getInt(k, default) }, { e, k, v -> e.putInt(k, v) }, key)

    private class Saved<T>(
        private val default: T, private val reader: (SharedPreferences, String) -> T?,
        private val writer: (SharedPreferences.Editor, String, T) -> Unit, private val key: String,
    ) {
        private var value by mutableStateOf(default)
        init { saved.add(this) }
        fun read() { store?.let { p -> value = (if (p.contains(key)) reader(p, key) else null) ?: default } }
        operator fun getValue(owner: Any?, property: Any?): T = value
        operator fun setValue(owner: Any?, property: Any?, new: T) {
            value = new
            store?.edit { writer(this, key, new) }
        }
    }
}

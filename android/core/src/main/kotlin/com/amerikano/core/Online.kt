package com.amerikano.core

import java.text.Normalizer
import java.util.Locale
import kotlin.math.ceil

/** How a table is put together and when it starts. Times are in seconds. Must match `LobbyPolicy` in Swift. */
object LobbyPolicy {
    const val minPlayers = 3
    const val maxPlayers = 5
    /** A random table always has four seats; computers fill the ones nobody took. */
    const val quickTableSize = 4
    /** A random table starts this long after it was opened... */
    const val quickWait = 20.0
    /** ...but when somebody joins, at least this much time is left. */
    const val quickWaitAfterJoin = 10.0
    /** How long a person has to say whether they want the thrown card. Offline there is no clock. */
    const val claimWindow = 8.0
    const val quickHands = 4
    /** After a turn ran out of time the next one is short: the person is probably gone. With their first move they get the rest of the normal time. */
    const val turnLimitAfterMiss = 30.0
    /** What "more time" adds, and how often in one turn. */
    const val extraTime = 60.0
    const val extensions = 2
    val quickConfig = RuleConfig(handsToPlay = quickHands)

    fun startAfterJoin(now: Double, current: Double): Double = maxOf(current, now + quickWaitAfterJoin)

    fun shouldStart(now: Double, startsAt: Double, humans: Int, tableSize: Int): Boolean = humans >= tableSize || now >= startsAt

    fun botsNeeded(humans: Int, tableSize: Int): Int = maxOf(0, maxOf(tableSize, minPlayers) - humans)

    /** How many computers the host can choose: the table must end up with 3 to 5 players. */
    fun botOptions(humans: Int): List<Int> =
        if (humans !in 1..maxPlayers) emptyList() else (0 until maxPlayers).filter { humans + it in minPlayers..maxPlayers }

    fun tableSize(humans: Int, bots: Int): Int = (humans + maxOf(0, bots)).coerceIn(minPlayers, maxPlayers)

    /** The code of a table is five of these. No I, O, 0 and 1: they are easily mixed up. */
    const val codeLetters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

    /**
     * The code of a table out of what was typed or pasted. Messengers copy a whole message, so it may be a word of the invitation
     * ("Bir El Daha’da masama katıl! Kod: PANA7").
     */
    fun tableCode(typed: String): String =
        typed.split(Regex("\\s+")).lastOrNull { word -> word.length == 5 && word.all { it in codeLetters } }
            ?: typed.filter { it.isLetterOrDigit() }.uppercase(Locale.ROOT).take(8)

    val botNamePool = listOf("Ayşe", "Mehmet", "Zeynep", "Kemal", "Elif", "Burak", "Selin", "Can")

    /** Computer names nobody at the table already has. When the pool runs out the names are numbered. */
    fun botNames(count: Int, avoiding: List<String>, pool: List<String> = botNamePool.shuffled()): List<String> {
        val taken = avoiding.toHashSet()
        val result = ArrayList<String>()
        for (name in pool) if (result.size < count && taken.add(name)) result.add(name)
        var n = 1
        while (result.size < count) { val name = "Bot $n"; n += 1; if (taken.add(name)) result.add(name) }
        return result
    }

    /** Time for a turn: shorter at a table of strangers, and short after a turn that ran out of time. */
    fun turnLimit(quick: Boolean, missedTurns: Int = 0): Double {
        val base = if (quick) 90.0 else 180.0
        return if (missedTurns > 0) minOf(base, turnLimitAfterMiss) else base
    }
}

/** Remembers how many turns in a row ran out of time for every seat. Lives on the host only. */
class AwayTracker {
    private val missed = HashMap<Int, Int>()
    fun missedTurns(seat: Int): Int = missed[seat] ?: 0
    /** True when the computer should now play this seat. */
    fun timedOut(seat: Int): Boolean {
        missed[seat] = missedTurns(seat) + 1
        return missedTurns(seat) >= autopilotAfter
    }
    fun acted(seat: Int) { missed.remove(seat) }
    companion object { const val autopilotAfter = 2 }
}

/**
 * The clock of her own turn, as her phone watches it. Nobody who is doing something is hurried: the phone then asks for more time
 * by itself. Only somebody who does nothing is reminded, in steps of ten seconds. Must match `TurnWatch` in Swift.
 */
class TurnWatch {
    sealed interface Step {
        /** Nothing to do for so many seconds. */
        data class Wait(val seconds: Double) : Step
        /** She is busy: ask the referee for more time, once. */
        data object Ask : Step
        /** She does nothing: say how many seconds are left. After `wait` seconds that is no longer true. */
        data class Remind(val seconds: Int, val wait: Double) : Step
    }

    private var turn = ""
    private var asked = 0
    private var askedAt: Double? = null
    private var busyUntil: Double? = null
    /** How wrong this phone's clock is, when that can be seen. */
    private var wrong = 0.0

    /** She can still get more time in this turn. */
    val canAsk: Boolean get() = asked < LobbyPolicy.extensions

    /** She did something. Whoever looks at the tray or at a panel does not touch anything for a while (`reading`). */
    fun touched(now: Double, reading: Boolean = false) { busyUntil = maxOf(busyUntil ?: 0.0, now + if (reading) 60 else 20) }

    /** What to do now. `turn` names the turn, `full` is the longest time a turn can begin with at this table. */
    fun step(turn: String, deadline: Double, full: Double, drawing: Boolean, now: Double): Step {
        if (turn != this.turn) {
            val left = deadline - now
            this.turn = turn
            asked = 0
            askedAt = null
            busyUntil = null
            // A turn that has just begun has some time left, and never more than `full`: or else this phone's clock is wrong.
            wrong = if (left > 0 && left < full + 5) 0.0 else left - full
        }
        val left = deadline - now - wrong
        val limit = if (drawing) WARNING_TO_DRAW else WARNING
        if (left > limit) return Step.Wait(left - limit)
        askedAt?.let { if (now < it + 8) return Step.Wait(it + 8 - now) }       // the answer is on its way
        if (canAsk && busyUntil.let { it != null && now <= it }) { asked += 1; askedAt = now; return Step.Ask }
        val tens = maxOf(1.0, ceil(left / 10))                                // when the time is over, the referee's answer is already on its way
        return Step.Remind(tens.toInt() * 10, if (left > 0) left - (tens - 1) * 10 else 10.0)
    }

    private companion object {
        /** From here on she is reminded. A turn after a missed one has only 30 seconds: she first reads that it is her turn. */
        const val WARNING = 30.0
        const val WARNING_TO_DRAW = 20.0
    }
}

/** Another turn, another name. */
val GameState.turnName: String get() = "$handIndex-$current-${players[current].turnsTaken - if (phase == Phase.play) 1 else 0}"

/** A person left: the computer takes the seat with their name, and their account is no longer accepted for it. */
fun GameState.withBotAt(seat: Int, level: BotLevel = BotLevel.normal): GameState {
    if (seat !in players.indices || players[seat].isBot) return this
    return copy().also { s ->
        s.update(seat) { it.copy(isBot = true, botLevel = level, uid = null, away = null) }
        s.addLog("${players[seat].name} masadan ayrıldı, bilgisayar devam ediyor")
    }
}

/** Marks a person as away (the computer plays the seat) or back. */
fun GameState.withAway(seat: Int, away: Boolean): GameState {
    if (seat !in players.indices || players[seat].isBot || players[seat].isAway == away) return this
    return copy().also { s ->
        s.update(seat) { it.copy(away = if (away) true else null) }
        s.addLog(if (away) "${players[seat].name} uzakta, bilgisayar oynuyor" else "${players[seat].name} döndü")
    }
}

/** The host's answer when a person's time runs out: the draw and one discard are played for them. Null: nothing to do. */
fun GameState.afterTimeout(seat: Int, tracker: AwayTracker): GameState? {
    if (seat !in players.indices || players[seat].isBot || current != seat || (phase != Phase.draw && phase != Phase.play)) return null
    var s = if (tracker.timedOut(seat)) withAway(seat, true) else this
    var played = false
    repeat(2) {
        if (s.current != seat) return@repeat
        val action = Bot.timeoutAction(s, seat) ?: return@repeat
        try { s = s.applying(action, seat); played = true } catch (_: GameError) { }
    }
    return if (played) s else null
}

/**
 * Names are the only thing strangers can show each other at a table. Rude ones are not shown (the apps put "Player 2"
 * there). Must match `NameRules` in Swift.
 */
object NameRules {
    /** Bad wherever they stand in a word, and bad only as a word of their own (many real names contain these). */
    private val anywhere = listOf("orospu", "orosbu", "siktir", "sikerim", "sikey", "sikis", "sikik", "yarrak", "amcik", "gotveren",
        "pezevenk", "fuck", "nigger", "nigga", "faggot", "asshole")
    private val alone = setOf("sik", "got", "pic", "pust", "amk", "aq", "ibne", "gavat", "kavat", "kaltak", "kahpe", "surtuk",
        "fahise", "yarak", "cunt", "bitch", "whore", "slut", "shit", "pussy", "porn", "porno", "penis",
        "vagina", "vajina", "rape", "rapist", "hitler", "nazi")
    private val lookalikes = mapOf('ı' to 'i', '0' to 'o', '1' to 'i', '3' to 'e', '4' to 'a', '5' to 's', '@' to 'a', '$' to 's', '!' to 'i')

    fun isPolite(name: String): Boolean {
        // "S1KTİR" is read as "siktir": plain letters, no accents, no capitals, digits as the letters they stand for.
        val plain = Normalizer.normalize(name, Normalizer.Form.NFKD)
            .filter { it.category != CharCategory.NON_SPACING_MARK && it.category != CharCategory.FORMAT }.lowercase(Locale.ROOT)
        val words = plain.map { lookalikes[it] ?: it }.joinToString("").split(Regex("[^a-z]+"))
        return words.none { word -> word in alone || anywhere.any { it in word } }
    }

    /**
     * What people at a table see of a name that comes from a Google account: the first name. At a table of strangers the
     * family name is nobody's business. Titles ("Dr.") are skipped, an initial ("J.")
     * is not; empty when there is nothing to show.
     */
    fun firstName(full: String): String =
        full.map { if (it.isWhitespace()) ' ' else it }.joinToString("").split(' ').firstOrNull { !(it.length > 2 && it.endsWith(".")) && it.any(Char::isLetter) }.orEmpty()
}

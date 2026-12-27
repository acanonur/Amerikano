package com.amerikano.core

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
    const val turnLimitAfterMiss = 30.0
    val quickConfig = RuleConfig(handsToPlay = quickHands)

    fun startAfterJoin(now: Double, current: Double): Double = maxOf(current, now + quickWaitAfterJoin)

    fun shouldStart(now: Double, startsAt: Double, humans: Int, tableSize: Int): Boolean = humans >= tableSize || now >= startsAt

    fun botsNeeded(humans: Int, tableSize: Int): Int = maxOf(0, maxOf(tableSize, minPlayers) - humans)

    /** How many computers the host can choose: the table must end up with 3 to 5 players. */
    fun botOptions(humans: Int): List<Int> =
        if (humans !in 1..maxPlayers) emptyList() else (0 until maxPlayers).filter { humans + it in minPlayers..maxPlayers }

    fun tableSize(humans: Int, bots: Int): Int = (humans + maxOf(0, bots)).coerceIn(minPlayers, maxPlayers)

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

package com.amerikano.kut.online

import com.amerikano.core.NameRules
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L

/**
 * People she has reported. They are blocked at the same time: their name is not shown any more, and random tables where
 * they sit are left out. The list stays on this phone, and nobody is told.
 */
object Blocked {
    /** Account → the name at that time, so that Settings can say who it is. */
    val people: Map<String, String> get() = AppSettings.blocked

    fun has(uid: String?) = uid != null && uid in people
    fun add(uid: String, name: String) { AppSettings.blocked = people + (uid to name) }
    fun remove(uid: String) { AppSettings.blocked = people - uid }
    fun clear() { AppSettings.blocked = emptyMap() }

    /** True when this phone does not show the name: the person is blocked, or the name is rude. */
    fun hides(name: String, uid: String?) = has(uid) || !NameRules.isPolite(name)
    /** What is shown instead: "Player 2". */
    fun standIn(seat: Int) = L("common.player") + " ${seat + 1}"
}

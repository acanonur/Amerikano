package com.amerikano.kut.session

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.annotation.RawRes
import com.amerikano.kut.R
import com.amerikano.kut.settings.AppSettings
import java.lang.ref.WeakReference

/** The game's own sounds (made by Tools/make_sounds.py, the same files as on the iPhone). They never stop music or a radio. */
enum class Sound(@param:RawRes private val file: Int) {
    SLIDE(R.raw.card_slide), PLACE(R.raw.card_place), TICK(R.raw.tick), YOUR_TURN(R.raw.your_turn), OFFER(R.raw.offer),
    OPENED(R.raw.opened), WON(R.raw.won);

    private var id = 0

    fun play() {
        if (AppSettings.soundOn && id != 0) pool?.play(id, 1f, 1f, 1, 0, 1f)
    }

    companion object {
        private var pool: SoundPool? = null

        fun load(context: Context) {
            val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
            val pool = SoundPool.Builder().setMaxStreams(4).setAudioAttributes(attributes).build()
            for (s in entries) s.id = pool.load(context, s.file, 1)
            this.pool = pool
        }
    }
}

/** Little vibrations and sounds for the player's own taps. Moves on the table have their sounds in `Flight.kt`. */
object Feedback {
    private var view = WeakReference<View>(null)
    /** The window the vibrations go through (they then follow the phone's own setting and need no permission). */
    fun attach(view: View) { this.view = WeakReference(view) }

    private fun touch(constant: Int) { if (AppSettings.hapticsOn) view.get()?.performHapticFeedback(constant) }
    private fun strong() = touch(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS)

    /** Select, undo, sort. */
    fun tap() { touch(HapticFeedbackConstants.VIRTUAL_KEY); Sound.TICK.play() }
    /** She made a move; the table plays its sound. */
    fun move() = strong()
    /** "Your turn": felt as well as heard, for phones that lie on the table. */
    fun yourTurn() { strong(); Sound.YOUR_TURN.play() }
    /** "Do you want this card?" */
    fun offer() { strong(); Sound.OFFER.play() }
    /** A finished hand she won. */
    fun won() { strong(); Sound.WON.play() }
}

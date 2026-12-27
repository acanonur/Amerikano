package com.amerikano.kut.game

import androidx.compose.ui.Alignment
import androidx.compose.ui.geometry.Offset
import com.amerikano.kut.ui.CARD_ASPECT
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor

/**
 * Where every card of the hand lies (docs/DESIGN.md §5). Plain numbers in dp, measured from the top left corner of the card
 * area; the cards start `LIFT` below the top, so a card that is picked up has room.
 */
class HandLayout private constructor(val cardW: Float) {
    /** Cards that belong together, with their name below and, if one is `missing`, a dashed place for it. `FREE` holds a place for a card still to come. */
    class Bunch(val ids: List<Int>, val caption: String?, val missing: Boolean = false)
    class Caption(val text: String, val at: Offset, val width: Float)

    val cardH = cardW * CARD_ASPECT
    val places = HashMap<Int, Offset>()
    val captions = ArrayList<Caption>()
    val gaps = ArrayList<Offset>()
    var height = cardH + LIFT
        private set
    var step = 0f
        private set
    var rowStep = 0f
        private set

    /**
     * Where "yeni" stands on a card: at the bottom in the middle, or at the left when the next card lies on top of it. Null when the
     * next row or the name of a group hides the bottom.
     */
    fun badgeOn(id: Int): Alignment? {
        val at = places[id] ?: return null
        fun covers(p: Offset, width: Float) = p.x < at.x + cardW && p.x + width > at.x && p.y < at.y + cardH && p.y >= at.y
        if (places.values.any { it.y > at.y && covers(it, cardW) } || captions.any { covers(it.at, it.width) }) return null
        return if (places.values.any { it.x > at.x && covers(it, cardW) }) Alignment.BottomStart else Alignment.BottomCenter
    }

    /** The card at this point: the one that lies on top. A finger that lands just beside a card means that card. */
    fun cardAt(p: Offset, order: List<Int>, selected: Int?): Int? {
        fun hit(id: Int, lift: Float = 0f): Boolean {
            val at = places[id] ?: return false
            return p.x in at.x..at.x + cardW && p.y in at.y - lift..at.y - lift + cardH
        }
        if (selected != null && hit(selected, LIFT)) return selected
        order.lastOrNull { hit(it) }?.let { return it }
        fun distance(id: Int): Float {
            val at = places[id] ?: return Float.MAX_VALUE
            return (p - Offset(p.x.coerceIn(at.x, at.x + cardW), p.y.coerceIn(at.y, at.y + cardH))).getDistance()
        }
        return order.minByOrNull { distance(it) }?.takeIf { distance(it) <= NEAR }
    }

    /** The nearest gap for a card that is being dragged, so no drop ever misses. Null: far away from the hand. */
    fun slotAt(p: Offset, order: List<Int>, width: Float): Int? {
        if (p.x < -60 || p.x > width + 60 || p.y < -60 || p.y > height + 60) return null
        return order.indices.minByOrNull { k ->
            val at = places[order[k]] ?: return@minByOrNull Float.MAX_VALUE
            val next = order.getOrNull(k + 1)?.let { places[it] }
            val lastInRow = next == null || abs(next.y - at.y) > 1 || next.x < at.x
            val middle = Offset(at.x + (if (lastInRow) cardW else step) / 2, at.y + minOf(cardH, maxOf(rowStep, 1f)) / 2)
            Offset(p.x - middle.x, (p.y - middle.y) * 0.8f).getDistance()
        }
    }

    companion object {
        const val LIFT = 24f
        const val CAPTION = 30f
        /** The next card lies at most this far away (in card widths): the wider the better to tap, but it stays one hand of cards. */
        const val WIDEST = 0.86f
        const val FREE = -1
        private const val NEAR = 14f

        /**
         * One free hand: balanced rows, top row first. `room`: the most cards she holds during this turn. The rows are made
         * for that many, so the drawn card takes a free place and no other card moves.
         */
        fun plain(ids: List<Int>, room: Int, width: Float, cardW: Float): HandLayout {
            val out = HandLayout(cardW)
            val n = maxOf(ids.size, room)
            if (n == 0) return out
            val perRowAtMost = maxOf(1, floor((width - cardW) / maxOf(34f, 0.36f * cardW)).toInt() + 1)
            var rows = ceil(n / perRowAtMost.toFloat()).toInt().coerceIn(1, 3)
            var perRow: Int
            var step: Float
            while (true) {
                perRow = ceil(n / rows.toFloat()).toInt()
                step = if (perRow > 1) minOf(WIDEST * cardW, (width - cardW) / (perRow - 1)) else WIDEST * cardW
                if (step >= 0.32f * cardW || rows >= n) break
                rows += 1
            }
            out.step = maxOf(step, 1f)
            out.rowStep = 0.62f * out.cardH
            ids.forEachIndexed { i, id -> out.places[id] = Offset(i % perRow * out.step, LIFT + i / perRow * out.rowStep) }
            out.height = (ceil(n / perRow.toFloat()) - 1) * out.rowStep + out.cardH + LIFT
            return out
        }

        /**
         * Bunches with visible gaps and a name under each. As few rows as possible while nearly half of every card shows, because
         * each row takes room from the table. Then the cards lie as far apart as these rows allow.
         */
        fun grouped(bunches: List<Bunch>, width: Float, cardW: Float): HandLayout {
            /** From -8 (0.30 of a card) over 0 (0.62) to 6 (`WIDEST`). */
            fun packed(notch: Int) = pack(bunches, width, cardW, (0.62f + 0.04f * notch) * cardW)
            var notch = -4
            var best = packed(notch)
            while (best.second > 3 && notch > -8) { notch -= 1; best = packed(notch) }
            while (notch < 6) {
                val wider = packed(notch + 1)
                if (wider.second > best.second) break
                notch += 1
                best = wider
            }
            return best.first
        }

        private fun pack(bunches: List<Bunch>, width: Float, cardW: Float, step: Float): Pair<HandLayout, Int> {
            val out = HandLayout(cardW)
            out.step = step
            out.rowStep = 0.62f * out.cardH + CAPTION
            val between = maxOf(14f, 0.24f * cardW)
            fun rowTop(row: Int) = LIFT + row * out.rowStep
            var x = 0f
            var row = 0
            for (b in bunches) {
                val count = b.ids.size + if (b.missing) 1 else 0
                if (count == 0) continue
                val whole = (count - 1) * step + cardW
                if (x > 0 && (x + whole > width + 0.5f && whole <= width + 0.5f || x + cardW > width + 0.5f)) { row += 1; x = 0f }
                var start = x
                var inRow = 0
                // A bunch that goes on in the next row has its name there too: the name above it belongs to other cards.
                fun nameIt() {
                    if (inRow > 0 && b.caption != null) out.captions.add(Caption(b.caption, Offset(start, rowTop(row) + 0.62f * out.cardH + 1), (inRow - 1) * step + cardW))
                }
                for (i in 0 until count) {
                    if (x > 0 && x + cardW > width + 0.5f && inRow > 0) { nameIt(); row += 1; x = 0f; start = 0f; inRow = 0 }
                    val at = Offset(x, rowTop(row))
                    x += step
                    if (b.ids.getOrNull(i) == FREE) continue
                    if (i < b.ids.size) out.places[b.ids[i]] = at else out.gaps.add(at)
                    inRow += 1
                }
                nameIt()
                x = x - step + cardW + between
            }
            out.height = row * out.rowStep + out.cardH + LIFT
            return out to row + 1
        }
    }
}

package com.amerikano.core

import java.security.SecureRandom

internal interface Bits { fun next(): ULong }

/** SplitMix64, the same as `SeededRNG` in Swift. */
internal class SeededBits(private var state: ULong) : Bits {
    override fun next(): ULong {
        state += 0x9E37_79B9_7F4A_7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58_476D_1CE4_E5B9uL
        z = (z xor (z shr 27)) * 0x94D0_49BB_1331_11EBuL
        return z xor (z shr 31)
    }
}

internal object SystemBits : Bits {
    private val random = SecureRandom()
    override fun next(): ULong = random.nextLong().toULong()
}

/** A number below `bound`, chosen exactly as Swift's `Int.random(in:using:)` does (Lemire's method). */
internal fun Bits.below(bound: Int): Int {
    val b = bound.toULong()
    var x = next()
    if (x * b < b) {
        val t = (0uL - b) % b
        while (x * b < t) x = next()
    }
    // The upper 64 bits of x * b; b is smaller than 2^32, so two half products are enough.
    return (((x shr 32) * b + (((x and 0xFFFF_FFFFuL) * b) shr 32)) shr 32).toInt()
}

/** The same order as Swift's `shuffle(using:)` gives, so a seed deals the same cards on both kinds of phone. */
internal fun <T> MutableList<T>.shuffleLikeSwift(bits: Bits) {
    for (i in 0 until size - 1) {
        val j = i + bits.below(size - i)
        val old = this[i]; this[i] = this[j]; this[j] = old
    }
}

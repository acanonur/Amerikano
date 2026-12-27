package com.amerikano.kut.session

import com.amerikano.core.GameJson
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import java.io.File
import java.util.concurrent.atomic.AtomicReference

/** One thing kept in one file. It is written a moment after the last change, and there is never half of it. */
class SaveFile<T : Any>(private val format: KSerializer<T>) {
    private var file: File? = null
    /** The last change, until it is written: so none is lost, and nothing is written after `clear()`. */
    private val pending = AtomicReference<T?>()
    private var waiting: Job? = null
    private val scope: CoroutineScope = MainScope()

    fun open(file: File): T? {
        this.file = file
        pending.set(null)
        return read()
    }

    fun save(value: T) {
        if (file == null) return
        pending.set(value)
        waiting?.cancel()
        waiting = scope.launch {
            delay(300)
            withContext(Dispatchers.IO) { write() }
        }
    }

    /** Writes a waiting change right now (the app goes to the background). */
    fun flush() {
        waiting?.cancel()
        write()
    }

    fun read(): T? = runCatching { GameJson.decodeFromString(format, file!!.readText()) }.getOrNull()

    fun clear() {
        waiting?.cancel()
        synchronized(this) {
            pending.set(null)
            file?.delete()
        }
    }

    @Synchronized
    private fun write() {
        val value = pending.getAndSet(null) ?: return
        val target = file ?: return
        // First a second file, then the exchange: a phone that dies in between still has the old one.
        val fresh = File(target.path + ".new")
        runCatching {
            fresh.writeText(GameJson.encodeToString(format, value))
            fresh.renameTo(target)
        }
    }
}

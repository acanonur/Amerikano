@file:OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)

package com.amerikano.kut

import com.amerikano.kut.session.SaveFile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.util.concurrent.Executors

/** Leaving a table, or the app, in the very moment in which it is saved. With real threads and many files at once. */
class SaveFileTest {
    @get:Rule val folder = TemporaryFolder()
    private val game = List(20_000) { it }

    @Before fun aMainThread() = Dispatchers.setMain(Executors.newSingleThreadExecutor().asCoroutineDispatcher())
    @After fun noMainThread() = Dispatchers.resetMain()

    private fun whileTheyAreWritten(then: (SaveFile<List<Int>>) -> Unit) = runBlocking(Dispatchers.Main) {
        val files = List(300) { number -> SaveFile(ListSerializer(Int.serializer())).also { it.open(folder.root.resolve("$number.json")) } }
        files.forEach { it.save(game) }
        delay(301)
        files.forEach { then(it); delay(1) }
        delay(500)
        files
    }

    @Test
    fun `what she has left does not come back`() {
        val files = whileTheyAreWritten { it.clear() }
        assertEquals(0, files.count { it.read() != null })
    }

    @Test
    fun `the last move is saved when the app closes`() {
        var lost = 0
        whileTheyAreWritten { it.flush(); if (it.read() != game) lost++ }
        assertEquals(0, lost)
    }
}

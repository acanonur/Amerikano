package com.amerikano.core

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.SerialKind
import kotlinx.serialization.descriptors.StructureKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * tests/online/documents.txt says what the apps may write into the database, and CI compares it with what two phones really write.
 * So a field that only rare games have must be in it too, and one that nobody may see must not.
 */
@OptIn(ExperimentalSerializationApi::class)
class DocumentsTest {
    private val list = File(System.getProperty("golden"), "../../../tests/online/documents.txt").readLines()

    private fun listed(kind: String, name: String) = list.filter { it.startsWith("$kind $name.") }.map { it.removePrefix("$kind ") }.sorted()

    /** Every field of a type, also of what is in it, in the words of that list. */
    private fun fields(type: SerialDescriptor, name: String): List<String> = when (type.kind) {
        StructureKind.CLASS -> if (type.isInline) fields(type.getElementDescriptor(0), name)
            else List(type.elementsCount) { fields(type.getElementDescriptor(it), "$name.${type.getElementName(it)}") }.flatten()
        StructureKind.LIST -> fields(type.getElementDescriptor(0), "$name[]")
        PrimitiveKind.STRING, SerialKind.ENUM -> listOf("$name text")
        PrimitiveKind.BOOLEAN -> listOf("$name yes/no")
        else -> listOf("$name number")
    }

    @Test fun everyFieldOfAGameIsInTheList() {
        val never = setOf("state.seed number", "state.deck[].suit number")
        val game = fields(GameState.serializer().descriptor, "state")
        assertTrue(game.containsAll(never))
        assertEquals((game - never).sorted(), listed("rooms/*/views/*", "state"))
    }

    @Test fun everyRuleIsInTheList() = assertEquals(fields(RuleConfig.serializer().descriptor, "config").sorted(), listed("rooms/*", "config"))
}

package com.amerikano.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** The JSON both apps write to a room: exactly what Swift's JSONEncoder makes of the same types. */
val GameJson: Json = Json { ignoreUnknownKeys = true; encodeDefaults = true; explicitNulls = false }

/** Swift writes an enum case with values as `{"name":{...}}`. */
internal abstract class CaseSerializer<T>(name: String) : KSerializer<T> {
    override val descriptor: SerialDescriptor = buildClassSerialDescriptor(name)
    protected abstract fun write(value: T): Pair<String, Map<String, JsonElement>>
    protected abstract fun read(case: String, values: JsonObject): T?

    override fun serialize(encoder: Encoder, value: T) {
        val (case, values) = write(value)
        (encoder as JsonEncoder).encodeJsonElement(JsonObject(mapOf(case to JsonObject(values))))
    }

    override fun deserialize(decoder: Decoder): T {
        val (case, values) = (decoder as JsonDecoder).decodeJsonElement().jsonObject.entries.singleOrNull()
            ?: throw SerializationException("one case expected")
        return read(case, values.jsonObject) ?: throw SerializationException("unknown case $case")
    }

    protected fun JsonObject.int(key: String): Int = getValue(key).jsonPrimitive.int
    protected fun ints(list: List<Int>): JsonArray = JsonArray(list.map { JsonPrimitive(it) })
    protected fun JsonElement.ints(): List<Int> = jsonArray.map { it.jsonPrimitive.int }
}

internal object LayOffOptionSerializer : CaseSerializer<LayOffOption>("LayOffOption") {
    override fun write(value: LayOffOption) = when (value) {
        LayOffOption.RunLow -> "runLow" to emptyMap()
        LayOffOption.RunHigh -> "runHigh" to emptyMap()
        LayOffOption.SetAdd -> "setAdd" to emptyMap()
        is LayOffOption.Swap -> "swap" to mapOf("joker" to JsonPrimitive(value.joker))
    }
    override fun read(case: String, values: JsonObject): LayOffOption? = when (case) {
        "runLow" -> LayOffOption.RunLow
        "runHigh" -> LayOffOption.RunHigh
        "setAdd" -> LayOffOption.SetAdd
        "swap" -> LayOffOption.Swap(values.int("joker"))
        else -> null
    }
}

internal object ActionSerializer : CaseSerializer<Action>("Action") {
    private val plain = mapOf(
        "drawDeck" to Action.DrawDeck, "drawDiscard" to Action.DrawDiscard, "claim" to Action.Claim, "nextHand" to Action.NextHand,
        "moreTime" to Action.MoreTime, "leaveTable" to Action.LeaveTable, "imBack" to Action.ImBack, "passClaim" to Action.PassClaim,
    )

    override fun write(value: Action): Pair<String, Map<String, JsonElement>> = when (value) {
        is Action.Open -> "open" to buildMap {
            put("groups", JsonArray(value.groups.map { ints(it) }))
            value.discard?.let { put("discard", JsonPrimitive(it)) }
        }
        is Action.LayOff -> "layOff" to mapOf(
            "card" to JsonPrimitive(value.card), "meld" to JsonPrimitive(value.meld),
            "option" to GameJson.encodeToJsonElement(LayOffOptionSerializer, value.option),
        )
        is Action.NewGroup -> "newGroup" to mapOf("cards" to ints(value.cards))
        is Action.Discard -> "discard" to mapOf("card" to JsonPrimitive(value.card))
        else -> plain.entries.first { it.value == value }.key to emptyMap()
    }

    override fun read(case: String, values: JsonObject): Action? = when (case) {
        "open" -> Action.Open(values.getValue("groups").jsonArray.map { it.ints() }, values["discard"]?.jsonPrimitive?.int)
        "layOff" -> Action.LayOff(values.int("card"), values.int("meld"),
            GameJson.decodeFromJsonElement(LayOffOptionSerializer, values.getValue("option")))
        "newGroup" -> Action.NewGroup(values.getValue("cards").ints())
        "discard" -> Action.Discard(values.int("card"))
        else -> plain[case]
    }
}

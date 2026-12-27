package dev.akash.cs3engine

import com.fasterxml.jackson.core.JsonToken
import com.fasterxml.jackson.core.io.JsonStringEncoder
import com.fasterxml.jackson.databind.DeserializationFeature
import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.databind.ObjectMapper
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import java.lang.reflect.InvocationTargetException
import java.lang.reflect.UndeclaredThrowableException

internal object Json {
    val mapper: ObjectMapper = jacksonObjectMapper()
        .configure(DeserializationFeature.FAIL_ON_UNKNOWN_PROPERTIES, false)

    fun result(id: JsonNode?, value: Any?): String = mapper.writeValueAsString(mapOf("id" to id, "result" to value))

    fun error(id: JsonNode?, t: Throwable): String {
        val cause = rootCause(t)
        val error = linkedMapOf<String, Any?>(
            "type" to cause.javaClass.name,
            "message" to (cause.message ?: cause.toString()),
            "trace" to cause.stackTrace.take(12).joinToString("\n") { "at $it" },
        )
        // A mark the app reads without knowing class names, with the limit the heap ran into.
        if (cause is OutOfMemoryError) {
            error["outOfMemory"] = true
            error["maxMemoryMb"] = Engine.maxMemoryMb()
        }
        return mapper.writeValueAsString(mapOf("id" to id, "error" to error))
    }

    /** Whether [t] is an out-of-memory error, past the wrappers [rootCause] strips. */
    fun outOfMemory(t: Throwable): Boolean = rootCause(t) is OutOfMemoryError

    /** The answer to a request the app cancelled (`cancel`): an error whose type, Cancelled, names no class. */
    fun cancelled(id: JsonNode?): String =
        mapper.writeValueAsString(mapOf("id" to id, "error" to mapOf("type" to "Cancelled", "message" to "the app cancelled it")))

    /**
     * An error answer for when [t] couldn't be written, as when a second out-of-memory error comes while writing the
     * first: preformatted around [id] and [t]'s class, with next to nothing to allocate. Failing even that, a constant,
     * which still ends the call where the channel matches answers itself (Android, iOS).
     */
    fun unwritten(id: JsonNode?, t: Throwable): String = try {
        val outOfMemory = if (outOfMemory(t)) ""","outOfMemory":true,"maxMemoryMb":${Engine.maxMemoryMb()}""" else ""
        """{"id":${idText(id)},"error":{"type":${quote(rootCause(t).javaClass.name)},"message":"$UNWRITTEN"$outOfMemory}}"""
    } catch (_: Throwable) {
        UNWRITTEN_ANSWER
    }

    /** [requestJson]'s id, read without building the whole request; null when it has none, or isn't JSON. */
    fun idOf(requestJson: String): JsonNode? {
        try {
            mapper.createParser(requestJson).use { parser ->
                if (parser.nextToken() != JsonToken.START_OBJECT) return null
                while (parser.nextToken() == JsonToken.FIELD_NAME) {
                    val name = parser.currentName()
                    parser.nextToken()
                    if (name == "id") return parser.readValueAsTree()
                    parser.skipChildren()
                }
            }
        } catch (_: Exception) {
        }
        return null
    }

    /**
     * [id] as it reads in JSON: numbers and strings, as requests carry them. Anything else is null, and so is a number that
     * isn't finite (1e400 parses as Infinity, which JSON can't write).
     */
    private fun idText(id: JsonNode?): String = when {
        id == null -> "null"
        id.isNumber -> if (id.isIntegralNumber || id.asDouble().isFinite()) id.asText() else "null"
        id.isTextual -> quote(id.asText())
        else -> "null"
    }

    private fun quote(text: String): String = "\"" + String(JsonStringEncoder.getInstance().quoteAsString(text)) + "\""

    private const val UNWRITTEN = "the engine could not write this call's error"
    private const val UNWRITTEN_ANSWER =
        """{"id":null,"error":{"type":"java.lang.OutOfMemoryError","message":"$UNWRITTEN","outOfMemory":true}}"""

    /** Strips the wrappers reflection and class initialisation put around plugin failures. */
    fun rootCause(t: Throwable): Throwable {
        var current = t
        while (true) {
            current = when (current) {
                is InvocationTargetException -> current.targetException ?: return current
                is ExceptionInInitializerError -> current.cause ?: return current
                is UndeclaredThrowableException -> current.undeclaredThrowable ?: return current
                else -> return current
            }
        }
    }
}

internal fun JsonNode.text(name: String): String =
    get(name)?.takeIf { it.isTextual }?.asText() ?: throw IllegalArgumentException("missing string param '$name'")

internal fun JsonNode.optText(name: String): String? = get(name)?.takeIf { it.isTextual }?.asText()

internal fun JsonNode.int(name: String, default: Int): Int = get(name)?.takeIf { it.canConvertToInt() }?.asInt() ?: default

internal fun JsonNode.long(name: String, default: Long): Long = get(name)?.takeIf { it.isNumber }?.asLong() ?: default

/** A param as plain Kotlin (a boolean, number, string, list or map); null when it's absent or null. */
internal fun JsonNode.value(name: String): Any? =
    get(name)?.takeUnless { it.isNull }?.let { Json.mapper.treeToValue(it, Any::class.java) }

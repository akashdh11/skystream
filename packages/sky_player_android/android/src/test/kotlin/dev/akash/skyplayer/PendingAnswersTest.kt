package dev.akash.skyplayer

import org.junit.Assert.assertEquals
import org.junit.Test

class PendingAnswersTest {
    private val given = mutableListOf<String>()
    private val pending = PendingAnswers()

    private fun ask(name: String, otherwise: String): (Result<String>) -> Unit =
        pending.once(otherwise) { given += "$name ${it.getOrElse { e -> e.message }}" }

    @Test
    fun `the first answer counts, and no other`() {
        val answer = ask("a", otherwise = "none")
        answer(Result.success("yes"))
        answer(Result.success("again"))
        answer(Result.failure(Exception("broken")))
        pending.giveUp()
        assertEquals(listOf("a yes"), given)
    }

    @Test
    fun `an error is an answer`() {
        val answer = ask("a", otherwise = "none")
        answer(Result.failure(Exception("broken")))
        pending.giveUp()
        assertEquals(listOf("a broken"), given)
    }

    @Test
    fun `giving up answers what still waits, in the order it was asked`() {
        ask("a", otherwise = "none")
        val answer = ask("b", otherwise = "none")
        ask("c", otherwise = "nothing")
        answer(Result.success("yes"))
        pending.giveUp()
        assertEquals(listOf("b yes", "a none", "c nothing"), given)
    }

    @Test
    fun `an answer that comes after giving up is dropped`() {
        val answer = ask("a", otherwise = "none")
        pending.giveUp()
        answer(Result.success("late"))
        assertEquals(listOf("a none"), given)
    }

    @Test
    fun `an answer may ask again`() {
        pending.once("none") {
            given += "a ${it.getOrThrow()}"
            ask("b", otherwise = "none")
        }
        pending.giveUp()
        assertEquals(listOf("a none"), given)
        pending.giveUp()
        assertEquals(listOf("a none", "b none"), given)
    }
}

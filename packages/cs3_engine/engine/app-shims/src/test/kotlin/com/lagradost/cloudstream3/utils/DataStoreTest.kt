package com.lagradost.cloudstream3.utils

import com.lagradost.cloudstream3.CloudStreamApp
import com.lagradost.cloudstream3.TestStore
import com.lagradost.cloudstream3.utils.DataStore.getKey
import com.lagradost.cloudstream3.utils.DataStore.getSharedPrefs
import com.lagradost.cloudstream3.utils.DataStore.setKey
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

class DataStoreTest {
    private data class Saved(val list: List<String>)

    private val context by lazy { CloudStreamApp.context!! }

    @BeforeTest
    fun store() = TestStore.install()

    @Test
    fun `a string an extension saves is there again, by every getter`() {
        for (text in listOf("a token", "", "with \"quotes\"", "123", "{\"a\":1}")) {
            context.setKey("store_test", "text", text)
            assertEquals(text, context.getKey<String>("store_test", "text"))
            assertEquals(text, context.getKey("store_test/text", String::class.java))
            assertEquals(text, CloudStreamApp.getKey<String>("store_test", "text"))
        }
    }

    @Test
    fun `what is kept is JSON, a string in quotes and an object as it always was`() {
        context.setKey("store_test/text", "a token")
        assertEquals("\"a token\"", context.getSharedPrefs().getString("store_test/text", null))
        context.setKey("store_test/object", Saved(listOf("a", "b")))
        assertEquals("""{"list":["a","b"]}""", context.getSharedPrefs().getString("store_test/object", null))
        assertEquals(Saved(listOf("a", "b")), context.getKey<Saved>("store_test/object"))
        context.setKey("store_test/number", 3)
        assertEquals(3, context.getKey<Int>("store_test/number"))
    }
}

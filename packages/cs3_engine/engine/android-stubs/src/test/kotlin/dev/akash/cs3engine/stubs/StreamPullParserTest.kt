package dev.akash.cs3engine.stubs

import android.util.Xml
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParser.END_DOCUMENT
import org.xmlpull.v1.XmlPullParser.END_TAG
import org.xmlpull.v1.XmlPullParser.START_DOCUMENT
import org.xmlpull.v1.XmlPullParser.START_TAG
import org.xmlpull.v1.XmlPullParser.TEXT
import org.xmlpull.v1.XmlPullParserException
import org.xmlpull.v1.XmlPullParserFactory
import java.io.IOException
import java.io.Reader
import java.io.StringReader
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue

class StreamPullParserTest {
    private val feed = """<?xml version="1.0"?>
        <!DOCTYPE feed SYSTEM "https://site.test/feed.dtd">
        <feed xmlns="urn:a" xmlns:m="urn:m"><!-- a word --><item m:id="7" lang="en">
        <title>One &amp; <![CDATA[<two>]]><!-- cut -->, three</title><m:empty/></item></feed>"""

    private fun plain(xml: String): XmlPullParser =
        XmlPullParserFactory.newInstance().newPullParser().apply { setInput(StringReader(xml)) }

    private fun aware(xml: String): XmlPullParser = Xml.newPullParser().apply { setInput(StringReader(xml)) }

    /** The events up to the end, each with its depth, and its name or text. */
    private fun XmlPullParser.all(): List<String> = buildList {
        while (next() != END_DOCUMENT) {
            if (eventType == TEXT && isWhitespace) continue
            add("${"  ".repeat(depth)}${XmlPullParser.TYPES[eventType]} ${name ?: text}")
        }
    }

    @Test
    fun `a feed reads as on Android, its texts joined, over a document type that is not fetched`() {
        val parser = plain(feed)
        assertEquals(START_DOCUMENT, parser.eventType)
        assertEquals(
            listOf(
                "  START_TAG feed", "    START_TAG item", "      START_TAG title", "      TEXT One & <two>, three",
                "      END_TAG title", "      START_TAG m:empty", "      END_TAG m:empty", "    END_TAG item", "  END_TAG feed",
            ),
            parser.all(),
        )
        assertEquals(0, parser.depth)
        assertEquals(END_DOCUMENT, parser.next(), "and stays there")
    }

    @Test
    fun `names keep their prefix until namespaces are asked for`() {
        val raw = plain(feed)
        while (raw.name != "item") raw.next()
        assertEquals("7", raw.getAttributeValue(null, "m:id"))
        assertEquals("", raw.namespace)
        val known = aware(feed)
        while (known.name != "item") known.next()
        assertEquals("urn:a", known.namespace)
        assertEquals("7", known.getAttributeValue("urn:m", "id"))
        assertNull(known.getAttributeValue("urn:a", "id"))
        assertEquals(listOf("id" to "7", "lang" to "en"), List(known.attributeCount) { known.getAttributeName(it) to known.getAttributeValue(it) })
        while (known.name != "empty") known.next()
        assertEquals("m", known.prefix)
        // A prefix nobody bound is no error to a reader that asks for no namespaces.
        assertEquals(listOf("  START_TAG x:a", "  END_TAG x:a"), plain("<x:a/>").all())
    }

    @Test
    fun `nextTag and nextText walk a list`() {
        val parser = plain("<list>\n <a>1</a>\n <a></a>\n</list>")
        parser.nextTag()
        parser.require(START_TAG, null, "list")
        val texts = buildList { while (parser.nextTag() == START_TAG) add(parser.nextText()) }
        assertEquals(listOf("1", ""), texts)
        parser.require(END_TAG, null, "list")
    }

    @Test
    fun `a broken document, and a site that breaks off, fail as Android's do`() {
        assertFailsWith<XmlPullParserException> { plain("<a><b></a>").all() }
        assertFailsWith<XmlPullParserException> { plain("no xml").all() }
        assertFailsWith<XmlPullParserException> { XmlPullParserFactory.newInstance().newPullParser().next() }
        val cut = object : Reader() {
            private val begun = StringReader("<a>")
            override fun read(into: CharArray, from: Int, count: Int): Int =
                begun.read(into, from, count).takeIf { it > 0 } ?: throw IOException("cut")
            override fun close() = Unit
        }
        val parser = XmlPullParserFactory.newInstance().newPullParser()
        assertFailsWith<IOException> {
            parser.setInput(cut)
            parser.all()
        }
    }

    @Test
    fun `an entity of the document's own is no file of the computer's`() {
        val secret = kotlin.io.path.createTempFile("pull", ".txt").toFile().apply { writeText("mine"); deleteOnExit() }
        val xml = """<!DOCTYPE a [<!ENTITY e SYSTEM "${secret.toURI()}">]><a>&e;</a>"""
        val read = runCatching { plain(xml).all().joinToString() }.getOrElse { it.toString() }
        assertTrue("mine" !in read, read)
    }
}

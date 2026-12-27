package dev.akash.skyplayer.extract

import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Test

private const val BOM = "\uFEFF"
private const val XML = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"

class MediaKindTest {
    private fun assertKind(kind: MediaKind, vararg texts: String) {
        for (text in texts) assertEquals(text, kind, mediaKindOf(text.toByteArray()))
    }

    private fun assertFile(what: String, bytes: ByteArray) =
        assertEquals(what, MediaKind.FILE, mediaKindOf(bytes))

    private fun bytes(vararg values: Int) = ByteArray(values.size) { values[it].toByte() }

    @Test
    fun `a playlist is one behind a byte order mark, blanks and empty lines too`() {
        for (front in listOf("", BOM, "\n", " \t\r\n\r\n", "$BOM\n ")) {
            assertKind(MediaKind.PLAYLIST, "$front#EXTM3U\n#EXT-X-VERSION:3\n")
        }
    }

    @Test
    fun `a manifest is one behind a declaration and comments too`() {
        val manifest = "<MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\" type=\"static\">"
        assertKind(
            MediaKind.MANIFEST,
            manifest,
            "$XML\n$manifest",
            "$BOM$XML\r\n$manifest",
            "\n$XML<?xml-stylesheet href=\"a.xsl\"?>\n$manifest",
            "$XML\n<!-- <html> --><!-- made by hand,\n on two lines -->\n$manifest",
        )
    }

    @Test
    fun `a web page is no media`() {
        assertKind(
            MediaKind.PAGE,
            "<!DOCTYPE html>\n<html lang=\"en\">",
            "<!doctype HTML PUBLIC \"-//W3C//DTD HTML 4.01//EN\">",
            "\r\n<html>\r\n<head><title>404 Not Found</title></head>",
            "$BOM<HTML><BODY>",
            "$XML\n<!DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.0 Strict//EN\">",
            "<!-- <MPD> --><html>",
            "<head>",
            "<body class=\"error\">",
            "<script>location.href = '/login'</script>",
            "<h1>Gone</h1>",
            "<br />\n<b>Warning</b>: Undefined variable",
        )
    }

    @Test
    fun `a film that no part of the engine reads is known as one`() {
        assertEquals(MediaKind.FOREIGN, mediaKindOf(bytes(0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11)))
        assertKind(MediaKind.FOREIGN, ".RMF\u0000\u0000\u0000\u0012")
        assertKind(MediaKind.UNKNOWN, "0&2u", "RMF")
    }

    @Test
    fun `a pack of files is no film`() {
        for (mark in PACK_MARKS) {
            val bytes = mark.toByteArray(Charsets.ISO_8859_1)
            assertEquals(mark, MediaKind.PACK, mediaKindOf(bytes + ByteArray(20)))
            assertEquals("not all of it: $mark", MediaKind.UNKNOWN, mediaKindOf(bytes, size = bytes.size - 1))
        }
        assertKind(MediaKind.UNKNOWN, "PK", "PKWARE", "Rar!", "7z")
    }

    /** The first page of an Ogg file with [packet] in it, cut into [pieces]. */
    private fun ogg(packet: String, pieces: Int = 1) = "OggS".toByteArray() + bytes(0, 2) + ByteArray(20) +
        pieces.toByte() + ByteArray(pieces) + packet.toByteArray(Charsets.ISO_8859_1) + ByteArray(20)

    @Test
    fun `an Ogg file is foreign where a picture or an index is in front, and not where a sound is`() {
        for (packet in listOf("\u0080theora", "fishead\u0000", "BBCD", "\u0001video")) {
            for (pieces in listOf(1, 3)) assertEquals(packet, MediaKind.FOREIGN, mediaKindOf(ogg(packet, pieces)))
        }
        for (packet in listOf("\u007FFLAC", "\u0001vorbis", "OpusHead")) assertFile(packet, ogg(packet, pieces = 2))
        assertEquals("it is cut short", MediaKind.FILE, mediaKindOf(ogg("\u0080theora").copyOf(32)))
    }

    @Test
    fun `an MP4 file may begin with any of its boxes`() {
        val boxes =
            "ftyp styp moov moof mdat free skip wide uuid pnot sidx ssix emsg prft pdin".split(" ")
        for (box in boxes) {
            assertFile(box, bytes(0, 0, 0, 24) + box.toByteArray() + ByteArray(16))
            assertFile("$box, with its size behind it", bytes(0, 0, 0, 1) + box.toByteArray())
            assertFile("$box, to the end of the file", bytes(0, 0, 0, 0) + box.toByteArray())
        }
        // A film of 1.2 GB in front of what says how to read it.
        assertFile("a long mdat", bytes(0x47, 0x6F, 0x6F, 0x64) + "mdat".toByteArray())
        assertFile("a long moov", bytes(0x01, 0x6F, 0x6F, 0x64) + "moov".toByteArray())
    }

    @Test
    fun `the other files begin with their mark`() {
        assertFile("Matroska", bytes(0x1A, 0x45, 0xDF, 0xA3, 0x01, 0, 0, 0))
        assertFile("FLV", "FLV".toByteArray() + bytes(1, 5, 0, 0, 0, 9))
        assertFile("AVI", "RIFF".toByteArray() + bytes(0x24, 0x10, 0, 0) + "AVI LIST".toByteArray())
        assertFile("WAV", "RIFF".toByteArray() + bytes(0x24, 0x10, 0, 0) + "WAVEfmt ".toByteArray())
        assertFile("Ogg", "OggS".toByteArray() + bytes(0, 2))
        assertFile("FLAC", "fLaC".toByteArray() + bytes(0, 0, 0, 0x22))
        assertFile("MP3 with a tag", "ID3".toByteArray() + bytes(4, 0, 0))
        assertFile("MPEG program stream", bytes(0, 0, 1, 0xBA, 0x44))
    }

    /** A transport stream of made-up packets, [skipped] bytes into the first one. */
    private fun transportStream(packet: Int, skipped: Int, size: Int = 1024): ByteArray {
        val bytes = Random(packet).nextBytes(skipped + size)
        for (at in bytes.indices step packet) bytes[at] = 0x47
        return bytes.copyOfRange(skipped, skipped + size)
    }

    @Test
    fun `a transport stream is one from the middle of a packet too`() {
        // 192 with a time in front of each packet, as cameras and discs have it, 204 with a check
        // sum behind it, as some receivers have it.
        for (packet in listOf(188, 192, 204)) {
            for (skipped in 0 until packet) {
                assertFile("$packet from $skipped", transportStream(packet, skipped))
            }
        }
        assertFile("four packets", transportStream(188, skipped = 0, size = 4 * 188))
    }

    /** [front], and behind it ten entries of [length] characters that begin with [entry]. */
    private fun listing(length: Int, front: String, entry: String) =
        (0..9).joinToString("", front) { entry + "$it.ts\n".padStart(length - entry.length, '_') }

    @Test
    fun `a text with a G in each entry is no transport stream`() {
        // A packet begins with a G, and two entries of these lengths are as long as a packet.
        val time = "#EXTINF:6.0,\n#EXT-X-PROGRAM-DATE-TIME:2026-12-22T06:30:00.000+0000\n"
        for (length in listOf(94, 96, 102)) {
            assertKind(MediaKind.PLAYLIST, listing(length, "#EXTM3U\n#EXT-X-VERSION:3\n", time))
            assertKind(MediaKind.MANIFEST, listing(length, "<MPD>\n", "<SegmentURL media=\"GOP"))
            assertKind(MediaKind.PAGE, listing(length, "<html>\n", "<li>Gone: "))
        }
    }

    @Test
    fun `what is none of these is unknown`() {
        assertKind(
            MediaKind.UNKNOWN,
            "",
            "{\"error\":\"expired\"}",
            "Not found",
            "<Error><Code>AccessDenied</Code></Error>",
            "<asx version=\"3.0\">",
            "<MP",
            "#EXTINF:10,\n1.ts",
            "<!-- <MPD",
            "$XML<!-- a comment without an end",
            // What would be a box's name, but in a sentence.
            "The free film",
            "Now skip it",
        )
        assertEquals(MediaKind.UNKNOWN, mediaKindOf(transportStream(188, skipped = 0, size = 300)))
        for (seed in 0 until 1000) {
            assertEquals("$seed", MediaKind.UNKNOWN, mediaKindOf(Random(seed).nextBytes(1024)))
        }
    }

    @Test
    fun `only the bytes that are there count`() {
        assertEquals(MediaKind.PLAYLIST, mediaKindOf("#EXTM3U rest".toByteArray(), size = 7))
        assertEquals(MediaKind.UNKNOWN, mediaKindOf("#EXTM3U rest".toByteArray(), size = 6))
        assertEquals(MediaKind.UNKNOWN, mediaKindOf("0000ftyp".toByteArray(), size = 0))
    }
}

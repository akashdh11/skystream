package dev.akash.cs3engine.jvm

import com.googlecode.d2j.Method
import com.googlecode.d2j.reader.BaseDexFileReader
import com.googlecode.d2j.reader.Op
import com.googlecode.d2j.visitors.DexFileVisitor
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Opcodes
import java.io.File
import java.util.Properties
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.io.path.createTempDirectory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** What becomes of the parts of an extension that can't be converted. */
class IncompleteConversionTest {
    private val cs3 = File(javaClass.getResource("/SkyStreamTest.cs3")!!.toURI())
    private val cache = createTempDirectory("dex2jar").toFile()

    /** Converts the test extension, then changes what its entry's notes say. */
    private fun entryWith(change: Properties.() -> Unit) {
        val meta = File(Dex2Jar.convert(cs3, cache).jar.parentFile, "meta.properties")
        val notes = Properties().apply { meta.inputStream().use(::load) }.apply(change)
        meta.outputStream().use { notes.store(it, null) }
    }

    private fun Properties.shortOfAClass() {
        setProperty("jvmClasses", (getProperty("dexClasses").toInt() - 1).toString())
        setProperty("outOfMemoryAt", Runtime.getRuntime().maxMemory().toString())
    }

    @Test
    fun `a method that can't be converted says so when it is called, and its class loads`() {
        val writer = ClassWriter(ClassWriter.COMPUTE_MAXS)
        writer.visit(Opcodes.V1_6, Opcodes.ACC_PUBLIC, "test/Big", null, "java/lang/Object", null)
        writer.visitMethod(Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC, "links", "(I)Z", null, null).apply {
            visitCode()
            Dex2Jar.standIn("links", this)
            visitMaxs(0, 0)
            visitEnd()
        }
        writer.visitEnd()
        val type = object : ClassLoader() {
            fun define(bytes: ByteArray): Class<*> = defineClass("test.Big", bytes, 0, bytes.size)
        }.define(writer.toByteArray())
        val failure = assertFailsWith<java.lang.reflect.InvocationTargetException> { type.getMethod("links", Int::class.java).invoke(null, 1) }
        assertTrue(failure.targetException.message!!.endsWith(": links"), failure.targetException.message)
    }

    @Test
    fun `a method too long for a class file is stood in for, and the rest of its class stays`() {
        val dir = File(cache, "made")
        Dex2Jar.translate({ TooLong }, frames = false, dir, tries = 1)
        val notes = Properties().apply { File(dir, "meta.properties").inputStream().use(::load) }
        assertEquals(listOf("1", "1", "1", null), listOf("dexClasses", "jvmClasses", "failedMethods", "outOfMemoryAt").map(notes::getProperty))
        java.net.URLClassLoader(arrayOf(dir.listFiles()!!.single { it.name.endsWith(".jar") }.toURI().toURL()), null).use { loader ->
            val type = loader.loadClass("test.TooLong")
            type.getMethod("fine").invoke(null)
            val failure = assertFailsWith<java.lang.reflect.InvocationTargetException> { type.getMethod("long").invoke(null) }
            assertTrue(failure.targetException.message!!.endsWith(": long"), failure.targetException.message)
        }
    }

    /** A DEX file with one class, one of whose methods is over 64 KB as Java's instructions. */
    private object TooLong : BaseDexFileReader {
        override fun getDexVersion() = 35
        override fun getClassNames() = listOf("Ltest/TooLong;")
        override fun accept(visitor: DexFileVisitor) = accept(visitor, 0)
        override fun accept(visitor: DexFileVisitor, classIndex: Int, config: Int) = accept(visitor, config)

        override fun accept(visitor: DexFileVisitor, config: Int) {
            val type = visitor.visit(Opcodes.ACC_PUBLIC, "Ltest/TooLong;", "Ljava/lang/Object;", null)
            for ((name, calls) in listOf("fine" to 1, "long" to 12_000)) {
                val method = type.visitMethod(Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC, Method("Ltest/TooLong;", name, emptyArray(), "V"))
                method.visitCode().apply {
                    visitRegister(1)
                    repeat(calls) {
                        visitConstStmt(Op.CONST_STRING, 0, "a property")
                        visitMethodStmt(Op.INVOKE_STATIC, intArrayOf(0), Method("Ljava/lang/System;", "getProperty", arrayOf("Ljava/lang/String;"), "Ljava/lang/String;"))
                    }
                    visitStmt0R(Op.RETURN_VOID)
                    visitEnd()
                }
                method.visitEnd()
            }
            type.visitEnd()
            visitor.visitEnd()
        }
    }

    @Test
    fun `classes lost to a full heap are converted once more, and one it still has no room for leaves the rest`() {
        val failed = AtomicInteger()
        val short = AtomicBoolean()
        val done = ArrayList<Int>()
        Dex2Jar.again(listOf(3, 5), failed, short) { done += it }
        assertEquals(listOf(3, 5), done)
        assertEquals(0, failed.get())
        assertFalse(short.get())
        Dex2Jar.again(listOf(7, 8, 9), failed, short) { if (it == 8) throw OutOfMemoryError() else done += it }
        assertEquals(listOf(3, 5, 7, 9), done)
        assertEquals(1, failed.get())
        assertTrue(short.get())
    }

    @Test
    fun `an extension short of a class is converted again, but not for ever`() {
        for (time in 2..3) {
            entryWith { shortOfAClass() }
            assertFalse(Dex2Jar.convert(cs3, cache).cached, "time $time")
        }
        // Whole now, it is kept. Short a third time, it is left at that.
        assertTrue(Dex2Jar.convert(cs3, cache).cached)
        entryWith { shortOfAClass() }
        assertTrue(Dex2Jar.convert(cs3, cache).cached)
    }

    @Test
    fun `one converted before methods were stood in for is converted again if something failed`() {
        entryWith { remove("standIns") }
        assertTrue(Dex2Jar.convert(cs3, cache).cached, "whole: kept")
        entryWith {
            remove("standIns")
            setProperty("failedMethods", "1")
        }
        assertFalse(Dex2Jar.convert(cs3, cache).cached)
        assertTrue(Dex2Jar.convert(cs3, cache).cached)
    }
}

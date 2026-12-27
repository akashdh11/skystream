package dev.akash.cs3engine.jvm

import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Label
import org.objectweb.asm.MethodVisitor
import org.objectweb.asm.Opcodes
import org.objectweb.asm.Type
import java.io.File
import java.lang.reflect.InvocationTargetException
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.io.path.createTempDirectory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertIs

class PluginClassLoaderTest {
    @Test
    fun `a plugin catching an Android exception the desktop lacks still loads`() {
        // StreamOrchard catches ActivityNotFoundException. DEX 035 plugins convert to Java 6 classes
        // without stack map frames, and the JVM's older verifier then wants every catch type to be
        // a Throwable.
        val jar = jarOf("test/Catcher" to catcher("android/content/ActivityNotFoundException"))
        PluginClassLoader(jar, jar, javaClass.classLoader, emptySet()).use { loader ->
            val catcher = Class.forName("test.Catcher", true, loader)
            assertEquals(1, catcher.getMethod("run").invoke(null))
        }
    }

    @Test
    fun `placeholders for missing exceptions, errors and app classes are what the code needs`() {
        val jar = jarOf()
        PluginClassLoader(jar, jar, javaClass.classLoader, emptySet()).use { loader ->
            assertEquals(RuntimeException::class.java, loader.loadClass("android.os.NetworkOnMainThreadException").superclass)
            assertEquals(Error::class.java, loader.loadClass("android.opengl.GLError").superclass)
            assertEquals(Any::class.java, loader.loadClass("com.lagradost.cloudstream3.ui.SomeScreen").superclass)
        }
    }

    @Test
    fun `a static method of an interface can be called, the engine's and an own one, from a class of any version`() {
        fun call(owner: String, name: String, descriptor: String) = { method: MethodVisitor ->
            repeat(Type.getArgumentTypes(descriptor).size) { i ->
                if (Type.getArgumentTypes(descriptor)[i].sort == Type.INT) method.visitInsn(Opcodes.ICONST_1) else method.visitInsn(Opcodes.ACONST_NULL)
            }
            // As the converter writes every static call.
            method.visitMethodInsn(Opcodes.INVOKESTATIC, owner, name, descriptor, false)
        }
        val jar = jarOf(
            // What a DEX file made for Android 7 and later may have.
            "test/Own" to type("test/Own", Opcodes.ACC_INTERFACE or Opcodes.ACC_ABSTRACT, "one\$default") {},
            "test/Plain" to type("test/Plain", 0, "one\$default") {},
            *listOf("test/Caller" to Opcodes.V1_8, "test/Older" to Opcodes.V1_6).map { (caller, version) -> caller to type(caller, 0, "run", version) { method ->
                call("test/Own", "one\$default", "()V")(method)
                call("test/Plain", "one\$default", "()V")(method)
                call(caller, "two\$default", "()V")(method)
                method.visitLdcInsn(4_000_000_000L) // Counts twice among the constants.
                method.visitInsn(Opcodes.POP2)
                call("kotlinx/coroutines/Job", "cancel\$default", "(Lkotlinx/coroutines/Job;Ljava/util/concurrent/CancellationException;ILjava/lang/Object;)V")(method)
            } }.toTypedArray(),
        )
        PluginClassLoader(jar, jar, javaClass.classLoader, emptySet()).use { loader ->
            for (caller in listOf("test.Caller", "test.Older")) {
                val failure = assertFailsWith<InvocationTargetException> { Class.forName(caller, true, loader).getMethod("run").invoke(null) }.cause
                // It got as far as into the engine's, which has no job to cancel here.
                assertIs<NullPointerException>(failure, caller)
            }
        }
    }

    /** A class [name] with a public static method [method] that does [body], and another, two\$default. */
    private fun type(name: String, access: Int, method: String, version: Int = Opcodes.V1_8, body: (MethodVisitor) -> Unit): ByteArray {
        val writer = ClassWriter(ClassWriter.COMPUTE_MAXS)
        writer.visit(version, Opcodes.ACC_PUBLIC or (if (access == 0) Opcodes.ACC_SUPER else access), name, null, "java/lang/Object", null)
        for ((each, does) in listOf(method to body, "two\$default" to { _: MethodVisitor -> })) {
            writer.visitMethod(Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC, each, "()V", null, null).apply {
                visitCode()
                does(this)
                visitInsn(Opcodes.RETURN)
                visitMaxs(0, 0)
                visitEnd()
            }
        }
        writer.visitEnd()
        return writer.toByteArray()
    }

    /** `public static int run() { try { return 1; } catch ([type] e) { return 2; } }`, as a Java 6 class. */
    private fun catcher(type: String): ByteArray {
        val writer = ClassWriter(ClassWriter.COMPUTE_MAXS)
        writer.visit(Opcodes.V1_6, Opcodes.ACC_PUBLIC or Opcodes.ACC_SUPER, "test/Catcher", null, "java/lang/Object", null)
        writer.visitMethod(Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC, "run", "()I", null, null).apply {
            val start = Label()
            val end = Label()
            val handler = Label()
            visitCode()
            visitTryCatchBlock(start, end, handler, type)
            visitLabel(start)
            visitInsn(Opcodes.ICONST_1)
            visitLabel(end)
            visitInsn(Opcodes.IRETURN)
            visitLabel(handler)
            visitInsn(Opcodes.POP)
            visitInsn(Opcodes.ICONST_2)
            visitInsn(Opcodes.IRETURN)
            visitMaxs(0, 0)
            visitEnd()
        }
        writer.visitEnd()
        return writer.toByteArray()
    }

    private fun jarOf(vararg classes: Pair<String, ByteArray>): File {
        val jar = File(createTempDirectory("plugin-loader").toFile(), "classes.jar")
        ZipOutputStream(jar.outputStream()).use { zip ->
            for ((name, bytes) in classes) {
                zip.putNextEntry(ZipEntry("$name.class"))
                zip.write(bytes)
                zip.closeEntry()
            }
        }
        return jar
    }
}

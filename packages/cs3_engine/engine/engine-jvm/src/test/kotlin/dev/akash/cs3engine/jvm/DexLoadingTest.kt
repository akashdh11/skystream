package dev.akash.cs3engine.jvm

import dalvik.system.DexClassLoader
import dalvik.system.InMemoryDexClassLoader
import dev.akash.cs3engine.stubs.DexLoading
import dev.akash.cs3engine.stubs.Placeholder
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Opcodes
import java.io.File
import java.nio.ByteBuffer
import java.util.zip.ZipFile
import kotlin.io.path.createTempDirectory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFails
import kotlin.test.assertFailsWith
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** Code an extension loads itself: the test extension's, as another would carry it. */
class DexLoadingTest {
    private val root = createTempDirectory("dex").toFile()
    private val fixture = File(javaClass.getResource("/SkyStreamTest.cs3")!!.toURI())
    private val dex = ZipFile(fixture).use { zip -> zip.getInputStream(zip.getEntry("classes.dex")).readBytes() }
    private val name = "dev.akash.cs3test.TestPlugin"

    @Test
    fun `DEX given in memory loads as JVM classes under the loader it names`() {
        JvmPluginLoader(File(root, "converted"))
        val parent = javaClass.classLoader
        val loader = InMemoryDexClassLoader(ByteBuffer.wrap(dex), parent)
        val plugin = loader.loadClass(name)
        assertEquals(name, plugin.name)
        // The engine's classes come from the parent, as on Android.
        assertSame(parent.loadClass("com.lagradost.cloudstream3.plugins.Plugin"), plugin.superclass)
        assertFailsWith<ClassNotFoundException> { loader.loadClass("dev.akash.cs3test.Nothing") }
        // Kept by its contents: given again, it is the same file, and its conversion is found again.
        InMemoryDexClassLoader(ByteBuffer.wrap(dex), parent).loadClass(name)
        assertEquals(1, File(root, "dex-loaded").list()!!.size)
        assertEquals(1, File(root, "converted/v${Dex2Jar.CACHE_VERSION}").list()!!.size)
    }

    @Test
    fun `a DEX file and a zip that holds one load too, and a file that isn't there has no classes`() {
        JvmPluginLoader(File(root, "converted"))
        val file = File(root, "classes.dex").apply { writeBytes(dex) }
        for (path in listOf(file.path, fixture.path)) {
            assertTrue(DexClassLoader(path, root.path, null, javaClass.classLoader).loadClass(name).declaredMethods.isNotEmpty())
        }
        assertFailsWith<ClassNotFoundException> { DexClassLoader("$root/none.dex", null, null, javaClass.classLoader).loadClass(name) }
    }

    @Test
    fun `a class the code has goes before the one its extension's loader would make up for it`() {
        // Many extensions' classes are in CloudStream's own package, where a loader makes up what it lacks.
        val inPackage = "com.lagradost.cloudstream3.carried.Inside"
        val carried = File(root, "carried.jar").apply { writeBytes(jarWith(inPackage)) }
        val extension = File(root, "extension.jar").apply { writeBytes(jarWith("test.Outside")) }
        PluginClassLoader(extension, extension, javaClass.classLoader, emptySet()).use { parent ->
            assertTrue(Placeholder::class.java.isAssignableFrom(parent.loadClass(inPackage)))
            PluginClassLoader(listOf(carried), listOf(carried), parent, emptySet(), carrier = parent).use { loader ->
                assertSame(loader, loader.loadClass(inPackage).classLoader)
                // What the extension has itself stays the extension's, and what nobody has is made up as before.
                assertSame(parent, loader.loadClass("test.Outside").classLoader)
                assertTrue(Placeholder::class.java.isAssignableFrom(loader.loadClass("com.lagradost.cloudstream3.carried.Nobody")))
            }
        }
    }

    @Test
    fun `code in two files knows itself across them`() {
        val base = File(root, "base.jar").apply { writeBytes(jarWith("test.Base")) }
        val child = File(root, "child.jar").apply { writeBytes(jarWith("test.Child", "test/Base")) }
        // In either order.
        for (jars in listOf(listOf(base, child), listOf(child, base))) {
            PluginClassLoader(jars, jars, javaClass.classLoader, emptySet(), carrier = javaClass.classLoader).use { loader ->
                assertSame(loader.loadClass("test.Base"), loader.loadClass("test.Child").superclass)
            }
        }
        // An app's DEX files come together, under one loader each time.
        val asked = mutableListOf<Pair<List<File>, ClassLoader?>>()
        val real = object : DexLoading.Loader {
            override fun folder() = File(root, "kept")

            override fun load(dex: List<File>, parent: ClassLoader?): ClassLoader = javaClass.classLoader.also { asked += dex to parent }
        }
        DexLoading.install(real)
        DexClassLoader(listOf(base, File(root, "none.jar"), child).joinToString(File.pathSeparator), null, null, null)
        assertEquals(listOf(base, child) to null, asked.single())
        InMemoryDexClassLoader(arrayOf(ByteBuffer.wrap(dex), ByteBuffer.wrap(dex)), javaClass.classLoader)
        val kept = asked.last().first.single()
        assertEquals(listOf("classes.dex", "classes2.dex"), ZipFile(kept).use { zip -> zip.entries().toList().map { it.name } })
        // What is no DEX code isn't kept.
        assertFailsWith<IllegalStateException> { InMemoryDexClassLoader(ByteBuffer.wrap("PK, not DEX".toByteArray()), javaClass.classLoader) }
        assertEquals(1, File(root, "kept").list()!!.size)
    }

    @Test
    fun `an interface that only the loaded code uses as one is made as one, and a made-up class asked for by name isn't there`() {
        val name = "com.lagradost.cloudstream3.carried.OnlyMentioned"
        val carried = File(root, "carried.jar").apply { writeBytes(jarWith("test.Listener", "java/lang/Object", name.replace('.', '/'))) }
        val extension = File(root, "extension.jar").apply { writeBytes(jarWith("test.Outside")) }
        PluginClassLoader(extension, extension, javaClass.classLoader, emptySet()).use { parent ->
            // The extension's own loader takes it for a class.
            assertTrue(!parent.loadClass(name).isInterface)
            PluginClassLoader(listOf(carried), listOf(carried), parent, setOf(name), carrier = parent).use { loader ->
                assertEquals(listOf(name), loader.loadClass("test.Listener").interfaces.map { it.name })
                // One of the code's own that has it is no made-up class itself.
                assertTrue(!Placeholder.isMadeUp(loader.loadClass("test.Listener")))
                DexLoading.install(object : DexLoading.Loader {
                    override fun folder() = root

                    override fun load(dex: List<File>, parent: ClassLoader?) = loader
                })
                val asked = DexClassLoader(carried.path, null, null, parent)
                assertEquals("test.Listener", asked.loadClass("test.Listener").name)
                assertFailsWith<ClassNotFoundException> { asked.loadClass(name) }
            }
        }
    }

    @Test
    fun `code an extension loads is told as the extension's, whatever parent it names, and is closed with it`() {
        val plugins = JvmPluginLoader(File(root, "converted"))
        val extension = File(root, "extension.jar").apply { writeBytes(jarWith("test.Carrier", code = ::carrier)) }
        val file = File(root, "classes.dex").apply { writeBytes(dex) }
        for (parent in listOf(null, javaClass.classLoader)) {
            PluginClassLoader(extension, extension, javaClass.classLoader, emptySet()).use { own ->
                val load = own.loadClass("test.Carrier").getMethod("load", String::class.java, ClassLoader::class.java)
                val loader = load.invoke(null, file.path, parent) as ClassLoader
                val plugin = loader.loadClass(name)
                assertSame(javaClass.classLoader.loadClass("com.lagradost.cloudstream3.plugins.Plugin"), plugin.superclass)
                assertSame(plugin.classLoader, plugins.carried(own).single())
                // It has the classes that the engine makes for every extension, too.
                assertTrue(generateSequence(plugin.classLoader) { it.parent }.any { it is FrameworkClassLoader })
                PluginClassLoader(extension, extension, javaClass.classLoader, emptySet()).use { assertTrue(plugins.carried(it).isEmpty()) }
                plugins.forget(own)
                assertFails { loader.loadClass("$name\$Companion") }
            }
        }
    }

    /** `static ClassLoader load(String dexPath, ClassLoader parent)`: a DexClassLoader, made in the extension's own code. */
    private fun carrier(writer: ClassWriter) {
        val flags = Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC
        writer.visitMethod(flags, "load", "(Ljava/lang/String;Ljava/lang/ClassLoader;)Ljava/lang/ClassLoader;", null, null).apply {
            visitCode()
            visitTypeInsn(Opcodes.NEW, "dalvik/system/DexClassLoader")
            visitInsn(Opcodes.DUP)
            visitVarInsn(Opcodes.ALOAD, 0)
            visitInsn(Opcodes.ACONST_NULL)
            visitInsn(Opcodes.ACONST_NULL)
            visitVarInsn(Opcodes.ALOAD, 1)
            val made = "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/ClassLoader;)V"
            visitMethodInsn(Opcodes.INVOKESPECIAL, "dalvik/system/DexClassLoader", "<init>", made, false)
            visitInsn(Opcodes.ARETURN)
            visitMaxs(6, 2)
            visitEnd()
        }
    }

    private fun jarWith(
        className: String,
        superName: String = "java/lang/Object",
        vararg interfaces: String,
        code: (ClassWriter) -> Unit = {},
    ): ByteArray {
        val writer = ClassWriter(0)
        writer.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC, className.replace('.', '/'), null, superName, interfaces)
        code(writer)
        writer.visitEnd()
        val bytes = java.io.ByteArrayOutputStream()
        java.util.zip.ZipOutputStream(bytes).use { zip ->
            zip.putNextEntry(java.util.zip.ZipEntry(className.replace('.', '/') + ".class"))
            zip.write(writer.toByteArray())
            zip.closeEntry()
        }
        return bytes.toByteArray()
    }
}

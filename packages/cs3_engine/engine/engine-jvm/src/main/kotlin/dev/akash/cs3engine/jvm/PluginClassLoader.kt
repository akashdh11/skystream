package dev.akash.cs3engine.jvm

import dev.akash.cs3engine.stubs.Placeholder
import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Opcodes
import java.io.File
import java.net.URLClassLoader
import java.security.CodeSigner
import java.security.CodeSource
import java.security.ProtectionDomain
import java.util.concurrent.ConcurrentHashMap
import java.util.zip.ZipFile

/**
 * Loads one converted plugin: classes from [classesJar], resources (manifest.json, assets) from the jar and
 * the .cs3. Framework classes come from [parent]: the engine's stand-ins, or a [FrameworkClassLoader] that
 * makes the others. Names neither has (an app class SkyStream lacks, an API newer than the index) are made
 * here as empty placeholders, so plugin classes that mention them still load; only code that uses them fails.
 * They're marked Placeholder, so a Class.forName probe for one fails as on Android (ClassProbes).
 *
 * One with a screen drawn with Compose has that from [compose], all of it: real classes and placeholders wouldn't fit
 * together. Whether it's such a one is looked at when it first names anything of Compose's.
 *
 * With [carrier], this is code that an extension loads itself (DexLoading), and [carrier] the loader of the code that
 * did. [parent] is what it named: as a rule its extension's own loader, which makes placeholders too. What [parent]
 * would only make up comes from here then, where this has it (Compose too), or needs it to be an interface.
 */
internal class PluginClassLoader(
    classesJars: List<File>,
    cs3s: List<File>,
    parent: ClassLoader,
    private val interfaceNames: Set<String>,
    private val compose: () -> ComposeLoader? = { null },
    val carrier: ClassLoader? = null,
) : URLClassLoader((classesJars + cs3s).map { it.toURI().toURL() }.toTypedArray(), parent) {
    constructor(classesJar: File, cs3: File, parent: ClassLoader, interfaceNames: Set<String>, compose: () -> ComposeLoader? = { null }) :
        this(listOf(classesJar), listOf(cs3), parent, interfaceNames, compose)

    private val classes = classesJars.map(::ZipFile)
    private val interfaces = ConcurrentHashMap<String, Boolean>()
    private val screens by lazy { if (ComposeLoader.isFor(cs3s)) compose() else null }

    // A thread started while plugin code runs keeps the protection domains on its stack
    // (Thread.inheritedAccessControlContext). URLClassLoader's domains reference their class
    // loader, so such a thread would keep an unloaded plugin in memory; this one does not.
    private val domain = ProtectionDomain(CodeSource(classesJars.first().toURI().toURL(), null as Array<CodeSigner>?), null)

    override fun loadClass(name: String, resolve: Boolean): Class<*> {
        if (carrier == null || !isStubbed(name)) return super.loadClass(name, resolve)
        return synchronized(getClassLoadingLock(name)) {
            findLoadedClass(name) ?: try {
                parent.loadClass(name).takeUnless { Placeholder.isMadeUp(it) && (has(name) || ofCompose(name) != null || name in interfaceNames && !it.isInterface) }
            } catch (e: ClassNotFoundException) {
                null
            } ?: findClass(name)
        }
    }

    /** The code that the extension itself has for the class [name]. */
    private fun own(name: String): ByteArray? = path(name).let { path ->
        classes.firstNotNullOfOrNull { zip -> zip.getEntry(path)?.let { entry -> zip.getInputStream(entry).use { it.readBytes() } } }
    }

    /**
     * Whether the class [owner], a static method of which the class [caller] calls, is an interface. An own one is only
     * read, for it may be the one that loads now; and beside a [caller] of Java 7 or older there is none with such a method.
     */
    private fun isInterface(owner: String, caller: ByteArray): Boolean = interfaces.getOrPut(owner) {
        val name = owner.replace('/', '.')
        try {
            if (has(name)) InterfaceCalls.canHaveThem(caller) && ClassReader(own(name)).access and Opcodes.ACC_INTERFACE != 0 else loadClass(name).isInterface
        } catch (e: ClassNotFoundException) {
            false
        } catch (e: LinkageError) {
            false // The call itself says what is wrong, if it's ever made.
        }
    }

    private fun has(name: String) = path(name).let { path -> classes.any { it.getEntry(path) != null } }

    /** Compose's class [name], for one that has a screen drawn with it. */
    private fun ofCompose(name: String): Class<*>? = if (ComposeLoader.gives(name)) screens?.find(name) else null

    private fun path(name: String) = name.replace('.', '/') + ".class"

    override fun findClass(name: String): Class<*> {
        val passedOn = InterfaceCalls.passedOn(name)
        val code = if (passedOn == null) own(name) else null
        if (code == null) ofCompose(name)?.let { return it }
        val bytes = when {
            passedOn != null -> InterfaceCalls.passing(loadClass(passedOn))
            code != null -> InterfaceCalls.redirect(code) { owner -> isInterface(owner, caller = code) }
            isStubbed(name) -> stubClass(name.replace('.', '/'), isInterface = name in interfaceNames)
            else -> throw ClassNotFoundException(name)
        }
        return defineClass(name, bytes, 0, bytes.size, domain)
    }

    override fun close() {
        try {
            super.close()
        } finally {
            classes.forEach { it.close() }
        }
    }

    companion object {
        // CloudStream app classes that are not in its library (sync, accounts, home screen...) are
        // stubbed too. Android resolves a missing class only when code uses it; the JVM can need
        // it while verifying a class, which would fail loading plugins that merely mention one.
        private val STUB_PREFIXES = listOf(
            "android.", "androidx.", "com.google.android.", "dalvik.", "org.xmlpull.", "com.lagradost.cloudstream3.",
        )

        /** Classes this loader makes up when the plugin's code mentions them; see [STUB_PREFIXES]. */
        fun isStubbed(className: String): Boolean = STUB_PREFIXES.any { className.startsWith(it) }

        /**
         * Android names its exceptions and errors so. Plugins catch them (ActivityNotFoundException),
         * and the JVM only accepts a Throwable there.
         */
        private fun superclassOf(internalName: String): String = when {
            internalName.endsWith("Exception") -> "java/lang/RuntimeException"
            internalName.endsWith("Error") -> "java/lang/Error"
            else -> "java/lang/Object"
        }

        private val PLACEHOLDER = arrayOf("dev/akash/cs3engine/stubs/Placeholder")

        private fun stubClass(internalName: String, isInterface: Boolean): ByteArray {
            val writer = ClassWriter(0)
            if (isInterface) {
                writer.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC or Opcodes.ACC_INTERFACE or Opcodes.ACC_ABSTRACT, internalName, null, "java/lang/Object", PLACEHOLDER)
            } else {
                val superclass = superclassOf(internalName)
                writer.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC or Opcodes.ACC_SUPER, internalName, null, superclass, PLACEHOLDER)
                writer.visitMethod(Opcodes.ACC_PUBLIC, "<init>", "()V", null, null).apply {
                    visitCode()
                    visitVarInsn(Opcodes.ALOAD, 0)
                    visitMethodInsn(Opcodes.INVOKESPECIAL, superclass, "<init>", "()V", false)
                    visitInsn(Opcodes.RETURN)
                    visitMaxs(1, 1)
                    visitEnd()
                }
            }
            writer.visitEnd()
            return writer.toByteArray()
        }
    }
}

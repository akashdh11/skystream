package dev.akash.cs3engine.jvm

import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassVisitor
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.MethodVisitor
import org.objectweb.asm.Opcodes
import org.objectweb.asm.Type
import java.lang.reflect.Modifier
import java.util.BitSet

/**
 * Calls of static methods that an interface has. Kotlin keeps there what fills in a function's defaults
 * (`Job.cancel$default`, `RowScope.weight$default`). DEX code calls one as it calls any class's, so the converter can't
 * tell, and the JVM refuses the call (IncompatibleClassChangeError). A class of Java 7 or older, which most extensions
 * come to, may not make such a call at all. So it goes to a class made here, which has a method for each of the
 * interface's and passes the call on.
 *
 * It's done as a class loads, not as it's converted: what is an interface is known then, and what an earlier version
 * converted works too.
 */
internal object InterfaceCalls {
    private const val DEFAULTS = "\$default"
    private const val PASSING = "dev/akash/cs3engine/calls/"
    private const val TEXT = 1
    private const val METHOD = 10
    private const val LAST = 't'.code.toByte()

    /** [code], a class file, with its calls of such methods passed on. [isInterface] is asked only for owners of methods named so. */
    fun redirect(code: ByteArray, isInterface: (owner: String) -> Boolean): ByteArray {
        val interfaces = owners(code).filter(isInterface)
        if (interfaces.isEmpty()) return code
        val reader = ClassReader(code)
        val writer = ClassWriter(reader, 0)
        reader.accept(
            object : ClassVisitor(Opcodes.ASM9, writer) {
                override fun visitMethod(access: Int, name: String?, descriptor: String?, signature: String?, exceptions: Array<out String>?) =
                    object : MethodVisitor(Opcodes.ASM9, super.visitMethod(access, name, descriptor, signature, exceptions)) {
                        override fun visitMethodInsn(opcode: Int, owner: String, name: String, descriptor: String, isInterface: Boolean) {
                            val passes = opcode == Opcodes.INVOKESTATIC && name.endsWith(DEFAULTS) && owner in interfaces
                            super.visitMethodInsn(opcode, if (passes) PASSING + owner else owner, name, descriptor, isInterface && !passes)
                        }
                    }
            },
            0,
        )
        return writer.toByteArray()
    }

    /** Whether interfaces of the version of [code], a class file, can have static methods: Java's can since its 8. */
    fun canHaveThem(code: ByteArray): Boolean = number(code, 6) >= Opcodes.V1_8

    /** The interface whose calls the class [name] passes on, or null for any other class. */
    fun passedOn(name: String): String? = PASSING.replace('/', '.').let { if (name.startsWith(it)) name.removePrefix(it) else null }

    /** The class that passes calls on to [type]. */
    fun passing(type: Class<*>): ByteArray {
        val owner = Type.getInternalName(type)
        val writer = ClassWriter(ClassWriter.COMPUTE_MAXS)
        writer.visit(Opcodes.V1_8, Opcodes.ACC_PUBLIC or Opcodes.ACC_SUPER or Opcodes.ACC_SYNTHETIC, PASSING + owner, null, "java/lang/Object", null)
        for (method in type.declaredMethods) {
            if (!Modifier.isStatic(method.modifiers) || !Modifier.isPublic(method.modifiers) || !method.name.endsWith(DEFAULTS)) continue
            val descriptor = Type.getMethodDescriptor(method)
            writer.visitMethod(Opcodes.ACC_PUBLIC or Opcodes.ACC_STATIC, method.name, descriptor, null, null).apply {
                visitCode()
                var at = 0
                for (argument in Type.getArgumentTypes(descriptor)) {
                    visitVarInsn(argument.getOpcode(Opcodes.ILOAD), at)
                    at += argument.size
                }
                visitMethodInsn(Opcodes.INVOKESTATIC, owner, method.name, descriptor, true)
                visitInsn(Type.getReturnType(descriptor).getOpcode(Opcodes.IRETURN))
                visitMaxs(0, 0)
                visitEnd()
            }
        }
        writer.visitEnd()
        return writer.toByteArray()
    }

    /**
     * The classes whose methods of that kind [code], a class file, names. Every class that an extension loads is looked at,
     * on an iPhone without a compiler: so it's a walk over the constants' numbers, and few of their texts are read.
     */
    private fun owners(code: ByteArray): Set<String> {
        val count = number(code, 8)
        val places = IntArray(count)
        var defaults: BitSet? = null
        var at = 10
        var i = 1
        while (i < count) {
            places[i] = at
            when (code[at].toInt()) {
                TEXT -> {
                    val end = at + 3 + number(code, at + 1)
                    if (code[end - 1] == LAST && endsAsDefaults(code, end)) defaults = (defaults ?: BitSet(count)).apply { set(i) }
                    at = end
                }
                5, 6 -> {
                    at += 9
                    i++ // A long and a double count twice.
                }
                7, 8, 16, 19, 20 -> at += 3
                15 -> at += 4
                else -> at += 5
            }
            i++
        }
        if (defaults == null) return emptySet()
        val owners = HashSet<String>()
        for (place in places) {
            if (place == 0 || code[place].toInt() != METHOD) continue
            if (!defaults[number(code, places[number(code, place + 3)] + 1)]) continue
            val name = places[number(code, places[number(code, place + 1)] + 1)]
            owners += String(code, name + 3, number(code, name + 1), Charsets.UTF_8)
        }
        return owners
    }

    private fun number(code: ByteArray, at: Int) = (code[at].toInt() and 0xFF shl 8) or (code[at + 1].toInt() and 0xFF)

    private fun endsAsDefaults(code: ByteArray, end: Int): Boolean {
        for (i in DEFAULTS.indices) if (code[end - DEFAULTS.length + i] != DEFAULTS[i].code.toByte()) return false
        return true
    }
}

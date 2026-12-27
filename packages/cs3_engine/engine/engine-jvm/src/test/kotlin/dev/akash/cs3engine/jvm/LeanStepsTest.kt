// The comparison is from Streamlah's engine-desktop (GPL-3.0), commit 24f3f89 (its FasterStepsTest), changed.
package dev.akash.cs3engine.jvm

import com.googlecode.d2j.dex.Dex2Asm
import com.googlecode.d2j.node.DexFileNode
import com.googlecode.d2j.node.DexMethodNode
import com.googlecode.d2j.reader.DexFileReader
import com.googlecode.d2j.reader.MultiDexFileReader
import com.googlecode.dex2jar.ir.IrMethod
import com.googlecode.dex2jar.ir.stmt.LabelStmt
import com.googlecode.dex2jar.ir.ts.Transformer
import dev.akash.cs3engine.jvm.ir.CopiesGone
import dev.akash.cs3engine.jvm.ir.OutOfSsa
import dev.akash.cs3engine.jvm.ir.Registers
import java.io.File
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The conversion's lean steps (OutOfSsa, Registers, CopiesGone) against dex2jar's own, which they stand in for: each
 * method, brought to where the step begins, goes through both and must come out the same. On the test extension; with
 * EXTENSIONS=<a folder of .cs3 files> on those too, but for methods over 3000 statements, which take dex2jar's own
 * minutes and gigabytes.
 */
class LeanStepsTest {
    /** dex2jar's steps, one by one. */
    private class Steps : Dex2Asm() {
        val copies: Transformer = T_REMOVE_LOCAL
        val outOfSsa: Transformer = T_UNSSA
        val registers: Transformer = T_IR_2_J_REG_ASSIGN

        /** [node]'s method, brought to where the copies go. */
        fun start(node: DexMethodNode): IrMethod = dex2ir(node).also {
            T_CLEAN_LABEL.transform(it)
            T_DEAD_CODE.transform(it)
        }

        /** From there to where it is taken out of SSA. */
        fun between(ir: IrMethod) {
            T_REMOVE_LOCAL.transform(ir)
            T_REMOVE_CONST.transform(ir)
            T_ZERO.transform(ir)
            if (T_NPE.transformReportChanged(ir)) {
                T_DEAD_CODE.transform(ir)
                T_REMOVE_LOCAL.transform(ir)
                T_REMOVE_CONST.transform(ir)
            }
            for (step in listOf(T_NEW, T_FILL_ARRAY, T_AGG, T_MULTI_ARRAY, T_VOID_INVOKE, T_DEAD_CODE, T_REMOVE_LOCAL, T_REMOVE_CONST, T_TYPE)) {
                step.transform(ir)
            }
        }
    }

    /** A copy to try a step on. IrMethod.clone gives phiLabels labels that aren't the statements': they are found again. */
    private fun copy(ir: IrMethod): IrMethod = ir.clone().also { copy ->
        copy.locals.forEachIndexed { i, local -> local.lsIndex = i }
        if (ir.phiLabels != null) {
            copy.phiLabels = copy.stmts.filterIsInstance<LabelStmt>().filter { !it.phis.isNullOrEmpty() }.toMutableList()
        }
    }

    /** All of [ir] as text, its locals by their place when [numbered], what a phi may be in order (dex2jar's is a hash's). */
    private fun text(ir: IrMethod, numbered: Boolean): String {
        if (numbered) ir.locals.forEachIndexed { i, local -> local.lsIndex = i }
        ir.stmts.filterIsInstance<LabelStmt>().forEachIndexed { i, label ->
            label.displayName = "L$i"
            label.phis?.forEach { phi -> phi.op2.ops = phi.op2.ops.sortedBy { it.toString() }.toTypedArray() }
        }
        val statements = ir.stmts.joinToString("\n") { stmt -> "$stmt" + ((stmt as? LabelStmt)?.phis?.map { "$it" }?.sorted() ?: "") }
        return statements + ir.locals.map { "$it" + it.valueType }
    }

    /** How many methods of [file] each step was compared on, and the steps that came out otherwise. */
    private fun compare(file: File): Pair<List<Int>, List<String>> {
        val steps = Steps()
        val dex = DexFileNode()
        val config = DexFileReader.SKIP_DEBUG or DexFileReader.DONT_SANITIZE_NAMES or DexFileReader.IGNORE_READ_EXCEPTION
        MultiDexFileReader.open(file.readBytes()).accept(dex, config)
        val wrong = ConcurrentLinkedQueue<String>()
        val counts = List(3) { AtomicInteger() }

        /** Whether dex2jar's step works on [ir] at all. */
        fun step(which: Int, at: DexMethodNode, ir: IrMethod, theirs: Transformer, ours: Transformer): Boolean {
            val expected = copy(ir)
            val actual = copy(ir)
            if (runCatching { theirs.transform(expected) }.isFailure) return false
            counts[which].incrementAndGet()
            val failure = runCatching { ours.transform(actual) }.exceptionOrNull()
            // The registers are what the last step gives the locals: they are compared, not numbered anew.
            if (failure != null || text(expected, which < 2) != text(actual, which < 2)) {
                wrong += "step $which of ${at.method.owner}.${at.method.name}: ${failure ?: "not the same"}"
            }
            return true
        }
        val methods = dex.clzs.flatMap { it.methods.orEmpty() }.filter { it.codeNode != null && it.codeNode.stmts.size <= 3000 }
        methods.parallelStream().forEach { method ->
            val ir = runCatching { steps.start(method) }.getOrNull() ?: return@forEach
            step(0, method, ir, steps.copies, CopiesGone())
            if (runCatching { steps.between(ir) }.isFailure) return@forEach
            if (!step(1, method, ir, steps.outOfSsa, OutOfSsa())) return@forEach
            steps.outOfSsa.transform(ir)
            step(2, method, ir, steps.registers, Registers())
        }
        return counts.map { it.get() } to wrong.toList()
    }

    @Test
    fun `each lean step comes out as dex2jar's own`() {
        val files = listOf(File(javaClass.getResource("/SkyStreamTest.cs3")!!.toURI())) +
            System.getenv("EXTENSIONS")?.let { File(it).listFiles { file -> file.extension == "cs3" }!!.sorted() }.orEmpty()
        val compared = IntArray(3)
        for (file in files) {
            val (counts, wrong) = compare(file)
            assertEquals(emptyList(), wrong.take(5), "${file.name}: ${wrong.size} differ")
            assertTrue(counts.all { it > 0 }, "${file.name}: $counts")
            counts.forEachIndexed { i, count -> compared[i] += count }
        }
        println("Lean steps: ${files.size} files, the same on ${compared.toList()} methods")
    }
}

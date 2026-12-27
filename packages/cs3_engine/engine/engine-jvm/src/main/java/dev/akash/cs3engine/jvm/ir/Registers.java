// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, which made it from dex2jar 2.4.38 (Apache-2.0).
package dev.akash.cs3engine.jvm.ir;

import com.googlecode.dex2jar.ir.IrMethod;
import com.googlecode.dex2jar.ir.expr.Local;
import com.googlecode.dex2jar.ir.expr.RefExpr;
import com.googlecode.dex2jar.ir.expr.Value;
import com.googlecode.dex2jar.ir.expr.Value.VT;
import com.googlecode.dex2jar.ir.stmt.Stmt;
import com.googlecode.dex2jar.ir.stmt.Stmt.ST;
import com.googlecode.dex2jar.ir.ts.Cfg;
import com.googlecode.dex2jar.ir.ts.Transformer;
import java.util.ArrayList;
import java.util.BitSet;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * dex2jar's Ir2JRegAssignTransformer (dex2jar 2.4.38, Apache-2.0), with the same registers for every method, faster:
 * see {@link OutOfSsa}.
 */
public final class Registers implements Transformer {
    private static final class Reg {
        final BitSet excludes = new BitSet();
        final BitSet prefers = new BitSet();
        char type;
        int reg = -1;
        /** How many of its own type it prefers and excludes. */
        int preferred;
        int excluded;

        boolean wide() {
            return type == 'J' || type == 'D';
        }
    }

    /** Which locals can't share a register, and which would rather; the registers of `this` and the parameters. */
    private static Reg[] graph(IrMethod method, Reg[] regs) {
        Reg[] args = new Reg[method.args.length + (method.isStatic ? 0 : 1)];
        Set<Stmt> tos = new HashSet<>();
        for (Stmt stmt : method.stmts) {
            if (stmt.st != ST.ASSIGN && stmt.st != ST.IDENTITY || stmt.getOp1().vt != VT.LOCAL) continue;
            int left = ((Local) stmt.getOp1()).lsIndex;
            Value op2 = stmt.getOp2();
            Cfg.collectTos(stmt, tos);
            for (Stmt to : tos) {
                BitSet live = LiveLocals.at(to);
                if (live != null) regs[left].excludes.or(live);
            }
            tos.clear();
            // The same register saves a load and a store.
            if (op2.vt == VT.LOCAL) {
                int right = ((Local) op2).lsIndex;
                regs[left].prefers.set(right);
                regs[right].prefers.set(left);
            }
            if (op2.vt == VT.THIS_REF) args[0] = regs[left];
            else if (op2.vt == VT.PARAMETER_REF) args[((RefExpr) op2).parameterIndex + (method.isStatic ? 0 : 1)] = regs[left];
        }
        for (int i = 0; i < regs.length; i++) {
            BitSet excludes = regs[i].excludes;
            for (int j = excludes.nextSetBit(0); j >= 0; j = excludes.nextSetBit(j + 1)) regs[j].excludes.set(i);
        }
        for (int i = 0; i < regs.length; i++) {
            regs[i].excludes.clear(i);
            regs[i].prefers.clear(i);
        }
        return args;
    }

    @Override
    public void transform(IrMethod method) {
        if (method.locals.isEmpty()) return;
        LiveLocals.find(method, false);
        Reg[] regs = new Reg[method.locals.size()];
        for (Local local : method.locals) {
            Reg reg = new Reg();
            char type = local.valueType.charAt(0);
            reg.type = type == '[' ? 'L' : type;
            local.tag = reg;
            regs[local.lsIndex] = reg;
        }
        Reg[] args = graph(method, regs);

        // `this` shares its register with none.
        if (!method.isStatic) {
            Reg self = args[0];
            for (int i = 0; i < regs.length; i++) {
                if (regs[i] != self) continue;
                for (Reg reg : regs) if (reg != self) reg.excludes.set(i);
                self.excludes.set(0, regs.length);
                self.excludes.clear(i);
            }
        }

        // `this` and the parameters, from 0.
        int arg = 0;
        int index = 0;
        if (!method.isStatic) args[arg++].reg = index++;
        for (String type : method.args) {
            Reg reg = args[arg++];
            if (reg != null) reg.reg = index;
            index += "J".equals(type) || "D".equals(type) ? 2 : 1;
        }

        Map<Character, List<Reg>> groups = new HashMap<>();
        Map<Character, BitSet> ofType = new HashMap<>();
        for (int i = 0; i < regs.length; i++) {
            groups.computeIfAbsent(regs[i].type, k -> new ArrayList<>()).add(regs[i]);
            ofType.computeIfAbsent(regs[i].type, k -> new BitSet()).set(i);
        }
        for (Reg reg : regs) {
            reg.excludes.and(ofType.get(reg.type));
            reg.prefers.and(ofType.get(reg.type));
            reg.excluded = reg.excludes.cardinality();
            reg.preferred = reg.prefers.cardinality();
        }

        BitSet taken = new BitSet();
        BitSet wanted = new BitSet();
        BitSet ofOthers = new BitSet();
        BitSet ofThis = new BitSet();
        for (Map.Entry<Character, List<Reg>> group : groups.entrySet()) {
            char type = group.getKey();
            boolean wide = type == 'J' || type == 'D';
            List<Reg> all = group.getValue();
            all.sort((a, b) -> a.preferred != b.preferred ? b.preferred - a.preferred : b.excluded - a.excluded);
            for (Reg reg : all) {
                if (reg.reg < 0) {
                    taken.clear();
                    for (int i = reg.excludes.nextSetBit(0); i >= 0; i = reg.excludes.nextSetBit(i + 1)) take(taken, regs[i]);
                    for (Reg a : args) if (a != null && a.type != type) take(taken, a);
                    taken.or(ofOthers);
                    wanted.clear();
                    for (int i = reg.prefers.nextSetBit(0); i >= 0; i = reg.prefers.nextSetBit(i + 1)) if (regs[i].reg >= 0) wanted.set(regs[i].reg);
                    for (int i = wanted.nextSetBit(0); i >= 0; i = wanted.nextSetBit(i + 1)) {
                        if (!taken.get(i) && !(wide && taken.get(i + 1))) {
                            reg.reg = i;
                            break;
                        }
                    }
                    if (reg.reg < 0) {
                        int free = taken.nextClearBit(0);
                        while (wide && taken.get(free + 1)) free = taken.nextClearBit(free + 1);
                        reg.reg = free;
                    }
                }
                ofThis.set(reg.reg);
                if (wide) ofThis.set(reg.reg + 1);
            }
            ofOthers.or(ofThis);
            ofThis.clear();
        }

        for (Local local : method.locals) {
            local.lsIndex = ((Reg) local.tag).reg;
            local.tag = null;
        }
        for (Stmt stmt : method.stmts) stmt.frame = null;
    }

    private static void take(BitSet taken, Reg reg) {
        if (reg.reg < 0) return;
        taken.set(reg.reg);
        if (reg.wide()) taken.set(reg.reg + 1);
    }
}

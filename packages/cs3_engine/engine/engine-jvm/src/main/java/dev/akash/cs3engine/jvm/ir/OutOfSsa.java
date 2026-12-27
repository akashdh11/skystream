// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, which made it from dex2jar 2.4.38 (Apache-2.0).
package dev.akash.cs3engine.jvm.ir;

import com.googlecode.dex2jar.ir.IrMethod;
import com.googlecode.dex2jar.ir.expr.Local;
import com.googlecode.dex2jar.ir.expr.Value;
import com.googlecode.dex2jar.ir.expr.Value.VT;
import com.googlecode.dex2jar.ir.stmt.AssignStmt;
import com.googlecode.dex2jar.ir.stmt.JumpStmt;
import com.googlecode.dex2jar.ir.stmt.LabelStmt;
import com.googlecode.dex2jar.ir.stmt.Stmt;
import com.googlecode.dex2jar.ir.stmt.Stmt.ST;
import com.googlecode.dex2jar.ir.stmt.StmtList;
import com.googlecode.dex2jar.ir.stmt.Stmts;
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
 * dex2jar's UnSSATransformer (dex2jar 2.4.38, Apache-2.0), with the same result on every method, faster: which locals
 * are in use where ({@link LiveLocals}) and which can't share a register are bits, not sets of objects. It was half of
 * the time an extension took to convert, and most of a big one's. LeanStepsTest holds it to dex2jar's own answers.
 */
public final class OutOfSsa implements Transformer {
    /** A local's register: its number, and the numbers of those it can't share one with. */
    private static final class Reg {
        final int id;
        final BitSet excludes = new BitSet();

        Reg(int id) {
            this.id = id;
        }
    }

    @Override
    public void transform(IrMethod method) {
        if (method.phiLabels == null || method.phiLabels.isEmpty()) return;
        // A phi's label right after another's gets a statement between them (dex2jar's issue 186).
        for (LabelStmt label : method.phiLabels) {
            Stmt next = label.getNext();
            if (next.st == ST.LABEL) {
                List<AssignStmt> phis = ((LabelStmt) next).phis;
                if (phis != null && !phis.isEmpty()) method.stmts.insertAfter(label, Stmts.nNop());
            }
        }
        LiveLocals.find(method, true);
        List<Reg> regs = new ArrayList<>(method.locals.size());
        for (Local local : method.locals) {
            Reg reg = new Reg(regs.size());
            local.tag = reg;
            regs.add(reg);
        }
        exclude(method, regs);
        separate(method, regs);
        assign(method, regs);

        for (Local local : method.locals) local.tag = null;
        for (Stmt stmt : method.stmts) stmt.frame = null;
        for (LabelStmt label : method.phiLabels) label.phis = null;
        method.phiLabels = null;
    }

    /** Which locals can't share a register: one assigned, and those in use after it. */
    private static void exclude(IrMethod method, List<Reg> regs) {
        Set<Stmt> tos = new HashSet<>();
        // A label is come to from many statements: its own set is made once.
        Map<Stmt, BitSet> withoutPhis = new HashMap<>();
        for (Stmt stmt : method.stmts) {
            if ((stmt.st == ST.ASSIGN || stmt.st == ST.IDENTITY) && stmt.getOp1().vt == VT.LOCAL) {
                Reg reg = (Reg) stmt.getOp1().tag;
                Cfg.collectTos(stmt, tos);
                for (Stmt to : tos) {
                    BitSet live = LiveLocals.at(to);
                    if (live == null) continue;
                    List<AssignStmt> phis = to.st == ST.LABEL ? ((LabelStmt) to).phis : null;
                    if (phis != null && !phis.isEmpty()) {
                        live = withoutPhis.get(to);
                        if (live == null) {
                            live = (BitSet) LiveLocals.at(to).clone();
                            for (AssignStmt phi : phis) live.clear(((Reg) phi.getOp1().tag).id);
                            withoutPhis.put(to, live);
                        }
                    }
                    reg.excludes.or(live);
                }
                // Not of itself (only a phi's local, below, can be told so). A local is assigned once here.
                reg.excludes.clear(reg.id);
                tos.clear();
            }
        }
        for (Stmt stmt : method.stmts) {
            if (stmt.st != ST.LABEL || stmt.frame == null) continue;
            List<AssignStmt> phis = ((LabelStmt) stmt).phis;
            if (phis == null || phis.isEmpty()) continue;
            BitSet live = LiveLocals.at(stmt);
            for (AssignStmt phi : phis) ((Reg) phi.getOp1().tag).excludes.or(live);
        }
        bothWays(regs);
    }

    private static void bothWays(List<Reg> regs) {
        for (Reg reg : regs) {
            for (int i = reg.excludes.nextSetBit(0); i >= 0; i = reg.excludes.nextSetBit(i + 1)) regs.get(i).excludes.set(reg.id);
        }
    }

    /** [reg] can't share with any of [others], nor they with it. */
    private static void exclude(Reg reg, BitSet others, List<Reg> regs) {
        reg.excludes.or(others);
        for (int i = others.nextSetBit(0); i >= 0; i = others.nextSetBit(i + 1)) regs.get(i).excludes.set(reg.id);
    }

    /** A phi's local in use together with one it is given: the phi gets a local of its own, then given to it (dex2jar's fixPhi). */
    private static void separate(IrMethod method, List<Reg> regs) {
        for (LabelStmt label : method.phiLabels) {
            // A label of phis no way leads to has nothing in use.
            LiveLocals.At at = (LiveLocals.At) label.frame;
            BitSet live = at == null ? new BitSet() : at.live;
            Map<Local, Map<Stmt, Local>> given = at == null ? new HashMap<>() : at.given;
            for (AssignStmt phi : label.phis) {
                Local a = (Local) phi.getOp1();
                Reg reg = (Reg) a.tag;
                boolean together = false;
                for (Value op : phi.getOp2().getOps()) {
                    if (reg.excludes.get(((Reg) op.tag).id)) {
                        together = true;
                        break;
                    }
                }
                if (!together) continue;
                Local own = (Local) a.clone();
                phi.op1 = own;
                Reg ownReg = new Reg(regs.size());
                regs.add(ownReg);
                own.tag = ownReg;
                method.locals.add(own);
                Stmt gets = Stmts.nAssign(a, own);
                Stmt next = label.getNext();
                boolean handler = next != null && next.st == ST.IDENTITY && next.getOp2().vt == VT.EXCEPTION_REF;
                method.stmts.insertAfter(handler ? next : label, gets);
                // Here it is the new one that is in use.
                if (live.get(reg.id)) {
                    live.clear(reg.id);
                    live.set(ownReg.id);
                }
                given.put(own, given.get(a));
                exclude(ownReg, live, regs);
            }
        }
    }

    /** Each phi's local assigned on every way to it (dex2jar's insertAssignPath). */
    private static void assign(IrMethod method, List<Reg> regs) {
        List<AssignStmt> buff = new ArrayList<>();
        for (LabelStmt label : method.phiLabels) {
            if (label.frame == null) continue;
            Map<Local, Map<Stmt, Local>> ways = ((LiveLocals.At) label.frame).given;
            for (Stmt from : label.cfgFroms) {
                if (!from.visited) continue;
                for (AssignStmt phi : label.phis) {
                    Local a = (Local) phi.getOp1();
                    Local given = ways.get(a).get(from);
                    if (given != a) buff.add(Stmts.nAssign(a, given));
                }
                if (!buff.isEmpty()) assign(method.stmts, from, label, buff, regs);
                buff.clear();
            }
        }
    }

    private static void assign(StmtList stmts, Stmt from, LabelStmt label, List<AssignStmt> buff, List<Reg> regs) {
        boolean before;
        if (from.exceptionHandlers != null && from.exceptionHandlers.contains(label)) {
            before = true;
        } else {
            switch (from.st) {
                case GOTO:
                case IF:
                    before = ((JumpStmt) from).getTarget().equals(label);
                    break;
                case TABLE_SWITCH:
                case LOOKUP_SWITCH:
                    before = true;
                    break;
                default:
                    before = false;
                    break;
            }
        }
        for (AssignStmt as : buff) {
            if (before) stmts.insertBefore(from, as);
            else stmts.insertAfter(from, as);
        }
        BitSet live = (BitSet) LiveLocals.at(from).clone();
        BitSet lefts = new BitSet();
        for (AssignStmt as : buff) lefts.set(((Reg) as.getOp1().tag).id);
        for (AssignStmt as : buff) {
            Reg left = (Reg) as.getOp1().tag;
            // All in use here but the one it is given.
            int right = ((Local) as.getOp2()).lsIndex;
            boolean used = live.get(right);
            live.clear(right);
            exclude(left, live, regs);
            live.set(right, used);
            exclude(left, lefts, regs);
        }
    }
}

// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, which made it from dex2jar 2.4.38 (Apache-2.0).
package dev.akash.cs3engine.jvm.ir;

import com.googlecode.dex2jar.ir.IrMethod;
import com.googlecode.dex2jar.ir.expr.Local;
import com.googlecode.dex2jar.ir.expr.Value;
import com.googlecode.dex2jar.ir.stmt.AssignStmt;
import com.googlecode.dex2jar.ir.stmt.BaseSwitchStmt;
import com.googlecode.dex2jar.ir.stmt.JumpStmt;
import com.googlecode.dex2jar.ir.stmt.LabelStmt;
import com.googlecode.dex2jar.ir.stmt.Stmt;
import com.googlecode.dex2jar.ir.stmt.Stmt.ST;
import com.googlecode.dex2jar.ir.ts.Cfg;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.BitSet;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Which locals are in use before each statement of a method: what dex2jar's LiveA and SimpleLiveAnalyze (Apache-2.0)
 * find, for {@link OutOfSsa} and {@link Registers}. Theirs keep an object for every local at every statement (gigabytes
 * for a method of 16,000 statements, and most of the time went to collecting them); here it is a bit for each. The
 * method is gone through as Cfg.dfs does, for what is assigned where and which local a phi is given on each way to it,
 * then backwards from every use until nothing changes.
 */
final class LiveLocals {
    /** What is known at a statement (its frame). */
    static final class At {
        /** The locals in use before it, by lsIndex. */
        BitSet live = new BitSet();
        /** Those that have a value before it. Shared by statements that assign nothing between them: never written to. */
        private BitSet defined;
        /** Its reads, and the locals phis are given on the ways out of it: after it, and to its handlers (before it). */
        private int[] reads = NONE;
        private BitSet givenAfter;
        private BitSet givenBefore;
        private int depth;
        /** A label's: its phis' locals, and for each which local it is given, by the statement come from. */
        private BitSet phis;
        Map<Local, Map<Stmt, Local>> given;
        /** Until it is visited: how deep each local of a phi got its value. */
        private int[] born;
    }

    private static final int[] NONE = new int[0];

    private final IrMethod method;
    /** By lsIndex, the place of a local some phi names in [At.born], or -1. */
    private final int[] inPhi;
    private int phiLocals;
    private final boolean strict;

    /** [strict]: reading a local that has no value is an error, as LiveA has it. */
    private LiveLocals(IrMethod method, boolean strict) {
        this.method = method;
        this.strict = strict;
        Cfg.reIndexLocal(method);
        Cfg.createCFG(method);
        inPhi = new int[method.locals.size()];
        Arrays.fill(inPhi, -1);
        if (method.phiLabels != null) {
            for (LabelStmt label : method.phiLabels) {
                for (AssignStmt phi : label.phis) {
                    place((Local) phi.getOp1());
                    for (Value op : phi.getOp2().getOps()) place((Local) op);
                }
            }
        }
    }

    private void place(Local local) {
        if (inPhi[local.lsIndex] < 0) inPhi[local.lsIndex] = phiLocals++;
    }

    /** Leaves an {@link At} as the frame of each statement that is reached; numbers the locals by their place. */
    static void find(IrMethod method, boolean strict) {
        LiveLocals live = new LiveLocals(method, strict);
        live.forward();
        live.backward();
    }

    static BitSet at(Stmt stmt) {
        return stmt == null || stmt.frame == null ? null : ((At) stmt.frame).live;
    }

    private void forward() {
        for (Stmt stmt : method.stmts) {
            stmt.visited = false;
            stmt.frame = null;
        }
        Stmt first = method.stmts.getFirst();
        if (first == null) return;
        At start = new At();
        start.defined = new BitSet();
        start.born = new int[phiLocals];
        first.frame = start;
        ArrayDeque<Stmt> stack = new ArrayDeque<>();
        stack.push(first);
        int[] reads = new int[16];
        while (!stack.isEmpty()) {
            Stmt stmt = stack.pop();
            if (stmt.visited) continue;
            stmt.visited = true;
            At at = (At) stmt.frame;
            int[] born = at.born;
            at.born = null;
            BitSet defined = at.defined;
            if (stmt.exceptionHandlers != null) {
                for (LabelStmt handler : stmt.exceptionHandlers) {
                    to(stmt, at, handler, defined, born, true);
                    stack.push(handler);
                }
            }
            Reads read = new Reads(defined, reads);
            Cfg.travel(stmt, read, false);
            reads = read.all;
            at.reads = read.count == 0 ? NONE : Arrays.copyOf(reads, read.count);
            if (read.assigned >= 0) {
                if (!defined.get(read.assigned)) {
                    defined = (BitSet) defined.clone();
                    defined.set(read.assigned);
                }
                if (inPhi[read.assigned] >= 0) {
                    // The values a handler was given are its own copy.
                    born[inPhi[read.assigned]] = at.depth;
                }
            }
            if (stmt.st.canSwitch()) {
                BaseSwitchStmt on = (BaseSwitchStmt) stmt;
                for (LabelStmt target : on.targets) {
                    to(stmt, at, target, defined, born, false);
                    stack.push(target);
                }
                to(stmt, at, on.defaultTarget, defined, born, false);
                stack.push(on.defaultTarget);
            }
            if (stmt.st.canBranch()) {
                LabelStmt target = ((JumpStmt) stmt).getTarget();
                to(stmt, at, target, defined, born, false);
                stack.push(target);
            }
            if (stmt.st.canContinue()) {
                Stmt next = stmt.getNext();
                if (next == null) continue;
                to(stmt, at, next, defined, born, false);
                stack.push(next);
            }
        }
    }

    private final class Reads implements Cfg.TravelCallBack {
        private final BitSet defined;
        int[] all;
        int count;
        int assigned = -1;

        Reads(BitSet defined, int[] all) {
            this.defined = defined;
            this.all = all;
        }

        @Override
        public Value onUse(Local local) {
            if (!defined.get(local.lsIndex)) {
                if (strict) throw new IllegalStateException(local + " is read before it has a value");
                return local;
            }
            if (count == all.length) all = Arrays.copyOf(all, count * 2);
            all[count++] = local.lsIndex;
            return local;
        }

        @Override
        public Value onAssign(Local local, AssignStmt as) {
            assigned = local.lsIndex;
            return local;
        }
    }

    /** On from [stmt] to [dist], with the locals that have a value there. */
    private void to(Stmt stmt, At from, Stmt dist, BitSet defined, int[] born, boolean handler) {
        At at = (At) dist.frame;
        List<AssignStmt> phis = dist.st == ST.LABEL ? ((LabelStmt) dist).phis : null;
        boolean first = at == null;
        if (first) {
            at = new At();
            dist.frame = at;
            at.depth = from.depth + 1;
            at.defined = defined;
            // Only one way leads to a statement that isn't a label, and it is the next one visited: it goes on with the same.
            at.born = dist.st == ST.LABEL ? born.clone() : born;
            if (phis != null && !phis.isEmpty()) {
                at.phis = new BitSet();
                at.given = new HashMap<>();
                at.defined = (BitSet) defined.clone();
                for (AssignStmt phi : phis) {
                    int local = ((Local) phi.getOp1()).lsIndex;
                    at.phis.set(local);
                    at.defined.set(local);
                    at.born[inPhi[local]] = at.depth;
                    at.given.put((Local) phi.getOp1(), new HashMap<>());
                }
            }
        }
        if (at.phis == null) return;
        for (AssignStmt phi : phis) {
            Local local = (Local) phi.getOp1();
            // The one that got its value last on this way (the first of them, when there are more).
            Local given = defined.get(local.lsIndex) ? local : null;
            for (Value op : phi.getOp2().getOps()) {
                Local other = (Local) op;
                if (!defined.get(other.lsIndex)) continue;
                if (given == null || born[inPhi[other.lsIndex]] > born[inPhi[given.lsIndex]]) given = other;
            }
            if (given == null) throw new IllegalStateException("nothing for " + phi + " on a way to it");
            if (handler) {
                if (from.givenBefore == null) from.givenBefore = new BitSet();
                from.givenBefore.set(given.lsIndex);
            } else {
                if (from.givenAfter == null) from.givenAfter = new BitSet();
                from.givenAfter.set(given.lsIndex);
            }
            at.given.get(local).put(stmt, given);
        }
    }

    private void backward() {
        List<Stmt> reached = new ArrayList<>();
        for (Stmt stmt : method.stmts) if (stmt.visited) reached.add(stmt);
        BitSet bits = new BitSet();
        BitSet one = new BitSet();
        boolean changed = true;
        while (changed) {
            changed = false;
            for (int i = reached.size() - 1; i >= 0; i--) {
                Stmt stmt = reached.get(i);
                At at = (At) stmt.frame;
                bits.clear();
                if (stmt.st.canSwitch()) {
                    BaseSwitchStmt on = (BaseSwitchStmt) stmt;
                    for (LabelStmt target : on.targets) from(target, bits, one);
                    from(on.defaultTarget, bits, one);
                }
                if (stmt.st.canBranch()) from(((JumpStmt) stmt).getTarget(), bits, one);
                if (stmt.st.canContinue()) from(stmt.getNext(), bits, one);
                if (at.givenAfter != null) bits.or(at.givenAfter);
                if ((stmt.st == ST.ASSIGN || stmt.st == ST.IDENTITY) && stmt.getOp1().vt == Value.VT.LOCAL) bits.clear(((Local) stmt.getOp1()).lsIndex);
                if (stmt.exceptionHandlers != null) for (LabelStmt handler : stmt.exceptionHandlers) from(handler, bits, one);
                if (at.givenBefore != null) bits.or(at.givenBefore);
                bits.and(at.defined);
                for (int read : at.reads) bits.set(read);
                if (!bits.equals(at.live)) {
                    at.live = (BitSet) bits.clone();
                    changed = true;
                }
            }
        }
    }

    /** What is in use at [to], but for its phis' own locals, which get their values there. */
    private static void from(Stmt to, BitSet bits, BitSet one) {
        if (to == null) return;
        At at = (At) to.frame;
        if (at.phis == null) {
            bits.or(at.live);
            return;
        }
        one.clear();
        one.or(at.live);
        one.andNot(at.phis);
        bits.or(one);
    }
}

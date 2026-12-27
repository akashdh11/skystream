// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, which made it from dex2jar 2.4.38 (Apache-2.0).
package dev.akash.cs3engine.jvm.ir;

import com.googlecode.dex2jar.ir.IrMethod;
import com.googlecode.dex2jar.ir.expr.Local;
import com.googlecode.dex2jar.ir.expr.Value;
import com.googlecode.dex2jar.ir.expr.Value.VT;
import com.googlecode.dex2jar.ir.stmt.AssignStmt;
import com.googlecode.dex2jar.ir.stmt.LabelStmt;
import com.googlecode.dex2jar.ir.stmt.Stmt;
import com.googlecode.dex2jar.ir.stmt.Stmt.ST;
import com.googlecode.dex2jar.ir.ts.Cfg;
import com.googlecode.dex2jar.ir.ts.StatedTransformer;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.IdentityHashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * dex2jar's RemoveLocalFromSSA (dex2jar 2.4.38, Apache-2.0): a local that is only another one is that one. The same
 * locals go, faster: a phi is followed back to the one local it can come from, or to more than one, where dex2jar kept
 * every ancestor of every phi; what stands in for a local is followed to its end once. See {@link OutOfSsa}.
 */
public final class CopiesGone extends StatedTransformer {
    private static final class Node {
        final Local local;
        final List<Node> children = new ArrayList<>();
        boolean phi;
        /** The one local that isn't a phi's it comes from; with [more], there are others. */
        Local from;
        boolean more;

        Node(Local local) {
            this.local = local;
        }

        /** Whether it now knows of more. */
        boolean comesFrom(Local one, boolean many) {
            if (more) return false;
            if (many || from != null && one != null && from != one) {
                more = true;
                return true;
            }
            if (from == null && one != null) {
                from = one;
                return true;
            }
            return false;
        }
    }

    private static boolean phisOfOne(List<LabelStmt> labels, Map<Local, Local> instead) {
        if (labels == null) return false;
        Map<Local, Node> nodes = new HashMap<>();
        for (LabelStmt label : labels) {
            for (AssignStmt as : label.phis) {
                Node child = nodes.computeIfAbsent((Local) as.getOp1(), Node::new);
                child.phi = true;
                for (Value op : as.getOp2().getOps()) {
                    if (op != child.local) nodes.computeIfAbsent((Local) op, Node::new).children.add(child);
                }
            }
        }
        ArrayDeque<Node> next = new ArrayDeque<>();
        for (Node node : nodes.values()) {
            if (node.phi) continue;
            for (Node child : node.children) if (child.comesFrom(node.local, false)) next.add(child);
        }
        while (!next.isEmpty()) {
            Node node = next.poll();
            for (Node child : node.children) if (child.comesFrom(node.from, node.more)) next.add(child);
        }
        Set<Local> gone = new HashSet<>();
        for (Node node : nodes.values()) {
            if (node.phi && !node.more && node.from != null) {
                instead.put(node.local, node.from);
                gone.add(node.local);
            }
        }
        for (Iterator<LabelStmt> it = labels.iterator(); it.hasNext(); ) {
            LabelStmt label = it.next();
            label.phis.removeIf(phi -> gone.contains(phi.getOp1()));
            if (label.phis.isEmpty()) {
                label.phis = null;
                it.remove();
            }
        }
        return !gone.isEmpty();
    }

    /** `a = phi(b)`: a is b. */
    private static boolean simplePhis(List<LabelStmt> labels, Map<Local, Local> instead) {
        if (labels == null) return false;
        boolean changed = false;
        Set<Value> ops = new HashSet<>();
        for (Iterator<LabelStmt> labelsLeft = labels.iterator(); labelsLeft.hasNext(); ) {
            LabelStmt label = labelsLeft.next();
            for (Iterator<AssignStmt> it = label.phis.iterator(); it.hasNext(); ) {
                AssignStmt phi = it.next();
                Collections.addAll(ops, phi.getOp2().getOps());
                ops.remove(phi.getOp1());
                if (ops.size() == 1) {
                    it.remove();
                    changed = true;
                    instead.put((Local) phi.getOp1(), (Local) ops.iterator().next());
                }
                ops.clear();
            }
            if (label.phis.isEmpty()) {
                label.phis = null;
                labelsLeft.remove();
            }
        }
        return changed;
    }

    /** `a = b`, a in no phi: a is b. */
    private static boolean simpleAssigns(List<LabelStmt> labels, List<AssignStmt> assigns, Map<Local, Local> instead, IrMethod method) {
        Set<Value> inPhis = new HashSet<>();
        if (labels != null) {
            for (LabelStmt label : labels) for (AssignStmt phi : label.phis) inPhis.addAll(Arrays.asList(phi.getOp2().getOps()));
        }
        return assigns.removeIf(as -> {
            if (inPhis.contains(as.getOp1())) return false;
            method.stmts.remove(as);
            instead.put((Local) as.getOp1(), (Local) as.getOp2());
            return true;
        });
    }

    private static void inPhis(List<LabelStmt> labels, Map<Local, Local> instead) {
        if (labels == null) return;
        Set<Value> ops = new HashSet<>();
        for (LabelStmt label : labels) {
            for (AssignStmt phi : label.phis) {
                for (Value op : phi.getOp2().getOps()) {
                    Value now = instead.get(op);
                    ops.add(now != null ? now : op);
                }
                ops.remove(phi.getOp1());
                phi.getOp2().setOps(ops.toArray(new Value[0]));
                ops.clear();
            }
        }
    }

    /** What stands in for each local, to the end of the way: a is b and b is c, so a is c. */
    private static void toTheEnd(Map<Local, Local> instead) {
        List<Local> way = new ArrayList<>();
        for (Map.Entry<Local, Local> entry : instead.entrySet()) {
            Local end = entry.getValue();
            Local next = instead.get(end);
            if (next == null || next == end) continue;
            way.clear();
            while (next != null && next != end) {
                way.add(end);
                // Round and round: dex2jar would never come out.
                if (way.size() > instead.size()) throw new IllegalStateException("locals that stand in for each other");
                end = next;
                next = instead.get(end);
            }
            entry.setValue(end);
            for (Local on : way) instead.put(on, end);
        }
    }

    @Override
    public boolean transformReportChanged(IrMethod method) {
        List<LabelStmt> labels = method.phiLabels;
        List<AssignStmt> assigns = new ArrayList<>();
        for (Stmt p = method.stmts.getFirst(); p != null; p = p.getNext()) {
            if (p.st == ST.ASSIGN && p.getOp1().vt == VT.LOCAL && p.getOp2().vt == VT.LOCAL) assigns.add((AssignStmt) p);
        }
        Map<Local, Local> instead = new HashMap<>();
        boolean changed = true;
        while (changed) {
            changed = false;
            if (phisOfOne(labels, instead)) {
                toTheEnd(instead);
                inPhis(labels, instead);
            }
            while (simplePhis(labels, instead)) {
                toTheEnd(instead);
                inPhis(labels, instead);
            }
            while (simpleAssigns(labels, assigns, instead, method)) {
                toTheEnd(instead);
                for (AssignStmt as : assigns) {
                    Local to = instead.get(as.getOp2());
                    if (to != null) as.setOp2(to);
                }
                changed = true;
            }
            inPhis(labels, instead);
        }
        if (instead.isEmpty()) return false;
        Set<Local> gone = Collections.newSetFromMap(new IdentityHashMap<>());
        gone.addAll(instead.keySet());
        method.locals.removeIf(gone::contains);
        Cfg.travelMod(method.stmts, new Cfg.TravelCallBack() {
            @Override
            public Value onAssign(Local v, AssignStmt as) {
                return v;
            }

            @Override
            public Value onUse(Local v) {
                Local now = instead.get(v);
                return now == null ? v : now;
            }
        }, true);
        return true;
    }
}

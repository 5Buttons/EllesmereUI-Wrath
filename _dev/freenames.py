"""List free (global) names a Lua file reads or writes, with first line.

usage: python _dev/freenames.py FILE [--base GITREV]
With --base, prints only names that are free now but were not free in the
file at GITREV: a deleted local that is still referenced shows up here.
"""
import subprocess, sys
from luaparser import ast, astnodes as A

sys.setrecursionlimit(100000)


def free_names(src):
    tree = ast.parse(src)
    out = {}

    def visit(node, scope):
        if isinstance(node, list):
            for n in node:
                visit(n, scope)
            return
        if not isinstance(node, A.Node):
            return
        if isinstance(node, A.Name):
            if not any(node.id in s for s in scope):
                ln = getattr(node, "line", None) or 0
                out.setdefault(node.id, ln)
            return
        if isinstance(node, A.Block):
            scope = scope + [set()]
            for st in node.body:
                visit(st, scope)
            return
        if isinstance(node, A.LocalAssign):
            visit(node.values, scope)
            for t in node.targets:
                scope[-1].add(t.id)
            return
        if isinstance(node, A.LocalFunction):
            scope[-1].add(node.name.id)
            visit_func(node.args, node.body, scope)
            return
        if isinstance(node, (A.Function, A.Method)):
            if isinstance(node, A.Function):
                visit(node.name, scope)
                extra = []
            else:
                visit(node.source, scope)
                extra = ["self"]
            visit_func(node.args, node.body, scope, extra)
            return
        if isinstance(node, A.AnonymousFunction):
            visit_func(node.args, node.body, scope)
            return
        if isinstance(node, A.Fornum):
            visit(node.start, scope); visit(node.stop, scope); visit(node.step, scope)
            s = scope + [{node.target.id}]
            visit(node.body, s)
            return
        if isinstance(node, A.Forin):
            visit(node.iter, scope)
            s = scope + [{t.id for t in node.targets}]
            visit(node.body, s)
            return
        if isinstance(node, A.Repeat):
            # until sees the body's locals
            s = scope + [set()]
            for st in node.body.body:
                visit(st, s)
            visit(node.test, s)
            return
        if isinstance(node, A.Index):
            visit(node.value, scope)
            if node.notation == A.IndexNotation.SQUARE:
                visit(node.idx, scope)
            return
        if isinstance(node, A.Invoke):
            visit(node.source, scope)
            visit(node.args, scope)
            return
        if isinstance(node, A.Field):
            if node.between_brackets:
                visit(node.key, scope)
            visit(node.value, scope)
            return
        for k, v in vars(node).items():
            if k.startswith("_") or k in ("comments", "first_token", "last_token"):
                continue
            visit(v, scope)

    def visit_func(args, body, scope, extra=()):
        s = scope + [set(extra) | {a.id for a in args if isinstance(a, A.Name)}]
        visit(body, s)

    visit(tree, [set()])
    return out


def main():
    p = sys.argv[1]
    src = open(p, encoding="utf-8", errors="replace").read()
    now = free_names(src)
    if "--base" in sys.argv:
        rev = sys.argv[sys.argv.index("--base") + 1]
        old_src = subprocess.run(["git", "show", f"{rev}:{p.replace(chr(92), '/')}"],
                                 capture_output=True, text=True, encoding="utf-8", errors="replace").stdout
        old = free_names(old_src)
        for n in sorted(set(now) - set(old)):
            print(f"NEW {n} line {now[n]}")
    else:
        for n in sorted(now):
            print(n, now[n])


if __name__ == "__main__":
    main()

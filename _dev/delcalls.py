"""Delete statement-level calls of methods that are no-ops on 3.3.5.

usage: python _dev/delcalls.py [--dry] Meth1,Meth2,... [files/dirs...]
A statement `x:Meth(...)` or `X.Meth(...)` is removed when Meth is listed.
Each changed file is validated with Lua 5.1 before it is written.
"""
import os, re, sys
from luaparser import ast, astnodes as A
sys.path.insert(0, os.path.dirname(__file__))
from fold import Folder
import lupa.lua51 as L

VERBOSE = "-v" in sys.argv
lua = L.LuaRuntime(encoding=None)
check = lua.eval("function(s) local f, e = loadstring(s) return e end")


def name_of(n):
    if isinstance(n, A.Invoke):
        return getattr(n.func, "id", None)
    if isinstance(n, A.Call) and isinstance(n.func, A.Name):
        return n.func.id
    if isinstance(n, A.Call) and isinstance(n.func, A.Index) and isinstance(n.func.idx, A.Name):
        return n.func.idx.id
    return None


def process(path, names, dry):
    src = open(path, encoding="utf-8").read()
    if not any(m in src for m in names):
        return 0
    f = Folder(src)
    cuts = []

    def is_probe(e):
        """X.Meth or X.Meth and ... : nil once the method is gone."""
        if isinstance(e, A.AndLoOp):
            return is_probe(e.left) or is_probe(e.right)
        return isinstance(e, A.Index) and isinstance(e.idx, A.Name) and e.idx.id in names \
            and getattr(e, "notation", None) != A.IndexNotation.SQUARE

    def is_pcall(c):
        return isinstance(c, A.Call) and getattr(c.func, "id", None) == "pcall" and c.args \
            and is_probe(c.args[0])

    def visit(n):
        for c in Folder.children(n):
            stmt = getattr(c, "_stmt", False)
            if stmt and (isinstance(c, A.If) and c.orelse is None and is_probe(c.test) or is_pcall(c)):
                sp = f.span(c)
                if sp:
                    body = src[sp[0]:sp[1] + 1]
                    if isinstance(c, A.If) and "\n" in body and VERBOSE:
                        print("  if-body", path, src.count("\n", 0, sp[0]) + 1, body.replace("\n", " | ")[:160])
                    cuts.append(sp)
                    continue
            if isinstance(c, (A.Invoke, A.Call)) and name_of(c) in names and stmt:
                sp = f.span(c)
                if sp:
                    cuts.append(sp)
                    continue
            visit(c)

    tree = ast.parse(src)
    for blk in (b for b in ast.walk(tree) if isinstance(b, A.Block)):
        for st in blk.body:
            st._stmt = True
    visit(tree.body)
    if not cuts:
        return 0
    out = src
    for s, e in sorted(cuts, reverse=True):
        e += 1
        m = re.match(r"[ \t]*;?", out[e:])
        e += m.end()
        ls = out.rfind("\n", 0, s) + 1
        le = out.find("\n", e)
        le = len(out) if le < 0 else le
        if not out[ls:s].strip() and not out[e:le].strip():
            s, e = ls, min(le + 1, len(out))   # the call was the whole line
        out = out[:s] + out[e:]
    err = check(out.encode("utf-8"))
    if err:
        print("FAIL", path, err.decode("utf-8", "replace"))
        return 0
    if not dry:
        open(path, "w", encoding="utf-8", newline="\n").write(out)
    return len(cuts)


def main():
    args = sys.argv[1:]
    dry = "--dry" in args
    args = [a for a in args if a not in ("--dry", "-v")]
    names = set(args[0].split(","))
    roots = args[1:] or ["."]
    total = 0
    for r in roots:
        files = [r] if r.endswith(".lua") else [
            os.path.join(dp, x) for dp, _, fs in os.walk(r) for x in fs
            if x.endswith(".lua") and not re.search(r"[\\/](Libs|_dev|Compat|\.git)([\\/]|$)", dp)]
        for p in files:
            n = process(p, names, dry)
            if n:
                print(f"{n:4} {p}")
                total += n
    print("total", total)


main()

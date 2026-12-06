"""Constant-fold retail-only guards out of Lua source, preserving all other text.

On 3.3.5 the secret-value API is constant: issecretvalue(x) / issecrettable(x) /
hasanysecretvalues(...) / C_Secrets.Should*(...) are always false and
canaccess*(...) is always true. This tool replaces those calls with the
constant, simplifies the boolean expressions and if/elseif chains they sit in,
and deletes guards that became dead (`if false then return end`). Everything
not touched by a fold is copied byte for byte.

Usage: python _dev/fold.py [--dry] [--false=f1,f2] [--true=g1] FILE...
(--false/--true add file-local wrapper functions with a constant result)
Prints a per-file summary and the lines still mentioning a target.
"""
import re, sys
from luaparser import ast, astnodes as A

FALSE_FUNCS = {"issecretvalue", "issecrettable", "hasanysecretvalues"}
TRUE_FUNCS = {"canaccessvalue", "canaccesstable", "canaccessallvalues"}
SECRETS_TRUE = {"CanCompareUnitTokens"}          # C_Secrets.X -> true
NIL_NAMES = set()                                 # --nilname=x: locals/globals that are nil/false
NIL_FIELDS = set()                                # --nil=Tbl.f: removed functions (nil)
TRUE_FIELDS = set()                               # --truefield=Tbl.f: fields that are always true
TRUE_NAMES = set()                                # --truename=x: locals/globals that are always true
PURE_FUNCS = {"type", "tonumber", "tostring", "select", "rawget", "rawequal", "next", "unpack"}
DEL = "\x00"                                      # deletion marker (removed in post-pass)
TARGET_RE = re.compile(r"\b(issecretvalue|issecrettable|hasanysecretvalues|canaccess(?:value|table|allvalues)|C_Secrets)\b")


class Folder:
    def __init__(self, src):
        self.src = src
        self.aliases = {}   # local alias name -> True/False result of calling it
        self.nil_aliases = set()
        self.changed = 0

    # ---------------------------------------------------------------- helpers
    def span(self, n):
        s, e = n.start_char, n.stop_char
        if s is None or e is None:
            return None
        if isinstance(n, (A.Call, A.Invoke)) and not getattr(n, "wrapped", False):
            s = self.call_start(n, s, e)
        return s, e

    def call_start(self, n, s, e):
        """luaparser sometimes starts a call span at '('; walk back over the callee."""
        f = n.func if isinstance(n, A.Call) else n.source
        fs = self.span(f) if f is not None else None
        if fs and fs[0] < s:
            return fs[0]
        # find the opening paren matching the closing one at e, then the callee text before it
        if self.src[e] != ")":
            return s
        depth, i = 0, e
        while i >= 0:
            c = self.src[i]
            if c == ")":
                depth += 1
            elif c == "(":
                depth -= 1
                if depth == 0:
                    break
            i -= 1
        j = i
        while j > 0 and self.src[j - 1] in " \t":
            j -= 1
        m = re.search(r"[\w.:\[\]\"']+$", self.src[max(0, j - 200):j])
        return j - len(m.group(0)) if m else s

    def text(self, n):
        s, e = self.span(n)
        return self.src[s:e + 1]

    @staticmethod
    def children(n):
        out = []
        for k, v in vars(n).items():
            if k.startswith("_") or k in ("parent", "comments", "first_token", "last_token"):
                continue
            if isinstance(v, A.Block):
                out.extend(v.body)          # blocks carry no span: use their statements
            elif isinstance(v, A.ElseIf):
                out.extend(Folder.children(v))  # an elseif span covers only its own clause
            elif isinstance(v, A.Node):
                out.append(v)
            elif isinstance(v, list):
                out.extend(x for x in v if isinstance(x, A.Node))
        return out

    def callee_name(self, n):
        f = n.func if isinstance(n, A.Call) else None
        if isinstance(f, A.Name):
            return f.id
        if isinstance(f, A.Index) and isinstance(f.value, A.Name) and isinstance(f.idx, A.Name):
            if f.value.id == "_G":
                return f.idx.id
            if f.value.id == "C_Secrets":
                return "C_Secrets." + f.idx.id
            return f.value.id + "." + f.idx.id
        return None

    @staticmethod
    def dotted(n):
        if isinstance(n, A.Index) and isinstance(n.value, A.Name) and isinstance(n.idx, A.Name)                 and getattr(n, "notation", None) != A.IndexNotation.SQUARE:
            return n.value.id + "." + n.idx.id
        return None

    def is_nil(self, n):
        """A removed function (or a local alias of one): nil on 3.3.5."""
        if isinstance(n, A.Name):
            return n.id in self.nil_aliases or n.id in NIL_NAMES
        return self.dotted(n) in NIL_FIELDS

    def call_const(self, n):
        name = self.callee_name(n)
        if name is None:
            return None
        if name in FALSE_FUNCS or name in NIL_FIELDS or name in self.nil_aliases:
            return False
        if name in TRUE_FUNCS:
            return True
        if name in self.aliases:
            return self.aliases[name]
        if name.startswith("C_Secrets."):
            return name[10:] in SECRETS_TRUE
        return None

    def is_target(self, n):
        if isinstance(n, (A.Name, A.Index)) and self.is_nil(n):
            return True
        if isinstance(n, A.Call) and self.call_const(n) is not None:
            return True
        if isinstance(n, A.Name) and (n.id in FALSE_FUNCS or n.id in TRUE_FUNCS
                                      or n.id in self.aliases or n.id == "C_Secrets"):
            return True
        if isinstance(n, A.Index) and isinstance(n.value, A.Name) and n.value.id == "C_Secrets":
            return True
        if isinstance(n, A.Index) and self.dotted(n) in TRUE_FIELDS:
            return True
        if isinstance(n, A.Name) and n.id in TRUE_NAMES:
            return True
        return False

    def has_target(self, n):
        if n is None:
            return False
        if self.is_target(n):
            return True
        return any(self.has_target(c) for c in self.children(n))

    def pure(self, n):
        """No side effects other than calls we fold or known-pure builtins."""
        if isinstance(n, (A.Call, A.Invoke)):
            if isinstance(n, A.Call) and (self.call_const(n) is not None
                                          or (isinstance(n.func, A.Name) and n.func.id in PURE_FUNCS)):
                return all(self.pure(a) for a in n.args)
            return False
        return all(self.pure(c) for c in self.children(n))

    def val(self, n):
        """Truthiness of an expression when it is constant on 3.3.5, else None."""
        if isinstance(n, A.TrueExpr):
            return True
        if isinstance(n, (A.FalseExpr, A.Nil)):
            return False
        if isinstance(n, A.Call):
            return self.call_const(n)
        if isinstance(n, (A.Name, A.Index)) and self.is_nil(n):
            return False           # the function was removed
        if isinstance(n, A.Index) and self.dotted(n) in TRUE_FIELDS:
            return True
        if isinstance(n, A.Name) and n.id in TRUE_NAMES:
            return True
        if isinstance(n, (A.EqToOp, A.NotEqToOp)):
            for a, b in ((n.left, n.right), (n.right, n.left)):
                if isinstance(b, (A.TrueExpr, A.FalseExpr)) and self.has_target(a):
                    v = self.val(a)
                    if v is None:
                        return None
                    eq = (v == isinstance(b, A.TrueExpr))
                    return eq if isinstance(n, A.EqToOp) else (not eq)
            return None
        if isinstance(n, A.Name) and self.is_target(n):
            return True            # the function / table exists
        if isinstance(n, A.Index) and self.is_target(n):
            return True
        if isinstance(n, A.ULNotOp):
            v = self.val(n.operand)
            return None if v is None else (not v)
        if isinstance(n, A.AndLoOp):
            l, r = self.val(n.left), self.val(n.right)
            if l is False:
                return False
            if l is True:
                return r
            if r is False and self.pure(n.left):
                return False
            return None
        if isinstance(n, A.OrLoOp):
            l, r = self.val(n.left), self.val(n.right)
            if l is True:
                return True
            if l is False:
                return r
            if r is True and self.pure(n.left):
                return True
            return None
        return None

    @staticmethod
    def wrap(n, t):
        if getattr(n, "wrapped", False) and not re.fullmatch(r"[\w.:\[\]\"'#]+(\([^()]*\))?", t):
            return "(" + t + ")"
        return t

    # ---------------------------------------------------------------- rewrite
    def splice(self, n):
        s, e = self.span(n)
        out, pos = [], s
        kids = [c for c in self.children(n) if self.has_target(c) and self.span(c)]
        kids.sort(key=lambda c: self.span(c)[0])
        for c in kids:
            cs, ce = self.span(c)
            if cs < pos or ce > e:
                continue            # bad span: leave this child as is
            out.append(self.src[pos:cs])
            out.append(self.new(c))
            pos = ce + 1
        out.append(self.src[pos:e + 1])
        return "".join(out)

    def new(self, n):
        if not self.has_target(n) or self.span(n) is None:
            return self.text(n) if self.span(n) else ""
        if isinstance(n, A.If):
            return self.new_if(n)
        if isinstance(n, A.Expression) or isinstance(n, (A.Call, A.Name, A.Index)):
            v = self.val(n)
            # a bare function name is only folded as an operand of and/or/not
            if v is not None and self.pure(n) and not isinstance(n, (A.Name, A.Index)):
                self.changed += 1
                return "true" if v else "false"
            if isinstance(n, A.AndLoOp):
                lv, rv = self.val(n.left), self.val(n.right)
                if lv is True and self.pure(n.left):
                    self.changed += 1
                    return self.wrap(n, self.new(n.right))
                if rv is True:
                    self.changed += 1
                    return self.wrap(n, self.new(n.left))
            if isinstance(n, A.OrLoOp):
                # (const-true and <literal>) or x  ->  <literal>
                if isinstance(n.left, A.AndLoOp) and self.val(n.left.left) is True                         and self.pure(n.left.left)                         and isinstance(n.left.right, (A.String, A.Number, A.TrueExpr, A.Table)):
                    self.changed += 1
                    return self.wrap(n, self.text(n.left.right))
                lv, rv = self.val(n.left), self.val(n.right)
                if lv is False and self.pure(n.left):
                    self.changed += 1
                    return self.wrap(n, self.new(n.right))
                if rv is False and self.pure(n.right):
                    self.changed += 1
                    return self.wrap(n, self.new(n.left))
        return self.splice(n)

    def next_token(self, pos):
        """Index of the next non-space, non-comment char at or after pos."""
        src = self.src
        while pos < len(src):
            if src[pos].isspace():
                pos += 1
            elif src.startswith("--[[", pos) or re.match(r"--\[=*\[", src[pos:pos + 8]):
                m = re.match(r"--\[(=*)\[", src[pos:])
                close = "]" + m.group(1) + "]"
                pos = src.index(close, pos) + len(close)
            elif src.startswith("--", pos):
                nl = src.find("\n", pos)
                pos = len(src) if nl < 0 else nl
            else:
                return pos
        return pos

    def body_start(self, test):
        """Position right after the 'then' that follows a clause test."""
        p = self.next_token(self.span(test)[1] + 1)
        assert self.src.startswith("then", p), self.src[p:p + 20]
        return p + 4

    def block_end(self, body, after):
        """Position of the keyword ending a block (else/elseif/end)."""
        stmts = body.body if body is not None else []
        last = max((self.span(s)[1] for s in stmts if self.span(s)), default=after - 1)
        return self.next_token(max(last + 1, after))

    def new_if(self, n):
        s, e = self.span(n)
        clauses, node = [], n
        while True:
            bs = self.body_start(node.test)
            clauses.append((node, node.test, node.body, self.span(node)[0], bs))
            if isinstance(node.orelse, A.ElseIf):
                node = node.orelse
            else:
                break
        else_body = node.orelse if isinstance(node.orelse, A.Block) else None
        last_body_end = self.block_end(clauses[-1][2], clauses[-1][4])
        if else_body is not None:
            assert self.src.startswith("else", last_body_end)
            else_kw = last_body_end
            end_kw = self.block_end(else_body, else_kw + 4)
        else:
            else_kw, end_kw = None, last_body_end
        assert self.src.startswith("end", end_kw) and end_kw + 2 == e, (self.src[end_kw:end_kw + 10], e)

        kept, final = [], ("else", else_body, else_kw + 4) if else_body is not None else None
        dropped = False
        for (cn, test, body, cs, bs) in clauses:
            v = self.val(test) if self.has_target(test) else None
            if v is not None and self.pure(test):
                dropped = True
                if v is False:
                    continue
                final = ("then", body, bs)
                break
            kept.append((cn, test, body, cs, bs))
        if not dropped:
            return self.splice(n)
        self.changed += 1

        def body_text(body, start, stop):
            out, pos = [], start
            for st in (body.body if body is not None else []):
                sp = self.span(st)
                if not sp:
                    continue
                out.append(self.src[pos:sp[0]])
                out.append(self.new(st))
                pos = sp[1] + 1
            out.append(self.src[pos:stop])
            return "".join(out)

        def bounds_after(idx):
            # start of whatever follows clause idx in the ORIGINAL chain
            if idx + 1 < len(clauses):
                return clauses[idx + 1][3]
            return else_kw if else_kw is not None else end_kw

        if not kept:
            if final is None:
                return DEL
            _, body, bstart = final
            stop = self.block_end(body, bstart)
            return self.inline(body, body_text(body, bstart, stop))

        parts = []
        for i, (cn, test, body, cs, bs) in enumerate(kept):
            kw = "if" if i == 0 else "elseif"
            idx = next(k for k, c in enumerate(clauses) if c[0] is cn)
            stop = bounds_after(idx)
            parts.append(kw + " " + self.new(test) + " then" + body_text(body, bs, stop))
        if final is not None:
            _, body, bstart = final
            stop = self.block_end(body, bstart)
            parts.append("else" + body_text(body, bstart, stop))
        parts.append("end")
        return "".join(parts)

    def inline(self, body, text):
        """Statements of a block in place of the if statement that held them."""
        stmts = body.body if body is not None else []
        if not stmts:
            return DEL
        # locals keep their scope; a return/break must stay the last statement of a block
        if any(isinstance(st, (A.LocalAssign, A.LocalFunction)) for st in stmts) \
                or isinstance(stmts[-1], (A.Return, A.Break)):
            return "do" + text + "end"
        lines = text.strip("\n").split("\n")
        # dedent one level relative to the first statement line
        first = next((l for l in lines if l.strip()), "")
        ind = len(first) - len(first.lstrip())
        cut = 4 if ind >= 4 else ind
        lines = [l[cut:] if l[:cut].strip() == "" else l for l in lines]
        return "\n".join(lines).strip()


def fold_once(src):
    f = Folder(src)
    if not TARGET_RE.search(src):
        return src, 0
    tree = ast.parse(src)
    # aliases: `local x = issecretvalue` / `local x = _G.issecretvalue` (single target and value)
    for node in ast.walk(tree):
        if isinstance(node, A.LocalAssign) and len(node.targets) == 1 and len(node.values) == 1:
            v = node.values[0]
            fn = v.id if isinstance(v, A.Name) else (
                v.idx.id if isinstance(v, A.Index) and isinstance(v.value, A.Name)
                and v.value.id == "_G" and isinstance(v.idx, A.Name) else None)
            if fn in FALSE_FUNCS or fn in TRUE_FUNCS:
                f.aliases[node.targets[0].id] = fn in TRUE_FUNCS
            elif Folder.dotted(v) in NIL_FIELDS:
                f.nil_aliases.add(node.targets[0].id)
    out = []
    pos = 0
    for st in tree.body.body:
        sp = f.span(st)
        if not sp:
            continue
        out.append(src[pos:sp[0]])
        out.append(f.new(st))
        pos = sp[1] + 1
    out.append(src[pos:])
    return "".join(out), f.changed


def cleanup(text):
    lines = text.split("\n")
    out = []
    for line in lines:
        if DEL in line and line.replace(DEL, "").strip(" \t;") == "":
            # drop the line, plus an orphaned secret-only comment block above it
            k = len(out)
            while k > 0 and out[k - 1].lstrip().startswith("--"):
                k -= 1
            block = out[k:]
            if block and any("secret" in l.lower() for l in block):
                del out[k:]
            continue
        if DEL in line:
            line = line.replace(DEL + ";", "").replace(DEL, "").rstrip()
        out.append(line)
    text = "\n".join(out)
    # unused alias locals
    nil_alt = "".join("|" + re.escape(x) for x in sorted(NIL_FIELDS))
    for m in list(re.finditer(r"^[ \t]*local\s+(\w+)\s*=\s*(?:_G\.)?(issecretvalue|issecrettable|hasanysecretvalues|canaccess\w+%s)[ \t]*\n(?![ \t]*(?:and|or)\b)" % nil_alt, text, re.M)):
        # rough: ignore comments and the declaration itself when counting uses
        code = re.sub(r"--[^\n]*", "", text.replace(m.group(0), "\n", 1))
        if not re.search(r"\b%s\b" % re.escape(m.group(1)), code):
            text = text.replace(m.group(0), "", 1)
    return text


_lua = None
def lua_syntax_error(text, name):
    global _lua
    if _lua is None:
        import lupa.lua51 as lua51
        rt = lua51.LuaRuntime(encoding=None)
        _lua = rt.eval(b"function(s, n) local f, e = loadstring(s, n); return e end")
    e = _lua(text.encode("utf-8"), name.encode())
    return e.decode("utf-8", "replace") if e else None


def main():
    dry = "--dry" in sys.argv
    for a in sys.argv[1:]:
        if a.startswith("--false="):
            FALSE_FUNCS.update(a[8:].split(","))
        elif a.startswith("--true="):
            TRUE_FUNCS.update(a[7:].split(","))
        elif a.startswith("--nilname="):
            NIL_NAMES.update(a[10:].split(","))
        elif a.startswith("--nil="):
            NIL_FIELDS.update(a[6:].split(","))
        elif a.startswith("--truefield="):
            TRUE_FIELDS.update(a[12:].split(","))
        elif a.startswith("--truename="):
            TRUE_NAMES.update(a[11:].split(","))
    global TARGET_RE
    names = "|".join(re.escape(x) for x in sorted(FALSE_FUNCS | TRUE_FUNCS | NIL_FIELDS | NIL_NAMES | TRUE_FIELDS | TRUE_NAMES))
    TARGET_RE = re.compile(r"\b(" + names + r"|C_Secrets)\b")
    files = [a for a in sys.argv[1:] if not a.startswith("--")]
    total = 0
    for p in files:
        src = open(p, encoding="utf-8").read()
        new, n = src, 0
        for rnd in range(6):
            try:
                new2, c = fold_once(new)
            except Exception as e:
                print(f"{p}: round {rnd + 1} failed ({type(e).__name__}: {str(e)[:80]}); kept last valid text")
                break
            new2 = cleanup(new2)
            err = lua_syntax_error(new2, p)
            if err:
                print(f"{p}: round {rnd + 1} produced invalid Lua ({err}); kept last valid text")
                with open(p + ".foldfail", "w", encoding="utf-8", newline="\n") as fh:
                    fh.write(new2)
                break
            n += c
            if new2 == new:
                break
            new = new2
        left = [(i + 1, l.strip()) for i, l in enumerate(new.split("\n")) if TARGET_RE.search(l)]
        if n or left:
            print(f"{p}: {n} folds, {len(left)} lines left")
            for ln, l in left[:40]:
                print(f"    {ln}: {l[:110]}")
        total += n
        if not dry and new != src:
            open(p, "w", encoding="utf-8", newline="\n").write(new)
    print("total folds:", total)


if __name__ == "__main__":
    main()

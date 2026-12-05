"""Syntax-check all addon Lua files with a real Lua 5.1 and verify TOC entries.

Usage: python _dev/lint.py [root]   (needs: pip install lupa)
Exit code 1 on any error.
"""
import os, re, sys
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
import lupa.lua51 as lua51

root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..")
L = lua51.LuaRuntime(encoding=None)  # raw bytes: some files are not UTF-8
check = L.eval(b"function(src, name) local f, err = loadstring(src, name); return err end")

errors = 0
for addon in sorted(d for d in os.listdir(root) if d.startswith("EllesmereUI")):
    base = os.path.join(root, addon)
    # 1) every .lua file must parse as Lua 5.1
    for dp, _, files in os.walk(base):
        for f in files:
            if f.endswith(".lua"):
                p = os.path.join(dp, f)
                with open(p, "rb") as fh:
                    src = fh.read()
                err = check(src, ("@" + os.path.relpath(p, root)).encode())
                if err:
                    print("SYNTAX", err.decode("utf-8", "replace")); errors += 1
    # 2) every file named in a TOC must exist
    for toc in (f for f in os.listdir(base) if f.endswith(".toc")):
        for line in open(os.path.join(base, toc), encoding="utf-8", errors="replace"):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            entry = re.sub(r"\s*\[.*\]$", "", line).replace("\\", os.sep)
            if not os.path.exists(os.path.join(base, entry)):
                print(f"TOC {addon}/{toc}: missing {line}"); errors += 1

print("lint:", "OK" if errors == 0 else f"{errors} error(s)")
sys.exit(1 if errors else 0)

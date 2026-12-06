"""Headless 3.3.5a (12340) addon harness.

usage: python _dev/harness/run.py <scenario.lua> [-v] [--chat] [--disable=ADDON[,ADDON]]

--disable leaves addons of the scenario's `enable` list unloaded, e.g. an
optional compat library, to test the addon on clients without it.

The scenario is a Lua file returning a table (see README.md). Exit code is
the number of errors raised by the tested addons (0 = clean).
"""
import json, os, sys

try:
    from lupa import lua51
except ImportError:
    sys.exit("needs lupa:  pip install lupa")

HERE = os.path.dirname(os.path.abspath(__file__))


def fs(p, base):
    """absolute, forward slashes, trailing slash kept for folders"""
    p = os.path.normpath(os.path.join(base, p)).replace("\\", "/")
    return p


def glob_sv(pattern, addons):
    """(mtime, folder) for each SavedVariables folder holding a file of these addons"""
    import glob
    out = []
    for d in glob.glob(pattern):
        times = [os.path.getmtime(os.path.join(d, a + ".lua")) for a in addons
                 if os.path.isfile(os.path.join(d, a + ".lua"))]
        if times:
            out.append((max(times), d))
    return out


def newest(found):
    return max(found)[1].replace("\\", "/") if found else None


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    if not args:
        sys.exit(__doc__)
    scenario = os.path.abspath(args[0])
    lua = lua51.LuaRuntime(unpack_returned_tuples=True, register_eval=False)

    def read_file(p):
        try:
            with open(p, "rb") as f:
                return f.read()
        except OSError:
            return None

    def list_dir(p):
        try:
            names = sorted(n for n in os.listdir(p) if os.path.isdir(os.path.join(p, n)))
        except OSError:
            return None
        return lua.table_from(names)

    def out(s):
        print(s if isinstance(s, str) else s.decode("utf-8", "replace"), flush=True)

    loader = lua.eval("function(src, name) return assert(loadstring(src, name)) end")
    cfg = loader(read_file(scenario), "@" + os.path.basename(scenario))()
    off = {n.lower() for a in sys.argv[1:] if a.startswith("--disable=")
           for n in a.split("=", 1)[1].split(",") if n}
    if off and cfg["enable"]:
        keep = [n for n in cfg["enable"].values() if n.lower() not in off]
        cfg["enable"] = lua.table_from(keep)
        print("disabled:", ", ".join(sorted(off)))
    sdir = os.path.dirname(scenario)
    # resolve paths relative to the scenario file
    if cfg["framexml"]:
        cfg["framexml"] = fs(cfg["framexml"], sdir) + "/"
    dirs = cfg["addonDirs"]
    if dirs:
        for i in list(dirs.keys()):
            dirs[i] = fs(dirs[i], sdir) + "/"
    sv = cfg["savedVariables"]
    if sv and sv["wtf"]:
        # newest account / character that has saved variables of an enabled addon
        wtf = fs(sv["wtf"], sdir)
        names = [n for n in (cfg["enable"] or {}).values()]
        acc = newest(glob_sv(os.path.join(wtf, "Account", "*", "SavedVariables"), names))
        if acc:
            sv["account"] = acc
            ch = newest(glob_sv(os.path.join(os.path.dirname(acc), "*", "*", "SavedVariables"), names))
            if ch:
                sv["character"] = ch
                # the character the saved variables belong to
                realm, char = ch.split("/")[-3], ch.split("/")[-2]
                if not cfg["player"]:
                    cfg["player"] = lua.table()
                if not cfg["player"]["name"]:
                    cfg["player"]["name"] = char
                if not cfg["player"]["realm"]:
                    cfg["player"]["realm"] = realm
            print("savedVariables:", acc, "|", ch or "-")
    if sv:
        for k in ("account", "character"):
            if sv[k]:
                sv[k] = fs(sv[k], sdir) + "/"
    if "-v" in sys.argv:
        cfg["verbose"] = True
    if "--chat" in sys.argv:
        cfg["showChat"] = True

    api_path = fs(cfg["api"] or os.path.join(HERE, "api335.json"), sdir)
    with open(api_path, encoding="utf-8") as f:
        api = json.load(f)

    H = lua.table()
    H["G"] = lua.table()
    H["api"] = lua.table_from(api, recursive=True)
    H["config"] = cfg
    H["readFile"] = read_file
    H["listDir"] = list_dir
    H["out"] = out
    H["scenarioFile"] = os.path.basename(scenario)
    H["engineDir"] = HERE.replace("\\", "/") + "/engine/"
    main_lua = loader(read_file(os.path.join(HERE, "engine", "main.lua")), "@harness/main.lua")
    n = main_lua(H)
    sys.exit(min(int(n or 0), 100))


if __name__ == "__main__":
    main()

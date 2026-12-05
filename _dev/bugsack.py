"""Print BugGrabber errors from the latest sessions, deduplicated.
Usage: python _dev/bugsack.py [sessions=1] [savedvars path]
Parses the SavedVariables file with Lua (lupa): message/stack may be a string
or an array of string chunks."""
import sys
from lupa import LuaRuntime
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
n = int(sys.argv[1]) if len(sys.argv) > 1 else 1
path = sys.argv[2] if len(sys.argv) > 2 else r"C:\Games\Chromiefresh\WTF\Account\AYRO\SavedVariables\!BugGrabber.lua"
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(open(path, encoding="utf-8", errors="replace").read())
db = lua.globals().BugGrabberDB


def text(v):
    if v is None:
        return ""
    if isinstance(v, (str, bytes)):
        return v.decode("utf-8", "replace") if isinstance(v, bytes) else v
    return "".join(text(v[i]) for i in range(1, len(v) + 1))


errs = []
for _, e in (db.errors or {}).items():
    msg = text(e.message)
    msg = msg.split("\nLocals:")[0]
    errs.append((int(e.session or 0), text(e.time), int(e.counter or 1), msg, text(e.stack)))
if not errs:
    print("no errors")
    sys.exit()
last = max(x[0] for x in errs)
for se, t, c, msg, stack in errs:
    if se > last - n:
        print(f"=== session {se} {t} x{c}\n{msg}\n" + "\n".join(stack.split("\n")[:6]) + "\n")

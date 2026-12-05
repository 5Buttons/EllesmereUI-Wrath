"""Print BugGrabber errors from the latest sessions, deduplicated.
Usage: python _dev/bugsack.py [sessions=1] [savedvars path]"""
import re, sys
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
n = int(sys.argv[1]) if len(sys.argv) > 1 else 1
path = sys.argv[2] if len(sys.argv) > 2 else r"C:\Games\Chromiefresh\WTF\Account\AYRO\SavedVariables\!BugGrabber.lua"
s = open(path, encoding="utf-8", errors="replace").read()
BS = chr(92)
errs = []
for e in re.findall(r"\{(.*?)\n\t*\},?", s, re.S):
    m = re.search(r'\["message"\] = "((?:[^"\\]|\\.)*)"', e)
    if not m:
        continue
    get = lambda k, d: (re.search(r'\["%s"\] = "?([^",\n]*)' % k, e) or [None, d])[1]
    msg = m.group(1).replace(BS + "n", "\n").replace(BS + BS, BS)
    stack = re.search(r'\["stack"\] = "((?:[^"\\]|\\.)*)"', e)
    stack = stack.group(1).replace(BS + "n", "\n").replace(BS + BS, BS) if stack else ""
    errs.append((int(get("session", 0)), get("time", ""), int(get("counter", 1)), msg, stack))
last = max(x[0] for x in errs)
for se, t, c, msg, stack in errs:
    if se > last - n:
        print(f"=== session {se} {t} x{c}\n{msg}\n" + "\n".join(stack.split("\n")[:6]) + "\n")

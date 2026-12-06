"""Rewrite retail C_AddOns.* calls to the native 3.3.5 API.

usage: python _dev/addons_native.py <root>
Native in 3.3.5 (in-game): IsAddOnLoaded, LoadAddOn, EnableAddOn, DisableAddOn,
GetNumAddOns, GetAddOnInfo, GetAddOnMetadata. Missing in-game (glue only):
GetAddOnEnableState, SaveAddOns -> EllesmereUI helpers / dropped.
GetAddOnInfo: 3.3.5 returns name, title, notes, enabled, loadable, reason;
every suite caller reads only name/title, so the swap is safe.
"""
import os, re, sys

NATIVE = ["IsAddOnLoaded", "LoadAddOn", "EnableAddOn", "DisableAddOn",
          "GetNumAddOns", "GetAddOnInfo", "GetAddOnMetadata"]
HELPER = {
    "GetAddOnEnableState": "EllesmereUI.AddOnEnableState",
    "IsAddOnLoadable": "EllesmereUI.AddOnLoadable",
    "DoesAddOnExist": "EllesmereUI.AddOnExists",
}

def rewrite(s):
    s = re.sub(r"^[ \t]*C_AddOns\.SaveAddOns\(\)[ \t]*\n", "", s, flags=re.M)
    s = s.replace("Enum.AddOnEnableState.None", "0")
    for n in NATIVE:
        s = s.replace("C_AddOns." + n, n)
    for n, h in HELPER.items():
        s = s.replace("C_AddOns." + n, h)
    # guards that tested the namespace
    s = re.sub(r"\bC_AddOns and ", "", s)
    s = re.sub(r"\bnot C_AddOns or ", "", s)
    s = re.sub(r" or not C_AddOns\b", "", s)
    return s

root = sys.argv[1]
changed = 0
for dp, _, files in os.walk(root):
    d = dp.replace(chr(92), "/")
    if "/.git" in d or "/_dev" in d or "/Libs" in d or d.endswith("/Compat"):
        continue
    for f in files:
        if not f.endswith(".lua"):
            continue
        p = os.path.join(dp, f)
        s = open(p, encoding="utf-8").read()
        t = rewrite(s)
        if t != s:
            open(p, "w", encoding="utf-8", newline="\n").write(t)
            changed += 1
print("files", changed)

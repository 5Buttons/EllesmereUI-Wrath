"""Extract the 3.3.5a (12340) script API from the client decompilation.

usage: python _dev/harness/gen_api.py <wowdecomp root>
writes _dev/harness/api335.json:
  classes:  { CClass: { "parents": [...], "methods": [...], "scripts": [...] } }
  types:    { "Button": "CSimpleButton", ... }   widget type -> class
  globals:  [ C functions registered in-game (Glue excluded) ]
"""
import json, os, re, sys

root = sys.argv[1]
out = os.path.join(os.path.dirname(__file__), "api335.json")

classes = {}
globals_ = set()

def cls(name):
    return classes.setdefault(name, {"parents": [], "methods": [], "scripts": [], "tables": []})

TABLE_RE = re.compile(r"(?:static\s+)?(?:const\s+)?(?:FrameScript_Method|luaL_Reg)\s+(\w+)\[\]\s*=\s*\{(.*?)\};", re.S)
ENTRY_RE = re.compile(r'\{\s*"(\w+)"\s*,')
REG_RE = re.compile(r"void\s+(\w+)::RegisterScriptMethods\s*\(\s*lua_State\*\s*\w+\s*\)\s*\{(.*?)\n\}", re.S)
PARENT_RE = re.compile(r"(\w+)::RegisterScriptMethods\s*\(")
FILL_RE = re.compile(r"FillScriptMethodTable\s*\(\s*\w+\s*,\s*(\w+)\s*,")
SCRIPT_FN_RE = re.compile(r"(\w+)::GetScriptByName\s*\(.*?\)\s*\{(.*?)\n\}", re.S)
SCRIPT_NAME_RE = re.compile(r'SStrCmpI\s*\(\s*name\s*,\s*"(\w+)"')
SCRIPT_PARENT_RE = re.compile(r"(\w+)::GetScriptByName\s*\(")

for dp, _, files in os.walk(root):
    rel = os.path.relpath(dp, root).replace(os.sep, "/")
    glue = "/Glue" in "/" + rel
    for f in files:
        if not f.endswith(".cpp"):
            continue
        src = open(os.path.join(dp, f), encoding="utf-8", errors="replace").read()
        tables = {m.group(1): ENTRY_RE.findall(m.group(2)) for m in TABLE_RE.finditer(src)}
        for m in REG_RE.finditer(src):
            c = cls(m.group(1))
            body = m.group(2)
            for p in PARENT_RE.findall(body):
                if p != m.group(1) and p not in c["parents"]:
                    c["parents"].append(p)
            for t in FILL_RE.findall(body):
                c["methods"] += tables.get(t, [])
        for m in SCRIPT_FN_RE.finditer(src):
            c = cls(m.group(1))
            c["scripts"] += SCRIPT_NAME_RE.findall(m.group(2))
            for p in SCRIPT_PARENT_RE.findall(m.group(2)):
                if p != m.group(1) and p not in c["parents"]:
                    c["parents"].append(p)
        if not glue:
            used = set(FILL_RE.findall(src))
            for name, entries in tables.items():
                if name not in used:
                    globals_.update(entries)

TYPES = {
    "Frame": "CSimpleFrame", "Button": "CSimpleButton", "CheckButton": "CSimpleCheckbox",
    "EditBox": "CSimpleEditBox", "ScrollFrame": "CSimpleScrollFrame", "Slider": "CSimpleSlider",
    "StatusBar": "CSimpleStatusBar", "ColorSelect": "CSimpleColorSelect", "Model": "CSimpleModel",
    "MovieFrame": "CSimpleMovieFrame", "SimpleHTML": "CSimpleHTML", "MessageFrame": "CSimpleMessageFrame",
    "ScrollingMessageFrame": "CSimpleMessageScrollFrame", "Texture": "CSimpleTexture",
    "FontString": "CSimpleFontString", "Font": "CSimpleFont", "AnimationGroup": "CSimpleAnimGroup",
    "Animation": "CSimpleAnim", "Alpha": "CSimpleAlphaAnim", "Translation": "CSimpleTranslationAnim",
    "Scale": "CSimpleScaleAnim", "Rotation": "CSimpleRotationAnim", "Path": "CSimplePathAnim",
    "ControlPoint": "CSimpleControlPoint", "Cooldown": "CGCooldown", "GameTooltip": "CGTooltip",
    "Minimap": "CGMinimapFrame", "PlayerModel": "CGCharacterModelBase", "DressUpModel": "CGDressUpModelFrame",
    "TabardModel": "CGTabardModelFrame", "QuestPOIFrame": "CGQuestPOIFrame",
}
compat = ""
fs = open(os.path.join(root, "Engine/Source/FrameScript/FrameScript.cpp"), encoding="utf-8").read()
i = fs.find("s_compatLua =")
if i >= 0:
    block = fs[i:fs.index('";', i) + 1]
    compat = "".join(x.replace("\\n", "\n").replace('\\"', '"')
                     for x in re.findall(r'"((?:[^"\\]|\\.)*)"', block))
# Script events the client can signal (WoW/Source/Ui/Types.h SCRIPT_EVENTS)
types_h = open(os.path.join(root, "WoW/Source/Ui/Types.h"), encoding="utf-8").read()
events = set(re.findall(r"\bEVENT\(\s*(\w+)\s*,", types_h)) | set(re.findall(r'EVENT_ALIAS\(\s*\w+\s*,\s*"(\w+)"', types_h))
json.dump({"classes": classes, "types": TYPES, "globals": sorted(globals_), "compatLua": compat,
           "events": sorted(events)},
          open(out, "w"), indent=1, sort_keys=True)

def all_methods(c, seen=None):
    seen = seen or set()
    if c in seen or c not in classes:
        return set()
    seen.add(c)
    s = set(classes[c]["methods"])
    for p in classes[c]["parents"]:
        s |= all_methods(p, seen)
    return s
for t, c in sorted(TYPES.items()):
    print(f"{t:22s} {c:26s} methods={len(all_methods(c)):3d} parents={classes.get(c, {}).get('parents')}")
print("globals", len(globals_), "events", len(events))

"""Retail atlases for the 3.3.5a client.

The 3.3.5 client has no atlases. For every name in _dev/atlas335.txt this cuts
the atlas out of its retail sheet (exported to PNG with wow.export), pads it to
power-of-two edges, writes an uncompressed 32-bit TGA to EllesmereUI/media/atlas
and generates EllesmereUI/Compat/Compat_AtlasData.lua (file, texcoords, size).
Compat_Widgets.lua serves those names to tex:SetAtlas and C_Texture.GetAtlasInfo.

Atlas coordinates come from Blizzard's AtlasInfo.lua as published by
Ketho/BlizzardInterfaceResources (fetched once into _dev/.cache).

  python _dev/atlas335.py                 build every listed atlas
  python _dev/atlas335.py --scan          atlas names used in the code, with status
  python _dev/atlas335.py --fetch         refresh the cached AtlasInfo.lua
  options: --export DIR (wow.export root, default ~/wow.export), --max PX
"""
import argparse, os, re, sys, urllib.request
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "_dev", ".cache", "AtlasInfo.lua")
URL = "https://raw.githubusercontent.com/Ketho/BlizzardInterfaceResources/live/Resources/AtlasInfo.lua"
LIST = os.path.join(ROOT, "_dev", "atlas335.txt")
OUT_DIR = os.path.join(ROOT, "EllesmereUI", "media", "atlas")
OUT_LUA = os.path.join(ROOT, "EllesmereUI", "Compat", "Compat_AtlasData.lua")
GAME_DIR = "Interface\\AddOns\\EllesmereUI\\media\\atlas\\"
MAX_TEX = 1024  # 3.3.5 texture edge limit used throughout the port


def fetch():
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with urllib.request.urlopen(URL) as r:
        data = r.read()
    with open(CACHE, "wb") as f:
        f.write(data)
    print("fetched AtlasInfo.lua (%d bytes)" % len(data))


def load_atlasinfo():
    """name (lower) -> [(sheet key, (w, h, l, r, t, b))], every sheet holding it."""
    if not os.path.exists(CACHE):
        fetch()
    idx, sheet = {}, None
    key_re = re.compile(r'\s*\["([^"]+)"\]\s*=\s*\{\s*(--.*)?$')
    ent_re = re.compile(r'\s*\["([^"]+)"\]\s*=\s*\{([^}]*)\}')
    for line in open(CACHE, encoding="utf-8"):
        m = key_re.match(line)
        if m:
            sheet = m.group(1)
            continue
        m = ent_re.match(line)
        if m and sheet:
            v = [x.strip() for x in m.group(2).split(",")]
            try:
                vals = (int(v[0]), int(v[1]), float(v[2]), float(v[3]), float(v[4]), float(v[5]))
            except (ValueError, IndexError):
                continue
            idx.setdefault(m.group(1).lower(), []).append((sheet, vals, m.group(1)))
    return idx


def wanted():
    names = []
    for line in open(LIST, encoding="utf-8"):
        line = line.split("#", 1)[0].strip()
        if line:
            names.append(line)
    return names


def p2(n):
    v = 1
    while v < n:
        v *= 2
    return v


def write_tga(img, path):
    """Uncompressed 32-bit BGRA TGA, bottom-left origin (what 3.3.5 loads)."""
    img = img.convert("RGBA")
    w, h = img.size
    hdr = bytes([0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w & 255, w >> 8, h & 255, h >> 8, 32, 8])
    r, g, b, a = img.transpose(Image.FLIP_TOP_BOTTOM).split()
    with open(path, "wb") as f:
        f.write(hdr)
        f.write(Image.merge("RGBA", (b, g, r, a)).tobytes())


def crop(export, sheet, vals):
    png = os.path.join(export, sheet.lower().replace("\\", "/") + ".png")
    if not os.path.exists(png):
        return None, png
    im = Image.open(png)
    W, H = im.size
    _, _, l, r, t, b = vals
    box = (round(l * W), round(t * H), round(r * W), round(b * H))
    return im.crop(box), png


def pick(cands, export, maxdim):
    """The sharpest exported variant (1x / 2x sheet) no larger than maxdim, else the smallest."""
    got = []
    for sheet, vals, real in cands:
        img, png = crop(export, sheet, vals)
        if img is not None and img.size[0] > 0 and img.size[1] > 0:
            got.append((img, sheet, vals, real))
    if not got:
        return None
    fit = [g for g in got if max(g[0].size) <= maxdim]
    if fit:
        return max(fit, key=lambda g: g[0].size[0] * g[0].size[1])
    return min(got, key=lambda g: g[0].size[0] * g[0].size[1])


def fname(name):
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")


def build(export, maxdim):
    idx = load_atlasinfo()
    os.makedirs(OUT_DIR, exist_ok=True)
    rows, missing, made = [], [], set()
    for name in wanted():
        cands = idx.get(name.lower())
        if not cands:
            missing.append((name, "not in retail AtlasInfo"))
            continue
        g = pick(cands, export, maxdim)
        if not g:
            need = ", ".join(sorted({c[0] for c in cands}))
            missing.append((name, "export needed: " + need))
            continue
        img, sheet, vals, real = g
        # The atlas's logical size is its 1x entry's (what retail GetAtlasInfo
        # and SetAtlas(name, true) give), whichever sheet the pixels came from.
        lw, lh = min((c[1][0], c[1][1]) for c in cands)
        w, h = img.size
        cap = min(maxdim, MAX_TEX)
        if max(w, h) > cap:  # too big even as the smallest variant: scale down
            s = cap / max(w, h)
            img = img.resize((max(1, round(w * s)), max(1, round(h * s))), Image.LANCZOS)
            w, h = img.size
        PW, PH = p2(w), p2(h)
        canvas = Image.new("RGBA", (PW, PH), (0, 0, 0, 0))
        canvas.paste(img, (0, 0))
        # Repeat the last column/row into the padding: bilinear sampling at the
        # atlas edge then blends with the atlas, not with transparent black.
        if PW > w:
            canvas.paste(img.crop((w - 1, 0, w, h)), (w, 0))
        if PH > h:
            canvas.paste(canvas.crop((0, h - 1, PW, h)), (0, h))
        fn = fname(name)
        write_tga(canvas, os.path.join(OUT_DIR, fn + ".tga"))
        made.add(fn + ".tga")
        rows.append((name, fn, w / PW, h / PH, lw, lh, sheet))
    for f in os.listdir(OUT_DIR):
        if f.lower().endswith(".tga") and f not in made:
            os.remove(os.path.join(OUT_DIR, f))
            print("removed stale", f)
    write_lua(rows)
    print("built %d atlas(es) into %s" % (len(rows), os.path.relpath(OUT_DIR, ROOT)))
    for name, why in missing:
        print("  MISSING %-45s %s" % (name, why))
    return 1 if missing else 0


def write_lua(rows):
    out = [
        "-- GENERATED by _dev/atlas335.py from _dev/atlas335.txt: do not edit.",
        "-- Retail atlas name -> { file, left, right, top, bottom, width, height }:",
        "-- the atlas cut from its retail sheet into its own power-of-two TGA",
        "-- (EllesmereUI\\media\\atlas), served by Compat_Widgets.lua to SetAtlas",
        "-- and C_Texture.GetAtlasInfo. Width/height are the retail atlas size.",
        "if not EUI_CLIENT_335 then return end",
        "local D = \"%s\"" % GAME_DIR.replace("\\", "\\\\"),
        "EUI_COMPAT.ATLAS_RETAIL = {",
    ]
    for name, fn, r, b, w, h, sheet in sorted(rows, key=lambda x: x[0].lower()):
        out.append('    ["%s"] = { D .. "%s", 0, %.6g, 0, %.6g, %d, %d }, -- %s' % (name, fn, r, b, w, h, sheet))
    out.append("}")
    with open(OUT_LUA, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def scan(export):
    """Every literal atlas name in the addons, with where it would come from."""
    idx = load_atlasinfo()
    pat = re.compile(r'(?:SetAtlas|Atlas|ATLAS\w*)\s*\(?[^"\n]{0,40}?"([A-Za-z][\w\-]+)"')
    pat2 = re.compile(r'atlas\s*=\s*"([A-Za-z][\w\-]+)"')
    found = {}
    for dp, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in (".git", "_dev")]
        for f in files:
            if not f.endswith(".lua") or f == "Compat_AtlasData.lua":
                continue
            p = os.path.join(dp, f)
            for line in open(p, encoding="utf-8", errors="ignore"):
                if line.lstrip().startswith("--"):
                    continue
                for m in list(pat.finditer(line)) + list(pat2.finditer(line)):
                    n = m.group(1)
                    if n.lower() in idx:
                        found.setdefault(n, set()).add(os.path.relpath(p, ROOT).split(os.sep)[0])
    listed = {n.lower() for n in wanted()}
    widgets = open(os.path.join(ROOT, "EllesmereUI", "Compat", "Compat_Widgets.lua"), encoding="utf-8").read()
    for n in sorted(found, key=str.lower):
        if n.lower() in listed:
            st = "listed"
        elif '"%s"' % n in widgets:
            st = "mapped by hand"
        elif pick(idx[n.lower()], export, 10 ** 6):
            st = "AVAILABLE"
        else:
            st = "export: " + ", ".join(sorted({c[0] for c in idx[n.lower()]}))
        print("%-55s %-16s %s" % (n, ",".join(sorted(found[n])), st))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--export", default=os.path.join(os.path.expanduser("~"), "wow.export"))
    ap.add_argument("--max", type=int, default=512, help="largest edge before falling back to the 1x sheet")
    ap.add_argument("--scan", action="store_true")
    ap.add_argument("--fetch", action="store_true")
    a = ap.parse_args()
    if a.fetch:
        fetch()
        return 0
    if a.scan:
        scan(a.export)
        return 0
    return build(a.export, a.max)


if __name__ == "__main__":
    sys.exit(main())

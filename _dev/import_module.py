"""Import one retail module into the port and apply the mechanical port steps.

usage: python _dev/import_module.py FOLDER OPTIONS_REGEX
  FOLDER         the module folder, e.g. EllesmereUIResourceBars
  OPTIONS_REGEX  matches its options files in EllesmereUIOptions (paths and TOC
                 lines), e.g. "ResourceBars"

Steps (as PLAN steps 1-3 did for the modules imported first):
  1. FOLDER from the retail reference at the base commit (REV); the options
     files from tag base-10, and their EllesmereUIOptions.toc lines put back
     where base-10 had them.
  2. TOC: Interface 30300, no IconTexture/AllowLoadGameType, variant TOCs
     (_Camelot, _Vanilla, ...) deleted.
  3. Line 1 of every Lua file: the client gate plus the compat env.
  4. PNG -> uncompressed 32-bit TGA at power-of-two size (max 1024), code
     references .png -> .tga.
  5. fold.py (secret-value guards), fold.py (IS_FOREVER true), delcalls.py
     (no-op widget calls), SetColorTexture -> SetTexture.
  6. deploy_only.txt gains FOLDER; PORT_UNSHIPPED_ADDONS loses it.
Then lint. Everything else is the module's own port step.
"""
import io, os, re, subprocess, sys, tarfile, tempfile

RETAIL = r"C:\Users\timdi\Documents\GitHub\EllesmereUI"
REV = "bbf5f3d38"
HEADER = ("if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private "
          "compat env (EllesmereUI\\Compat\\Compat_Env.lua)")
NOOPS = ("SetSnapToPixelGrid,SetTexelSnappingBias,SetIgnoreParentScale,SetIgnoreParentAlpha,SetClipsChildren,"
         "SetFlattensRenderLayers,SetFixedFrameStrata,SetFixedFrameLevel,SetPassThroughButtons,SetNormalAtlas,"
         "SetPushedAtlas,SetHighlightAtlas,SetDisabledAtlas,SetCheckedAtlas,SetDrawSwipe,SetSwipeColor,"
         "SetSwipeTexture,SetDrawEdge,SetDrawBling,SetCountdownFont,SetEdgeTexture,SetBlingTexture,"
         "SetUseCircularEdge,SetCountdownAbbrevThreshold,SetEdgeScale,SetTexCoordRange,"
         "SetMinimumCountdownDuration,SetUseAuraDisplayTime,AddMaskTexture,RemoveMaskTexture,SetVertexOffset,"
         "SetPropagateMouseMotion,SetPropagateMouseClicks,SetFontObjectsToTry,SetTextScale")
HERE = os.path.dirname(os.path.abspath(__file__))


def git(*args, cwd=None, binary=False):
    r = subprocess.run(["git", *args], cwd=cwd, capture_output=True, check=True)
    return r.stdout if binary else r.stdout.decode("utf-8")


def write(path, text):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def read(path):
    with open(path, encoding="utf-8-sig") as f:
        return f.read().replace("\r\n", "\n")


def pow2(n):
    p = 1
    while p < n:
        p *= 2
    return min(p, 1024)


def convert_png(path):
    from PIL import Image
    out = path[:-4] + ".tga"
    if not os.path.exists(out):
        im = Image.open(path).convert("RGBA")
        w, h = pow2(im.width), pow2(im.height)
        if (w, h) != im.size:
            im = im.resize((w, h), Image.LANCZOS)
        tmp = out + ".tmp.tga"
        im.save(tmp, compression=None)
        subprocess.run(["perl", os.path.join(HERE, "tga_normalize.pl"), tmp, out], check=True)
        os.remove(tmp)
    os.remove(path)


def main():
    folder, opt_re = sys.argv[1], re.compile(sys.argv[2])
    # 1. module and options files
    data = git("archive", REV, folder, cwd=RETAIL, binary=True)
    with tarfile.open(fileobj=io.BytesIO(data)) as t:
        t.extractall(".")
    opts = [p for p in git("ls-tree", "-r", "--name-only", "base-10", "--", "EllesmereUIOptions").split("\n")
            if p and opt_re.search(p) and not p.endswith(".toc")]
    for p in opts:
        write(p, git("show", "base-10:" + p))
    toc_path = "EllesmereUIOptions/EllesmereUIOptions.toc"
    base_toc = git("show", "base-10:" + toc_path).replace("\r\n", "\n").split("\n")
    cur = read(toc_path).split("\n")
    for i, line in enumerate(base_toc):
        if line.strip() and not line.startswith("#") and opt_re.search(line) and line not in cur:
            j = i - 1
            while j >= 0 and base_toc[j] not in cur:
                j -= 1
            at = cur.index(base_toc[j]) + 1 if j >= 0 else len(cur)
            cur.insert(at, line)
    write(toc_path, "\n".join(cur))
    # 2. TOCs (a module with only a variant TOC keeps it as its main TOC; lines
    # loaded per client or locale ([AllowLoad...]) are dropped)
    tocs = [n for n in os.listdir(folder) if n.endswith(".toc")]
    if folder + ".toc" not in tocs and len(tocs) == 1:
        os.rename(os.path.join(folder, tocs[0]), os.path.join(folder, folder + ".toc"))
    for name in os.listdir(folder):
        if not name.endswith(".toc"):
            continue
        p = os.path.join(folder, name)
        if name != folder + ".toc":
            os.remove(p)
            continue
        lines = [l for l in read(p).split("\n")
                 if not re.match(r"## (IconTexture|AllowLoadGameType|AllowLoad)\b", l)
                 and "[AllowLoad" not in l]
        lines = ["## Interface: 30300" if l.startswith("## Interface:") else l for l in lines]
        write(p, "\n".join(lines))
    # 3, 4. Lua headers, textures
    luas = []
    for root, _, files in os.walk(folder):
        for n in files:
            p = os.path.join(root, n)
            if n.lower().endswith(".png"):
                convert_png(p)
            elif n.endswith(".lua"):
                luas.append(p)
    luas += [p for p in opts if p.endswith(".lua")]
    for p in luas:
        s = read(p)
        first, _, rest = s.partition("\n")
        if first.startswith("if EUI_CLIENT_BLOCKED then return end"):
            s = HEADER + "\n" + rest
        elif "setfenv(1, EUI_ENV)" not in first:
            s = HEADER + "\n" + s
        s = re.sub(r"(\.)png([\"'])", r"\1tga\2", s)
        s = s.replace(":SetColorTexture(", ":SetTexture(")
        write(p, s)
    # 5. folds and no-op calls
    py = sys.executable
    subprocess.run([py, os.path.join(HERE, "fold.py"), *luas])
    subprocess.run([py, os.path.join(HERE, "fold.py"), "--truefield=EllesmereUI.IS_FOREVER,EUI.IS_FOREVER",
                    "--truename=IS_FOREVER,FOREVER", *luas])
    subprocess.run([py, os.path.join(HERE, "delcalls.py"), NOOPS, *luas])
    # C_AddOns.* -> the native 3.3.5 calls (whole tree; idempotent)
    subprocess.run([py, os.path.join(HERE, "addons_native.py"), os.path.dirname(HERE)])
    # 6. deploy list, unshipped set
    dl = read(os.path.join(HERE, "deploy_only.txt"))
    if folder not in dl.split("\n"):
        write(os.path.join(HERE, "deploy_only.txt"), dl.rstrip("\n") + "\n" + folder + "\n")
    core = "EllesmereUI/EllesmereUI.lua"
    s = read(core)
    s2 = re.sub(r"(PORT_UNSHIPPED_ADDONS = \{[^}]*?)\b" + folder + r" = true,\s*", r"\1", s, flags=re.S)
    if s2 != s:
        write(core, s2)
    subprocess.run([py, os.path.join(HERE, "lint.py"), "."])


if __name__ == "__main__":
    main()

-- XML loader for the headless harness: FrameXML and addon .xml files.
-- Builds widgets from <Ui> documents: virtual templates, inherits, $parent
-- names, Size/Anchors, Layers (Texture/FontString), child Frames, button
-- parts, Scripts (inline bodies and function="Name"), Fonts, AnimationGroups,
-- Attributes, ScrollChild, <Script file=>/<Include file=>.
local H = ...
local S = H.state
local G = H.G

H.templates = {}

-- Minimal XML parser ------------------------------------------------------------
local ENT = { lt = "<", gt = ">", amp = "&", quot = "\"", apos = "'" }
local function unescape(s)
    return (s:gsub("&(#?x?)(%w+);", function(p, v)
        if p == "#" then return string.char(tonumber(v)) end
        if p == "#x" then return string.char(tonumber(v, 16)) end
        return ENT[v] or ("&" .. v .. ";")
    end))
end
local function parseXML(src, file)
    local root = { tag = "#root", attrs = {}, kids = {} }
    local stack = { root }
    local pos = 1
    src = src:gsub("^\239\187\191", "")
    while true do
        local a, b, close, tag, attrs, selfclose = src:find("<(/?)([%w_:%-]+)(.-)(/?)>", pos)
        local cm = src:find("<!%-%-", pos)
        local pi = src:find("<%?", pos)
        local cd = src:find("<!%[CDATA%[", pos)
        local first = a or math.huge
        for _, v in ipairs({ cm or math.huge, pi or math.huge, cd or math.huge }) do
            if v < first then first = v end
        end
        if first == math.huge then break end
        local text = src:sub(pos, first - 1)
        local top = stack[#stack]
        if text:find("%S") then top.text = (top.text or "") .. unescape(text) end
        if first == cm then
            local e = src:find("%-%->", cm + 4)
            pos = (e or #src) + 3
        elseif first == pi then
            local e = src:find("%?>", pi + 2)
            pos = (e or #src) + 2
        elseif first == cd then
            local e = src:find("%]%]>", cd + 9)
            top.text = (top.text or "") .. src:sub(cd + 9, (e or #src + 1) - 1)
            pos = (e or #src) + 3
        else
            -- attribute values may contain '>' only when quoted: re-scan carefully
            local p = a + 1 + #close + #tag
            local at = {}
            while true do
                local s1, e1, k, q = src:find("^%s*([%w_:%-]+)%s*=%s*([\"'])", p)
                if not s1 then break end
                local e2 = src:find(q, e1 + 1, true)
                at[k] = unescape(src:sub(e1 + 1, e2 - 1))
                p = e2 + 1
            end
            local s3, e3, sc = src:find("^%s*(/?)>", p)
            if not s3 then error(file .. ": malformed tag <" .. tag .. "> at byte " .. a) end
            selfclose = sc
            b = e3
            if close == "/" then
                if #stack > 1 then stack[#stack] = nil end
            else
                local node = { tag = H.canonTag(tag), attrs = at, kids = {}, file = file }
                top.kids[#top.kids + 1] = node
                if selfclose ~= "/" then stack[#stack + 1] = node end
            end
            pos = b + 1
        end
    end
    return root
end
H.parseXML = parseXML

local function kid(node, tag)
    for _, k in ipairs(node.kids) do if k.tag == tag then return k end end
end
local function bool(v) return v == "true" end

-- Widget tags -----------------------------------------------------------------------
local TAG_TYPE = {
    WorldFrame = "Frame", LootButton = "Button", TaxiRouteFrame = "Frame", UnitButton = "Button",
    Checkbutton = "CheckButton", ItemButton = "Button",
}
local function frameType(tag)
    if H.FRAME_TYPES[tag] then return tag end
    return TAG_TYPE[tag]
end
H.frameTypeOfTag = frameType

-- Script handlers ------------------------------------------------------------------------
local ARGS = {
    OnEvent = "self, event, ...", OnUpdate = "self, elapsed", OnClick = "self, button, down",
    PreClick = "self, button, down", PostClick = "self, button, down", OnDoubleClick = "self, button",
    OnValueChanged = "self, value", OnTextChanged = "self, userInput", OnEnter = "self, motion",
    OnLeave = "self, motion", OnMouseDown = "self, button", OnMouseUp = "self, button",
    OnMouseWheel = "self, delta", OnChar = "self, text", OnKeyDown = "self, key", OnKeyUp = "self, key",
    OnAttributeChanged = "self, name, value", OnSizeChanged = "self, w, h", OnDragStart = "self, button",
    OnReceiveDrag = "self", OnTooltipSetItem = "self", OnHyperlinkClick = "self, link, text, button",
    OnHyperlinkEnter = "self, link, text", OnHyperlinkLeave = "self, link, text", OnFinished = "self, requested",
    OnStop = "self, requested", OnLoop = "self, loopState", OnVerticalScroll = "self, offset",
    OnHorizontalScroll = "self, offset", OnScrollRangeChanged = "self, xrange, yrange",
    OnCursorChanged = "self, x, y, w, h",
}
local function compileHandler(node, script, owner)
    local fname = node.attrs["function"]
    if fname == "" then return false end   -- function="" removes an inherited handler
    if fname then
        local fn = G[fname]
        if type(fn) ~= "function" then
            H.report("xml", node.file .. ": " .. script .. " function \"" .. fname .. "\" is not defined", "")
            return nil
        end
        return fn
    end
    local body = node.text
    if not body or not body:find("%S") then return nil end
    local name = (S[owner] and S[owner].name or "?") .. ":" .. script
    local src = "return function(" .. (ARGS[script] or "self, ...") .. ") " .. body .. "\nend"
    local chunk, err = loadstring(src, "@" .. node.file .. ":" .. name)
    if not chunk then
        H.report("xml", err, "")
        return nil
    end
    setfenv(chunk, G)
    return chunk()
end

-- Geometry ------------------------------------------------------------------------------
local function dims(node)
    local abs = kid(node, "AbsDimension")
    if abs then return tonumber(abs.attrs.x), tonumber(abs.attrs.y) end
    return tonumber(node.attrs.x), tonumber(node.attrs.y)
end
local function resolveName(name, w)
    if not name then return nil end
    local p = S[w] and S[w].parent
    return (name:gsub("%$[Pp]arent", p and S[p].name or ""))
end
local function applyGeometry(w, node)
    local size = kid(node, "Size")
    if size then
        local x, y = dims(size)
        if x and w.SetWidth then w:SetWidth(x) end
        if y and w.SetHeight then w:SetHeight(y) end
    end
    local anchors = kid(node, "Anchors")
    if anchors and w.SetPoint then
        for _, a in ipairs(anchors.kids) do
            if a.tag == "Anchor" then
                local rel = a.attrs.relativeTo
                local relObj
                if rel then
                    rel = resolveName(rel, w)
                    relObj = G[rel]
                    if not relObj then
                        -- client logs this and anchors to the parent
                        H.report("xml", a.file .. ": " .. tostring(S[w].name) .. " anchor relativeTo \"" .. rel .. "\" not found", "")
                    end
                end
                local x, y
                local off = kid(a, "Offset")
                if off then x, y = dims(off) end
                x = tonumber(a.attrs.x) or x or 0
                y = tonumber(a.attrs.y) or y or 0
                w:SetPoint(a.attrs.point or "CENTER", relObj or S[w].parent, a.attrs.relativePoint or a.attrs.point or "CENTER", x, y)
            end
        end
    end
    if bool(node.attrs.setAllPoints) and w.SetAllPoints then w:SetAllPoints() end
end

local function color(node)
    local c = kid(node, "Color")
    if c then return tonumber(c.attrs.r) or 0, tonumber(c.attrs.g) or 0, tonumber(c.attrs.b) or 0, tonumber(c.attrs.a) or 1 end
end

-- Builders -------------------------------------------------------------------------------
local build   -- forward

local function setParentKey(w, node, parent)
    local k = node.attrs.parentKey
    if k and parent then rawset(parent, k, w) end
end

local function applyFontAttrs(w, node)
    local inh = node.attrs.inherits or node.attrs.font
    if inh and w.SetFontObject and G[inh] and type(G[inh]) == "table" then w:SetFontObject(G[inh]) end
    if node.attrs.font and w.SetFont and not G[node.attrs.font] then
        local h = kid(node, "FontHeight")
        local v = h and kid(h, "AbsValue")
        w:SetFont(node.attrs.font, v and tonumber(v.attrs.val) or 12, node.attrs.outline == "THICK" and "THICKOUTLINE" or node.attrs.outline == "NORMAL" and "OUTLINE" or "")
    end
    if node.attrs.text and w.SetText then
        local t = node.attrs.text
        w:SetText(type(G[t]) == "string" and G[t] or t)
    end
    if node.attrs.justifyH and w.SetJustifyH then w:SetJustifyH(node.attrs.justifyH) end
    if node.attrs.justifyV and w.SetJustifyV then w:SetJustifyV(node.attrs.justifyV) end
    local r, g, b, a = color(node)
    if r and w.SetTextColor then w:SetTextColor(r, g, b, a) end
end

local function buildRegion(node, parent, layer, kind)
    local name = node.attrs.name and resolveName(node.attrs.name, parent) or nil
    if name and parent and S[parent] then name = node.attrs.name:gsub("%$[Pp]arent", S[parent].name or "") end
    local w = H.newWidget(kind, name, parent)
    S[w].layer = layer or node.attrs.layer
    setParentKey(w, node, parent)
    build(w, node)
    return w
end

local PART = {
    NormalTexture = "SetNormalTexture", PushedTexture = "SetPushedTexture",
    HighlightTexture = "SetHighlightTexture", DisabledTexture = "SetDisabledTexture",
    CheckedTexture = "SetCheckedTexture", DisabledCheckedTexture = "SetDisabledCheckedTexture",
    ThumbTexture = "SetThumbTexture", BarTexture = "SetStatusBarTexture",
}
local FONTPART = { NormalFont = "SetNormalFontObject", HighlightFont = "SetHighlightFontObject", DisabledFont = "SetDisabledFontObject" }

-- The client matches element names case-insensitively (SStrCmpI): FrameXML's FriendsMicroButton
-- has a <Fontstring>. Known names come back in the spelling this loader compares against.
local CANON
function H.canonTag(tag)
    if not CANON then
        CANON = {}
        for _, n in ipairs({ "AbsDimension", "AbsValue", "Anchor", "Anchors", "AnimationGroup", "Animations",
            "Attributes", "Attribute", "ButtonText", "Color", "Font", "FontHeight", "FontString", "Frames", "HitRectInsets",
            "Include", "Layer", "Layers", "Offset", "Script", "Scripts", "ScrollChild", "Size", "TexCoords", "Texture",
            "Ui", "Shadow", "Gradient", "MinColor", "MaxColor", "RelDimension", "Inset", "BackgroundInsets",
            "EdgeSize", "TileSize", "Backdrop", "KeyValues", "KeyValue" }) do CANON[n:lower()] = n end
        for t in pairs(H.FRAME_TYPES) do CANON[t:lower()] = t end
        for t in pairs(TAG_TYPE) do if not CANON[t:lower()] then CANON[t:lower()] = t end end
        for t in pairs(PART) do CANON[t:lower()] = t end
        for t in pairs(FONTPART) do CANON[t:lower()] = t end
        for t in pairs(ARGS) do CANON[t:lower()] = t end
    end
    return CANON[tag:lower()] or tag
end

function H.buildFrame(node, parent, typeOverride)
    local t = typeOverride or frameType(node.tag)
    local name = node.attrs.name
    if name and parent and S[parent] then name = name:gsub("%$[Pp]arent", S[parent].name or "") end
    if node.attrs.parent and not parent then parent = G[node.attrs.parent] end
    local w = H.newWidget(t, name, parent)
    setParentKey(w, node, parent)
    build(w, node)
    H.fire(w, "OnLoad")
    return w
end

local function buildAnimGroup(node, parent)
    local g = parent:CreateAnimationGroup(node.attrs.name and node.attrs.name:gsub("%$[Pp]arent", S[parent].name or ""))
    setParentKey(g, node, parent)
    for _, a in ipairs(node.kids) do
        if a.tag == "Scripts" then
            build(g, { tag = "AnimationGroup", attrs = {}, kids = { a }, file = node.file })
        elseif H.metatables[a.tag] and a.tag ~= "AnimationGroup" then
            local an = g:CreateAnimation(a.tag, a.attrs.name)
            setParentKey(an, a, g)
            if a.attrs.duration then an:SetDuration(tonumber(a.attrs.duration)) end
            for k, v in pairs(a.attrs) do
                local m = "Set" .. k:sub(1, 1):upper() .. k:sub(2)
                if k ~= "name" and k ~= "duration" and k ~= "parentKey" and an[m] then pcall(an[m], an, tonumber(v) or v) end
            end
            build(an, { tag = a.tag, attrs = {}, kids = a.kids, file = a.file })
        end
    end
    if node.attrs.looping and g.SetLooping then g:SetLooping(node.attrs.looping) end
    return g
end

-- build(w, node): apply a node (and its inherits) to an existing widget.
function build(w, node, isTemplate)
    local inh = node.attrs.inherits
    if inh then
        local st = S[w]
        if st.type == "FontString" then
            if type(G[inh]) == "table" then st.fontObject = G[inh] end
        else
            for tname in inh:gmatch("[^,%s]+") do
                local def = H.templates[tname]
                if def then build(w, def, true)
                elseif type(G[tname]) == "table" and S[G[tname]] and S[G[tname]].type == "Font" then
                    S[w].fontObject = G[tname]
                else
                    H.report("xml", node.file .. ": unknown template \"" .. tname .. "\" for " .. tostring(S[w].name), "")
                end
            end
        end
    end
    local at = node.attrs
    if at.hidden and w.Hide then if bool(at.hidden) then w:Hide() else w:Show() end end
    if at.id and w.SetID then w:SetID(tonumber(at.id)) end
    if at.alpha and w.SetAlpha then w:SetAlpha(tonumber(at.alpha)) end
    if at.frameStrata and w.SetFrameStrata then w:SetFrameStrata(at.frameStrata) end
    if at.frameLevel and w.SetFrameLevel then w:SetFrameLevel(tonumber(at.frameLevel)) end
    if at.toplevel and w.SetToplevel then w:SetToplevel(bool(at.toplevel)) end
    if at.movable and w.SetMovable then w:SetMovable(bool(at.movable)) end
    if at.enableMouse and w.EnableMouse then w:EnableMouse(bool(at.enableMouse)) end
    if at.file and w.SetTexture then w:SetTexture(at.file) end
    local st = S[w]
    if at.protected and bool(at.protected) then st.protected = true end  -- e.g. SecureFrameTemplate
    if st.type == "FontString" or st.type == "Font" or st.type == "EditBox" or st.type == "Button" then applyFontAttrs(w, node) end
    if st.type == "Texture" then
        local r, g, b, a = color(node)
        if r then w:SetTexture(r, g, b, a) end
    end
    applyGeometry(w, node)

    for _, k in ipairs(node.kids) do
        local tag = k.tag
        if tag == "Layers" then
            for _, layer in ipairs(k.kids) do
                for _, r in ipairs(layer.kids) do
                    if r.tag == "Texture" or r.tag == "FontString" then
                        buildRegion(r, w, layer.attrs.level or "ARTWORK", r.tag)
                    end
                end
            end
        elseif tag == "Frames" then
            for _, f in ipairs(k.kids) do
                if frameType(f.tag) then H.buildFrame(f, w)
                else H.report("xml", f.file .. ": unknown frame tag <" .. f.tag .. ">", "") end
            end
        elseif tag == "Scripts" then
            for _, sc in ipairs(k.kids) do
                if not st.scripts[sc.tag:lower()] then
                    H.report("xml", sc.file .. ": " .. tostring(st.name) .. " doesn't have a \"" .. sc.tag .. "\" script", "")
                else
                    local fn = compileHandler(sc, sc.tag, w)
                    if fn == false then st.handlers[st.scripts[sc.tag:lower()]] = nil
                    elseif fn then st.handlers[st.scripts[sc.tag:lower()]] = fn end
                    if sc.tag == "OnUpdate" and fn then H.trackUpdate(w, true) end
                end
            end
        elseif PART[tag] then
            if w[PART[tag]] then
                local tex
                if tag == "BarTexture" then
                    w:SetStatusBarTexture(k.attrs.file)
                    tex = w:GetStatusBarTexture()
                else
                    tex = buildRegion(k, w, "ARTWORK", "Texture")
                    w[PART[tag]](w, tex)
                end
            end
        elseif FONTPART[tag] then
            local fo = G[k.attrs.style or k.attrs.inherits or ""]
            if fo and w[FONTPART[tag]] then w[FONTPART[tag]](w, fo) end
        elseif tag == "ButtonText" then
            local fs = buildRegion(k, w, "OVERLAY", "FontString")
            if w.SetFontString then w:SetFontString(fs) end
        elseif tag == "FontString" and st.type == "EditBox" then
            applyFontAttrs(w, k)
        elseif tag == "Animations" then
            for _, g in ipairs(k.kids) do
                if g.tag == "AnimationGroup" then buildAnimGroup(g, w) end
            end
        elseif tag == "Attributes" then
            for _, a in ipairs(k.kids) do
                local v = a.attrs.value
                if a.attrs.type == "number" then v = tonumber(v)
                elseif a.attrs.type == "boolean" then v = bool(v)
                elseif a.attrs.type == "nil" then v = nil end
                st.attrs[a.attrs.name] = v
            end
        elseif tag == "ScrollChild" then
            for _, f in ipairs(k.kids) do
                if frameType(f.tag) then
                    local c = H.buildFrame(f, w)
                    if w.SetScrollChild then w:SetScrollChild(c) end
                end
            end
        elseif tag == "Backdrop" and w.SetBackdrop then
            -- CSimpleFrame backdrop from XML (files only; sizes and insets are not drawn here)
            w:SetBackdrop({ bgFile = k.attrs.bgFile, edgeFile = k.attrs.edgeFile, tile = k.attrs.tile == "true" })
        elseif tag == "HitRectInsets" and w.SetHitRectInsets then
            w:SetHitRectInsets(tonumber(k.attrs.left) or 0, tonumber(k.attrs.right) or 0, tonumber(k.attrs.top) or 0, tonumber(k.attrs.bottom) or 0)
        elseif tag == "TexCoords" and w.SetTexCoord then
            w:SetTexCoord(tonumber(k.attrs.left) or 0, tonumber(k.attrs.right) or 1, tonumber(k.attrs.top) or 0, tonumber(k.attrs.bottom) or 1)
        end
    end
end
H.buildFromXML = function(def, w, isTemplate) return build(w, def, isTemplate) end

local function buildFont(node)
    local name = node.attrs.name
    local f = (name and G[name] and S[G[name]]) and G[name] or H.newWidget("Font", name)
    if node.attrs.inherits and G[node.attrs.inherits] and f.CopyFontObject then f:CopyFontObject(G[node.attrs.inherits]) end
    if node.attrs.font then
        local h = kid(node, "FontHeight")
        local v = h and kid(h, "AbsValue")
        local flags = node.attrs.outline == "THICK" and "THICKOUTLINE" or node.attrs.outline == "NORMAL" and "OUTLINE" or ""
        if bool(node.attrs.monochrome) then flags = (flags == "" and "" or flags .. ",") .. "MONOCHROME" end
        f:SetFont(node.attrs.font, v and tonumber(v.attrs.val) or 12, flags)
    end
    local r, g, b, a = color(node)
    if r then f:SetTextColor(r, g, b, a) end
    if node.attrs.justifyH then f:SetJustifyH(node.attrs.justifyH) end
    return f
end

-- Documents -------------------------------------------------------------------------------
-- ctx = { dir = "Interface\\AddOns\\X\\", addon = name, ns = table, kind = "addon"|"framexml" }
function H.loadXML(path, ctx)
    local src = H.readFile(path)
    if not src then
        H.report("load", "Couldn't open " .. path, "", ctx)
        return
    end
    H.fileOrigin[H.gamePath(path)] = { origin = ctx and ctx.kind or "harness", addon = ctx and ctx.addon }
    local ok, doc = pcall(parseXML, src, H.gamePath(path))
    if not ok then H.report("xml", doc, "", ctx); return end
    local dir = path:match("^(.*[/\\])") or ""
    local ui = kid(doc, "Ui") or doc
    for _, node in ipairs(ui.kids) do
        local tag = node.tag
        if tag == "Script" then
            if node.attrs.file then H.loadFile(dir .. node.attrs.file:gsub("\\", "/"), ctx)
            elseif node.text then H.runLua(node.text, "@" .. H.gamePath(path), ctx) end
        elseif tag == "Include" then
            H.loadFile(dir .. node.attrs.file:gsub("\\", "/"), ctx)
        elseif tag == "Font" then
            buildFont(node)
        elseif bool(node.attrs.virtual) then
            if node.attrs.name then H.templates[node.attrs.name] = node end
        elseif frameType(tag) then
            H.call(H.buildFrame, node, nil)
        elseif tag == "Texture" or tag == "FontString" then
            H.call(buildRegion, node, nil, node.attrs.layer, tag)
        else
            H.report("xml", H.gamePath(path) .. ": unknown top-level tag <" .. tag .. ">", "", ctx)
        end
    end
end

-- Widget model for the headless 3.3.5a harness.
-- Every widget type gets ONE shared metatable whose __index is a method table
-- holding exactly the methods the 12340 client registers for it (from
-- api335.json). A method the client lacks is simply absent, so calling it
-- fails the same way it does in game. Methods without a hand-written body
-- below get a generic one: Set*/Enable*/... store their arguments, the
-- matching Get*/Is* returns them (or a neutral default).
local H = ...
local API = H.api

-- widget -> private state. Like the client, a widget's identity is its [0]
-- userdata: a "surrogate" table sharing [0] and the metatable (FrameXML's
-- RestrictedFrames builds these for frame handles) reaches the same state.
local BY_UD = setmetatable({}, { __mode = "kv" })  -- [0] userdata -> widget
local S = setmetatable({}, { __mode = "k", __index = function(t, k)
    local ud = type(k) == "table" and rawget(k, 0)
    local w = ud and BY_UD[ud]
    return w and w ~= k and rawget(t, w) or nil
end })
H.state = S
local MT = {}          -- type -> metatable
H.metatables = MT
local CLASS_OF = API.types

local function methodsOf(class, out, seen)
    out = out or {}; seen = seen or {}
    if seen[class] or not API.classes[class] then return out end
    seen[class] = true
    for _, m in ipairs(API.classes[class].methods) do out[m] = true end
    for _, p in ipairs(API.classes[class].parents) do methodsOf(p, out, seen) end
    return out
end
local function scriptsOf(class, out, seen)
    out = out or {}; seen = seen or {}
    if seen[class] or not API.classes[class] then return out end
    seen[class] = true
    for _, m in ipairs(API.classes[class].scripts) do out[m:lower()] = m end
    for _, p in ipairs(API.classes[class].parents) do scriptsOf(p, out, seen) end
    return out
end

-- Type families --------------------------------------------------------------
local FRAME_TYPES, REGION_TYPES, ANIM_TYPES = {}, { Texture = true, FontString = true }, {
    Animation = true, Alpha = true, Translation = true, Scale = true, Rotation = true, Path = true,
}
for t in pairs(CLASS_OF) do
    if not REGION_TYPES[t] and not ANIM_TYPES[t] and t ~= "Font" and t ~= "AnimationGroup" and t ~= "ControlPoint" then
        FRAME_TYPES[t] = true
    end
end
H.FRAME_TYPES = FRAME_TYPES
local IS_A = {   -- IsObjectType ancestry
    Button = { Frame = true }, CheckButton = { Button = true, Frame = true },
    Texture = { Region = true }, FontString = { Region = true, FontInstance = true },
    Font = { FontInstance = true }, PlayerModel = { Model = true, Frame = true },
    DressUpModel = { PlayerModel = true, Model = true, Frame = true },
    TabardModel = { PlayerModel = true, Model = true, Frame = true },
}
for t in pairs(FRAME_TYPES) do IS_A[t] = IS_A[t] or { Frame = true }; IS_A[t].Region = true end
for t in pairs(ANIM_TYPES) do IS_A[t] = IS_A[t] or {}; IS_A[t].Animation = true end

-- Defaults for generic getters --------------------------------------------------
local GET_DEFAULT = {
    GetWidth = 0, GetHeight = 0, GetAlpha = 1, GetScale = 1, GetEffectiveScale = 1,
    GetEffectiveAlpha = 1, GetFrameStrata = "MEDIUM", GetDrawLayer = "ARTWORK",
    GetLeft = 0, GetRight = 0, GetTop = 0, GetBottom = 0, GetCenter = 0,
    GetNumPoints = 0, GetID = 0, GetMinMaxValues = 0, GetValue = 0, GetValueStep = 0,
    GetStringWidth = 0, GetStringHeight = 12, GetTextWidth = 0, GetTextHeight = 12,
    GetDuration = 0, GetProgress = 0, GetElapsed = 0, GetStartDelay = 0, GetEndDelay = 0,
    GetMaxLetters = 0, GetNumLetters = 0, GetCursorPosition = 0, GetHitRectInsets = 0,
    GetVerticalScroll = 0, GetHorizontalScroll = 0, GetVerticalScrollRange = 0,
    GetHorizontalScrollRange = 0, GetSpacing = 0, GetJustifyH = "CENTER", GetJustifyV = "MIDDLE",
    GetOrientation = "HORIZONTAL", GetButtonState = "NORMAL", GetBlendMode = "BLEND",
    NumLines = 0, GetNumRegions = 0, GetNumChildren = 0, GetMaxLines = 0, GetFadeDuration = 0,
    GetTimeVisible = 0, GetNumMessages = 0, GetCurrentScroll = 0, GetMaxResize = 0,
    GetMinResize = 0, GetZoom = 0, GetZoomLevels = 5, GetDepth = 0, GetFacing = 0,
    GetModelScale = 1, GetLoopState = "NONE", GetMaxFramerate = 0, GetPingPosition = 0,
    GetTextColor = 1, GetShadowColor = 0, GetVertexColor = 1, GetShadowOffset = 0,
    GetTexCoord = 0, GetFont = nil, IsEnabled = 1, IsMouseEnabled = nil,
}

local function stash(self, key, ...)
    local st = S[self]
    st.kv[key] = { n = select("#", ...), ... }
end
local function unstash(self, key)
    local v = S[self].kv[key]
    if v then return unpack(v, 1, v.n) end
    return GET_DEFAULT[key]
end

local function genericMethod(name)
    local set = name:match("^Set(.+)") or name:match("^Enable(.+)")
    if set then
        return function(self, ...) stash(self, "Get" .. set, ...); stash(self, "Is" .. set, ...) end
    end
    if name:match("^Get") or name:match("^Is") or name:match("^Can") or name:match("^Has") then
        return function(self) return unstash(self, name) end
    end
    return function() end
end

-- Hand-written behavior ----------------------------------------------------------
local M = {}   -- name -> function shared by every type that has the method

local function nameOf(self) return S[self].name end
local function display(self) return S[self].name or "<unnamed>" end

function M.GetName(self) return S[self].name end
function M.GetObjectType(self) return S[self].type end
function M.IsObjectType(self, t)
    local own = S[self].type
    return (t == own or (IS_A[own] and IS_A[own][t])) and 1 or nil
end
function M.GetParent(self) return S[self].parent end
function M.IsForbidden() return nil end
-- isProtected, isExplicit: explicit = built from a protected="true" template
-- (SecureFrameTemplate and everything inheriting it).
function M.IsProtected(self)
    local st = S[self]
    if st and st.protected then return 1, 1 end
    return nil, nil
end

-- visibility
local function visible(self)
    local st = S[self]
    while st do
        if not st.shown then return false end
        local p = st.parent
        if not p then return true end
        st = S[p]
    end
    return true
end
H.visible = visible
-- OnShow/OnHide fire once per real visibility change of each frame. A handler
-- that shows or hides a child itself has already fired that child's script, so
-- the cascade compares every frame with the state it last fired (st.firedVis),
-- not with the parent's old visibility (the client never fires a second OnShow).
local function fireShowHide(self, was)
    local st = S[self]
    local now = visible(self)
    local last = st.firedVis
    if last == nil then last = was end
    if now == last then return end
    st.firedVis = now
    H.fire(self, now and "OnShow" or "OnHide")
    for _, c in ipairs(st.children) do
        if S[c].shown then fireShowHide(c, was) end
    end
end
function M.Show(self)
    local st = S[self]
    if st.shown then return end
    local was = visible(self)
    st.shown = true
    fireShowHide(self, was)
end
function M.Hide(self)
    local st = S[self]
    if not st.shown then return end
    local was = visible(self)
    st.shown = false
    fireShowHide(self, was)
end
function M.IsShown(self) return S[self].shown and 1 or nil end
function M.IsVisible(self) return visible(self) and 1 or nil end

-- geometry
function M.SetWidth(self, w) S[self].w = tonumber(w) or 0 end
function M.SetHeight(self, h) S[self].h = tonumber(h) or 0 end
function M.SetSize(self, w, h) S[self].w = tonumber(w) or 0; S[self].h = tonumber(h) or 0 end
function M.GetWidth(self) return S[self].w or 0 end
function M.GetHeight(self) return S[self].h or 0 end
function M.GetSize(self) return S[self].w or 0, S[self].h or 0 end
function M.SetPoint(self, point, rel, relPoint, x, y)
    if type(point) ~= "string" then error("Usage: " .. display(self) .. ":SetPoint(\"point\" [, region or nil] [, \"relativePoint\"] [, offsetX, offsetY])", 2) end
    if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
    if type(rel) == "string" then rel = H.G[rel] end
    if type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
    local pts = S[self].points
    for i = #pts, 1, -1 do if pts[i][1] == point then table.remove(pts, i) end end
    pts[#pts + 1] = { point, rel or S[self].parent, relPoint or point, x or 0, y or 0 }
end
function M.SetAllPoints(self, rel)
    S[self].points = { { "TOPLEFT", rel or S[self].parent, "TOPLEFT", 0, 0 },
                       { "BOTTOMRIGHT", rel or S[self].parent, "BOTTOMRIGHT", 0, 0 } }
end
function M.ClearAllPoints(self) S[self].points = {} end
function M.GetNumPoints(self) return #S[self].points end
function M.GetPoint(self, i)
    local p = S[self].points[i or 1]
    if p then return p[1], p[2], p[3], p[4], p[5] end
end
local function edge(self, k)
    return function(s)
        local st = S[s]
        if #st.points == 0 and st.type ~= "Frame" and not st.isUIParent then return nil end
        return k(st, s)
    end
end
-- Anchor resolution, like the client's layout: left, right, top, bottom in the
-- region's own scale, from its points (relative region's edges converted by
-- the effective scale ratio, plus offsets) and its size. nil when a point's
-- relative region cannot be placed. UIParent spans 0..w, 0..h.
local function resolve(self, depth)
    local st = S[self]
    if not st then return nil end
    if st.isUIParent then return 0, st.w or 0, st.h or 0, 0 end
    if depth > 40 or #st.points == 0 then return nil end
    local eff = M.GetEffectiveScale(self)
    local xl, xr, xc, yt, yb, yc
    for _, p in ipairs(st.points) do
        local point, rel, relPoint, ox, oy = p[1], p[2], p[3], p[4] or 0, p[5] or 0
        if rel == nil then rel = H.G.UIParent end
        local rl, rr, rt, rb = resolve(rel, depth + 1)
        if not rl then return nil end
        local k = M.GetEffectiveScale(rel) / eff
        local rx = relPoint:find("LEFT") and rl or relPoint:find("RIGHT") and rr or (rl + rr) / 2
        local ry = relPoint:find("TOP") and rt or relPoint:find("BOTTOM") and rb or (rt + rb) / 2
        rx, ry = rx * k + ox, ry * k + oy
        if point:find("LEFT") then xl = rx elseif point:find("RIGHT") then xr = rx else xc = rx end
        if point:find("TOP") then yt = ry elseif point:find("BOTTOM") then yb = ry else yc = ry end
    end
    local w, h = st.w or 0, st.h or 0
    local l, r, t, b
    if xl and xr then l, r = xl, xr
    elseif xl then l, r = xl, xl + w
    elseif xr then l, r = xr - w, xr
    elseif xc then l, r = xc - w / 2, xc + w / 2 end
    if yt and yb then t, b = yt, yb
    elseif yt then t, b = yt, yt - h
    elseif yb then t, b = yb + h, yb
    elseif yc then t, b = yc + h / 2, yc - h / 2 end
    if not (l and t) then return nil end
    return l, r, t, b
end
H.resolveRect = resolve
local function placed(self)
    local l, r, t, b = resolve(self, 0)
    if l then return l, r, t, b end
    local st = S[self]
    return 0, st.w or 0, st.h or 0, 0
end
M.GetLeft = edge(nil, function(_, s) return (placed(s)) end)
M.GetBottom = edge(nil, function(_, s) return (select(4, placed(s))) end)
M.GetRight = edge(nil, function(_, s) return (select(2, placed(s))) end)
M.GetTop = edge(nil, function(_, s) return (select(3, placed(s))) end)
function M.GetCenter(self) local l, r, t, b = placed(self); return (l + r) / 2, (t + b) / 2 end
function M.GetRect(self) local l, r, t, b = placed(self); return l, b, r - l, t - b end
function M.SetScale(self, s) S[self].scale = s end
function M.GetScale(self) return S[self].scale or 1 end
function M.GetEffectiveScale(self)
    local s, st = 1, S[self]
    while st do s = s * (st.scale or 1); st = st.parent and S[st.parent] end
    return s
end
function M.SetAlpha(self, a) S[self].alpha = a end
function M.GetAlpha(self) return S[self].alpha or 1 end
function M.SetParent(self, p)
    if type(p) == "string" then p = H.G[p] end
    local st = S[self]
    if st.parent then
        local list = S[st.parent][st.region and "regions" or "children"]
        for i = #list, 1, -1 do if list[i] == self then table.remove(list, i) end end
    end
    st.parent = p
    if p then local ps = S[p]; local list = ps[st.region and "regions" or "children"]; list[#list + 1] = self end
end
function M.GetChildren(self) return unpack(S[self].children) end
function M.GetNumChildren(self) return #S[self].children end
-- Textures and font strings only: animation groups sit in the same list here
-- (they move with SetParent like regions), but the client never lists them.
local function DrawnRegions(self)
    local out = {}
    for _, r in ipairs(S[self].regions) do
        if REGION_TYPES[S[r].type] then out[#out + 1] = r end
    end
    return out
end
function M.GetRegions(self) return unpack(DrawnRegions(self)) end
function M.GetNumRegions(self) return #DrawnRegions(self) end
function M.SetFrameLevel(self, l) S[self].level = l end
function M.GetFrameLevel(self)
    local st = S[self]
    if st.level then return st.level end
    return st.parent and (M.GetFrameLevel(st.parent) + 1) or 0
end
-- CSimpleFrame::SetFrameStrata sets every child frame too; a frame without
-- its own strata takes its parent's (CSimpleFrame::SetParent copies it).
function M.SetFrameStrata(self, s)
    local st = S[self]
    st.strata = s
    for _, c in ipairs(st.children) do M.SetFrameStrata(c, s) end
end
function M.GetFrameStrata(self)
    local st = S[self]
    if st.strata then return st.strata end
    return st.parent and M.GetFrameStrata(st.parent) or "MEDIUM"
end
function M.SetID(self, id) S[self].id = id end
function M.GetID(self) return S[self].id or 0 end
function M.IsMouseOver() return nil end

-- scripts
local function checkScript(self, script, method)
    local st = S[self]
    local canon = st.scripts[tostring(script):lower()]
    if not canon then
        error(display(self) .. " doesn't have a \"" .. tostring(script) .. "\" script", 3)
    end
    return canon
end
function M.SetScript(self, script, fn)
    local canon = checkScript(self, script)
    if fn ~= nil and type(fn) ~= "function" then error("Usage: " .. display(self) .. ":SetScript(\"type\", function)", 2) end
    S[self].handlers[canon] = fn
    if canon == "OnUpdate" then H.trackUpdate(self, fn ~= nil) end
end
function M.GetScript(self, script)
    return S[self].handlers[checkScript(self, script)]
end
function M.HookScript(self, script, fn)
    local canon = checkScript(self, script)
    local old = S[self].handlers[canon]
    if old then
        S[self].handlers[canon] = function(...) old(...); return fn(...) end
    else
        S[self].handlers[canon] = fn
    end
    if canon == "OnUpdate" then H.trackUpdate(self, true) end
end
function M.HasScript(self, script)
    return S[self].scripts[tostring(script):lower()] and 1 or nil
end

-- events
function M.RegisterEvent(self, ev)
    if type(ev) ~= "string" then error("Usage: " .. display(self) .. ":RegisterEvent(\"event\")", 2) end
    if not H.KNOWN_EVENTS[ev] then
        -- the client ignores unknown events silently (CSimpleFrame::RegisterScriptEvent)
        H.warn("event " .. ev .. " is not in the client's event list (ignored); registered by " .. display(self), H.stack(3))
        return
    end
    H.events[ev] = H.events[ev] or {}
    H.events[ev][self] = true
end
function M.UnregisterEvent(self, ev) if H.events[ev] then H.events[ev][self] = nil end end
function M.UnregisterAllEvents(self) for _, set in pairs(H.events) do set[self] = nil end end
function M.IsEventRegistered(self, ev) return H.events[ev] and H.events[ev][self] and 1 or nil end
function M.RegisterAllEvents() end

-- children
local function createRegion(self, kind, name, layer, inherits)
    local r = H.newWidget(kind, name, self)
    S[r].layer = layer
    if inherits and kind == "FontString" then
        local fo = H.G[inherits]
        if type(fo) == "table" and S[fo] then S[r].fontObject = fo end
    elseif inherits then
        H.applyTemplate(r, inherits)
    end
    return r
end
function M.CreateTexture(self, name, layer, inherits) return createRegion(self, "Texture", name, layer, inherits) end
function M.CreateFontString(self, name, layer, inherits) return createRegion(self, "FontString", name, layer, inherits) end
function M.CreateTitleRegion(self) return createRegion(self, "Texture") end
function M.CreateAnimationGroup(self, name, inherits)
    H.checkTemplates((self:GetName() or "<unnamed>") .. ":CreateAnimationGroup", inherits)
    local g = H.newWidget("AnimationGroup", name, self)
    S[g].anims = {}
    local st = S[self]
    st.animGroups = st.animGroups or {}
    st.animGroups[#st.animGroups + 1] = g
    if inherits then H.applyTemplate(g, inherits) end
    return g
end
function M.GetAnimationGroups(self) return unpack(S[self].animGroups or {}) end
function M.CreateAnimation(self, kind, name)
    kind = kind or "Animation"
    if not ANIM_TYPES[kind] then error("CreateAnimation: unknown animation type " .. tostring(kind), 2) end
    local a = H.newWidget(kind, name, self)
    local list = S[self].anims
    list[#list + 1] = a
    return a
end
function M.GetAnimations(self) return unpack(S[self].anims or {}) end
-- Path:CreateControlPoint(name, inherits) (CSimplePathAnim_Scripts.cpp)
function M.CreateControlPoint(self, name, inherits)
    local cp = H.newWidget("ControlPoint", type(name) == "string" and name or nil, self)
    local st = S[self]
    st.points = st.points or {}
    st.points[#st.points + 1] = cp
    if type(inherits) == "string" then H.applyTemplate(cp, inherits) end
    return cp
end
function M.GetControlPoints(self) return unpack(S[self].points or {}) end
-- CScriptRegion animated alpha (CSimpleFrame::AnimActivated / AnimDeactivated):
-- a group with an Alpha animation saves its region's alpha as it starts (after
-- the animations' OnPlay, before the group's) and writes it back when the last
-- such group ends (after OnFinished / OnStop). SetAlpha meanwhile does not
-- change the saved value.
local function HasAlphaAnim(g)
    for _, a in ipairs(S[g].anims or {}) do
        if S[a].type == "Alpha" then return true end
    end
    return false
end
function H.animAlphaBegin(g)
    if not HasAlphaAnim(g) then return end
    local r = M.GetRegionParent and S[g].parent
    local rs = r and S[r]
    if not rs then return end
    rs.alphaGroups = rs.alphaGroups or {}
    if not next(rs.alphaGroups) then rs.animSavedAlpha = rs.alpha or 1 end
    rs.alphaGroups[g] = true
end
function H.animAlphaEnd(g)
    local r = S[g].parent
    local rs = r and S[r]
    if not (rs and rs.alphaGroups and rs.alphaGroups[g]) then return end
    rs.alphaGroups[g] = nil
    if not next(rs.alphaGroups) and rs.animSavedAlpha ~= nil then
        rs.alpha = rs.animSavedAlpha
        rs.animSavedAlpha = nil
    end
end
function M.Play(self)
    local st = S[self]
    -- Play inside the group's own end (OnFinished, flag 0x10): the engine resets
    -- the group and plays it again, without saving the alpha anew (notify = false).
    local revive = st.finishing
    if revive then st.finishing = false; st.playing = false end
    for _, a in ipairs(st.anims or {}) do S[a].done = nil; S[a].active = true end
    local wasPlaying = st.playing
    st.playEnd = H.now + 0.01
    for _, a in ipairs(st.anims or {}) do st.playEnd = math.max(st.playEnd, H.now + (S[a].kv.GetDuration and S[a].kv.GetDuration[1] or 0)) end
    st.loopLen = st.playEnd - H.now   -- one pass, for SetLooping("REPEAT"/"BOUNCE")
    -- CSimpleAnimGroup::Play plays each animation (its OnPlay) before the group's OnPlay.
    if not wasPlaying then for _, a in ipairs(st.anims or {}) do H.fire(a, "OnPlay") end end
    if not wasPlaying and not revive then H.animAlphaBegin(self) end
    st.playing = true
    H.fire(self, "OnPlay")
    H.playing[self] = true
end
function M.Stop(self)
    local st = S[self]
    -- CSimpleAnimGroup::Stop inside the group's own end (AdvanceLoopState has
    -- moved m_currentOrder past the last list, then runs OnUpdate/OnFinished):
    -- m_animLists[count] is read, the 3.3.5 client crashes (2026-12-09).
    if st.finishing then
        local msg = "CLIENT CRASH: AnimationGroup:Stop inside the group's own OnFinished (3.3.5 reads past its anim lists)"
        H.report("lua", msg, debug.traceback("", 2))
        error(msg, 2)
    end
    for _, a in ipairs(st.anims or {}) do S[a].active = nil; S[a].done = nil end
    if st.playing then
        st.playing = false; H.playing[self] = nil
        -- CSimpleAnimGroup::Stop stops each animation (its OnStop) before the group's.
        for _, a in ipairs(st.anims or {}) do H.fire(a, "OnStop", true) end
        H.fire(self, "OnStop", true)
        H.animAlphaEnd(self)
    end
end
function M.Finish(self) M.Stop(self) end
function M.Pause(self) S[self].playing = false; H.playing[self] = nil end
-- An animation: playing from its group's Play to a Stop (m_playState stays 1
-- after it ends); done once it ran to its end (m_progressWithDelay >= 1).
function M.IsPlaying(self)
    local st = S[self]
    if ANIM_TYPES[st.type] then return st.active and 1 or nil end
    return st.playing and 1 or nil
end
function M.IsDone(self)
    local st = S[self]
    if ANIM_TYPES[st.type] then return st.done and 1 or nil end
    return (not st.playing) and 1 or nil
end
function M.GetRegionParent(self)
    local p = S[self].parent
    while p and S[p].type ~= "AnimationGroup" and not FRAME_TYPES[S[p].type] and not REGION_TYPES[S[p].type] do p = S[p].parent end
    if p and S[p].type == "AnimationGroup" then return S[p].parent end
    return p
end
function M.SetDuration(self, d) S[self].kv.GetDuration = { n = 1, tonumber(d) or 0 } end

-- text
function M.SetText(self, t)
    local st = S[self]
    st.text = t ~= nil and tostring(t) or nil
    if st.fontString then M.SetText(st.fontString, t) end
    if st.type == "EditBox" then H.fire(self, "OnTextChanged", false) end
end
function M.SetFormattedText(self, fmt, ...) M.SetText(self, string.format(fmt, ...)) end
function M.GetText(self)
    local st = S[self]
    if st.type == "EditBox" then return st.text or "" end
    return st.text
end
function M.GetStringWidth(self) return #(S[self].text or "") * 6 end
function M.GetTextWidth(self) return #(S[self].text or "") * 6 end
function M.GetNumLetters(self) return #(S[self].text or "") end
function M.SetFont(self, path, size, flags)
    if type(path) ~= "string" then error("Usage: " .. display(self) .. ":SetFont(\"font\", fontHeight [, flags])", 2) end
    S[self].font = { path, size, flags }
    return 1
end
function M.GetFont(self)
    local st = S[self]
    if st.font then return st.font[1], st.font[2], st.font[3] end
    if st.fontObject and S[st.fontObject] then return M.GetFont(st.fontObject) end
    return "Fonts\\FRIZQT__.TTF", 12, ""
end
function M.SetFontObject(self, fo)
    if type(fo) == "string" then fo = H.G[fo] end
    S[self].fontObject = fo
end
function M.GetFontObject(self) return S[self].fontObject end
function M.CopyFontObject(self, fo)
    if type(fo) == "string" then fo = H.G[fo] end
    if fo and S[fo] and S[fo].font then S[self].font = { unpack(S[fo].font) } end
end

-- textures
function M.SetTexture(self, a, ...)
    local st = S[self]
    if type(a) == "number" then st.color = { a, ... }; st.texture = nil
    else st.texture = a end
    return 1
end
function M.GetTexture(self) local st = S[self]; return st.texture or (st.color and "Solid Texture") end
function M.SetTexCoord(self, ...) S[self].texcoord = { ... } end
function M.GetTexCoord(self)
    local t = S[self].texcoord
    if t and #t == 4 then return t[1], t[3], t[1], t[4], t[2], t[3], t[2], t[4] end
    if t and #t == 8 then return unpack(t) end
    return 0, 0, 0, 1, 1, 0, 1, 1
end
function M.SetVertexColor(self, r, g, b, a) S[self].vertex = { r, g, b, a or 1 } end
function M.GetVertexColor(self) local v = S[self].vertex; if v then return unpack(v) end return 1, 1, 1, 1 end
function M.SetTextColor(self, r, g, b, a) S[self].textColor = { r, g, b, a or 1 } end
function M.GetTextColor(self) local v = S[self].textColor; if v then return unpack(v) end return 1, 1, 1, 1 end
function M.SetDrawLayer(self, l, sub) S[self].layer = l; S[self].sublayer = sub end
function M.GetDrawLayer(self) return S[self].layer or "ARTWORK", S[self].sublayer or 0 end

-- button parts
local function partTexture(field)
    return function(self, tex, ...)
        local st = S[self]
        if type(tex) == "table" then st[field] = tex
        else
            local t = st[field] or createRegion(self, "Texture", nil, "ARTWORK")
            st[field] = t
            if tex ~= nil then M.SetTexture(t, tex) end
        end
    end
end
local function getPart(field) return function(self) return S[self][field] end end
M.SetNormalTexture, M.GetNormalTexture = partTexture("normalTex"), getPart("normalTex")
M.SetPushedTexture, M.GetPushedTexture = partTexture("pushedTex"), getPart("pushedTex")
M.SetHighlightTexture, M.GetHighlightTexture = partTexture("highlightTex"), getPart("highlightTex")
M.SetDisabledTexture, M.GetDisabledTexture = partTexture("disabledTex"), getPart("disabledTex")
M.SetCheckedTexture, M.GetCheckedTexture = partTexture("checkedTex"), getPart("checkedTex")
M.SetDisabledCheckedTexture, M.GetDisabledCheckedTexture = partTexture("disCheckedTex"), getPart("disCheckedTex")
M.SetThumbTexture, M.GetThumbTexture = partTexture("thumbTex"), getPart("thumbTex")
function M.SetFontString(self, fs) S[self].fontString = fs end
function M.GetFontString(self)
    local st = S[self]
    if not st.fontString and st.type ~= "EditBox" then
        st.fontString = createRegion(self, "FontString", nil, "OVERLAY")
    end
    return st.fontString
end
function M.SetChecked(self, v) S[self].checked = v and true or false end
function M.GetChecked(self) return S[self].checked and 1 or nil end
-- CSimpleButton::Enable: a state change runs OnEnable/OnDisable (not while loading).
function M.Enable(self)
    if not S[self].disabled then return end
    S[self].disabled = false
    H.fire(self, "OnEnable")
end
function M.Disable(self)
    if S[self].disabled then return end
    S[self].disabled = true
    H.fire(self, "OnDisable")
end
-- 3.3.5a pushes a number: 1 enabled, 0 disabled (decomp Script_IsEnabled)
-- function M.IsEnabled(self) return (not S[self].disabled) and 1 or nil end
function M.IsEnabled(self) return (not S[self].disabled) and 1 or 0 end
function M.Click(self, button) H.fire(self, "PreClick", button or "LeftButton", false); H.fire(self, "OnClick", button or "LeftButton", false); H.fire(self, "PostClick", button or "LeftButton", false) end

-- bars / sliders
function M.SetMinMaxValues(self, lo, hi)
    lo, hi = tonumber(lo), tonumber(hi)   -- lua_isnumber: numeric strings pass
    if not lo or not hi then error("Usage: " .. display(self) .. ":SetMinMaxValues(min, max)", 2) end
    S[self].min, S[self].max = lo, hi
end
function M.GetMinMaxValues(self) return S[self].min or 0, S[self].max or 1 end
function M.SetValue(self, v)
    v = tonumber(v)
    if not v then error("Usage: " .. display(self) .. ":SetValue(value)", 2) end
    local st = S[self]
    local old = st.value
    st.value = v
    if old ~= v then H.fire(self, "OnValueChanged", v) end
end
function M.GetValue(self) return S[self].value or 0 end
function M.SetStatusBarTexture(self, tex, layer)
    local st = S[self]
    if type(tex) == "table" then st.barTex = tex; return end
    st.barTex = st.barTex or createRegion(self, "Texture", nil, layer or "ARTWORK")
    if tex then M.SetTexture(st.barTex, tex) end
end
function M.GetStatusBarTexture(self) return S[self].barTex end
-- CSimpleStatusBar::SetRotatesTexture calls m_barTexture->SetTexCoord without a
-- null check: on a bar with no fill texture yet the 3.3.5 client crashes
-- (ACCESS_VIOLATION, pcall cannot catch it). Reported even under pcall.
function M.SetRotatesTexture(self, on)
    local st = S[self]
    if not st.barTex then
        local msg = "CLIENT CRASH: SetRotatesTexture on a StatusBar without a bar texture (call SetStatusBarTexture first)"
        H.report("lua", msg, debug.traceback("", 2))
        error(msg, 2)
    end
    st.rotates = on and true or false
end
function M.GetRotatesTexture(self) return S[self].rotates and 1 or nil end
function M.SetStatusBarColor(self, r, g, b, a) S[self].barColor = { r, g, b, a } end
function M.GetStatusBarColor(self) local c = S[self].barColor; if c then return unpack(c) end return 1, 1, 1, 1 end

-- scroll frames
function M.SetScrollChild(self, c) S[self].scrollChild = c; if c then M.SetParent(c, self) end end
function M.GetScrollChild(self) return S[self].scrollChild end
function M.SetVerticalScroll(self, v) S[self].vscroll = v end
function M.GetVerticalScroll(self) return S[self].vscroll or 0 end
function M.SetHorizontalScroll(self, v) S[self].hscroll = v end
function M.GetHorizontalScroll(self) return S[self].hscroll or 0 end
function M.GetVerticalScrollRange(self) return 0 end
function M.GetHorizontalScrollRange(self) return 0 end
function M.UpdateScrollChildRect() end

-- edit boxes
function M.SetFocus(self) H.focus = self; H.fire(self, "OnEditFocusGained") end
function M.ClearFocus(self) if H.focus == self then H.focus = nil; H.fire(self, "OnEditFocusLost") end end
function M.HasFocus(self) return H.focus == self and 1 or nil end
function M.SetNumber(self, n) M.SetText(self, tostring(n)) end
function M.GetNumber(self) return tonumber(S[self].text) or 0 end
function M.HighlightText() end
function M.Insert(self, t) M.SetText(self, (S[self].text or "") .. tostring(t)) end
function M.AddHistoryLine() end

-- message frames / tooltips
function M.AddMessage(self, text, ...)
    local st = S[self]
    st.messages = st.messages or {}
    st.messages[#st.messages + 1] = tostring(text)
    if H.echo then H.echo(display(self), tostring(text)) end
end
function M.GetNumMessages(self) return #(S[self].messages or {}) end
function M.AddLine(self, text) local st = S[self]; st.lines = (st.lines or 0) + 1 end
function M.AddDoubleLine(self) local st = S[self]; st.lines = (st.lines or 0) + 1 end
function M.ClearLines(self) S[self].lines = 0 end
function M.NumLines(self) return S[self].lines or 0 end
function M.SetOwner(self, owner, anchor) S[self].owner = owner end
function M.GetOwner(self) return S[self].owner end
function M.IsOwned(self, f) return S[self].owner == f and 1 or nil end

-- attributes
function M.SetAttribute(self, k, v)
    S[self].attrs[k] = v
    H.fire(self, "OnAttributeChanged", k, v)
end
-- GetAttribute(prefix, name, suffix): CSimpleFrame_Scripts.cpp Script_GetAttribute
-- tries prefix..name..suffix, *name..suffix, prefix..name*, *name*, name.
function M.GetAttribute(self, ...)
    local a = S[self].attrs
    if select("#", ...) == 3 and type(select(2, ...)) == "string" then
        local prefix, name, suffix = ...
        prefix, suffix = tostring(prefix or ""), tostring(suffix or "")
        for _, key in ipairs({ prefix .. name .. suffix, "*" .. name .. suffix,
                               prefix .. name .. "*", "*" .. name .. "*", name }) do
            local v = a[key]
            if v ~= nil then return v end
        end
        return nil
    end
    local k = ...
    if type(k) ~= "string" and type(k) ~= "number" then
        error(("Usage: %s:GetAttribute(\"name\")"):format(self.GetName and self:GetName() or "<unnamed>"), 2)
    end
    return a[k]
end

-- Font objects (CreateFont)
function M.SetFontObjectGeneric() end

-- Metatables -------------------------------------------------------------------------------------
local function buildMT(t)
    local class = CLASS_OF[t]
    local methods = {}
    for name in pairs(methodsOf(class)) do
        methods[name] = M[name] or genericMethod(name)
    end
    MT[t] = { __index = methods, __tostring = function(self) return t .. ":" .. display(self) end }
    return MT[t]
end
for t in pairs(CLASS_OF) do buildMT(t) end

local SCRIPTS = {}
for t, class in pairs(CLASS_OF) do SCRIPTS[t] = scriptsOf(class) end
-- Animation groups and animations have their own handlers (not in GetScriptByName tables).
for _, t in ipairs({ "AnimationGroup", "Animation", "Alpha", "Translation", "Scale", "Rotation", "Path" }) do
    local s = SCRIPTS[t]
    for _, n in ipairs({ "OnLoad", "OnPlay", "OnPause", "OnStop", "OnFinished", "OnUpdate", "OnLoop" }) do s[n:lower()] = n end
end
for _, t in ipairs({ "Button", "CheckButton" }) do
    for _, n in ipairs({ "PreClick", "PostClick", "OnClick", "OnDoubleClick" }) do SCRIPTS[t][n:lower()] = n end
end

local nextId = 0
function H.newWidget(t, name, parent)
    if not MT[t] then error("CreateFrame: Unknown frame type '" .. tostring(t) .. "'", 3) end
    if type(parent) == "string" then parent = H.G[parent] end
    if name and parent then
        -- $parent of an animation inside an unnamed group is the animated region
        local p = parent
        if ANIM_TYPES[t] and S[p] and not S[p].name and S[p].parent then p = S[p].parent end
        name = name:gsub("%$[Pp]arent", S[p] and S[p].name or "")
    end
    local w = setmetatable({ [0] = newproxy and newproxy() or {} }, MT[t])
    BY_UD[w[0]] = w
    nextId = nextId + 1
    S[w] = {
        type = t, name = name, id0 = nextId, shown = not REGION_TYPES[t] or true, points = {},
        children = {}, regions = {}, handlers = {}, kv = {}, attrs = {},
        scripts = SCRIPTS[t] or {}, region = REGION_TYPES[t] or ANIM_TYPES[t] or t == "AnimationGroup",
    }
    if t == "AnimationGroup" or ANIM_TYPES[t] then S[w].shown = true end
    -- Made by Blizzard's code (an XML file of it, or its Lua anywhere up the
    -- stack before the harness engine): issecurevariable answers secure for it.
    local blz = H.loadingBlizzard
    if not blz then
        for level = 2, 40 do
            local info = debug.getinfo(level, "S")
            if not info then break end
            local src = info.source or ""
            if src:sub(1, 1) == "@" and not src:find("harness", 1, true) then
                blz = H.isBlizzardSource(src)
                break
            end
        end
    end
    S[w].blizzard = blz or nil
    if parent then M.SetParent(w, parent) end
    if name then H.G[name] = w end
    return w
end

function H.fire(w, script, ...)
    -- The client calls handlers with the widget's own object, never a surrogate
    -- (secure env lookups are keyed by it).
    local ud = type(w) == "table" and rawget(w, 0)
    w = ud and BY_UD[ud] or w
    local st = S[w]
    if not st then return end
    local fn = st.handlers[script]
    if not fn then return end
    return H.call(fn, w, ...)
end

-- Frames with an OnUpdate run every tick while visible.
H.updaters = setmetatable({}, { __mode = "k" })
function H.trackUpdate(w, on) H.updaters[w] = on or nil end
H.playing = setmetatable({}, { __mode = "k" })

-- CreateFrame / CreateAnimationGroup / CreateAnimation raise a Lua error for an
-- unknown template before anything is made (decomp: SimpleFrameScript_Scripts
-- Script_CreateFrame, CScriptRegion_Scripts CreateAnimationGroup):
-- 'CreateFrame(): Couldn't find inherited node "X"'. XML inherits only log.
function H.checkTemplates(fn, inherits, level)
    if type(inherits) ~= "string" then return end
    for tname in inherits:gmatch("[^,%s]+") do
        if not H.templates[tname] then
            error(fn .. "(): Couldn't find inherited node \"" .. tname .. "\"", (level or 2) + 1)
        end
    end
end

-- Templates applied to frames made in Lua (CreateFrame / CreateFontString with inherits).
function H.applyTemplate(w, inherits)
    if not inherits or inherits == "" then return end
    for tname in tostring(inherits):gmatch("[^,%s]+") do
        local def = H.templates[tname]
        if not def then
            -- the client only logs this (FrameXML.log); the frame is made without it
            H.warn("unknown template \"" .. tname .. "\" (client ignores it)", H.stack(3))
        else
            H.buildFromXML(def, w, true)
        end
    end
end

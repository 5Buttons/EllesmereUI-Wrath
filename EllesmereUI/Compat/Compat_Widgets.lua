--------------------------------------------------------------------------------
--  Compat_Widgets.lua  (3.3.5a backport)
--
--  1. Retail widget methods ADDED to the 3.3.5 widget metatables. Only names
--     the client lacks are added (AddMissing); existing methods are never
--     replaced, because Blizzard's secure code calls them and an addon-owned
--     replacement would taint those paths. The one exception is
--     Texture:SetGradient, wrapped to accept retail colour objects (textures
--     never sit on a protected path).
--  2. CreateFrame (env-only) that maps retail frame types / templates onto
--     3.3.5 ones and installs the per-frame event shim (Compat_Events.lua).
--
--  Known degradations (no 3.3.5 equivalent; candidates for per-site fixes):
--    SetClipsChildren, masks, atlases, StatusBar center fill,
--    cooldown swipe/edge styling, keyboard propagation, texture scale.
--------------------------------------------------------------------------------
if not EUI_CLIENT_335 then return end
local C = EUI_COMPAT
local noop, retFalse, retNil = C.noop, C.retFalse, C.retNil

local type, pairs, select, tostring = type, pairs, select, tostring
local cos, sin, sqrt, rad = math.cos, math.sin, math.sqrt, math.rad
local gsub, find = string.gsub, string.find

--------------------------------------------------------------------------------
--  Collect widget method tables
--------------------------------------------------------------------------------
local probeParent = CreateFrame("Frame")
probeParent:Hide()

local function MT(obj)
    local mt = obj and getmetatable(obj)
    return mt and mt.__index
end

local FRAME_TYPES = {
    "Frame", "Button", "CheckButton", "StatusBar", "Slider", "EditBox",
    "ScrollFrame", "Cooldown", "GameTooltip", "MessageFrame",
    "ScrollingMessageFrame", "SimpleHTML", "ColorSelect", "Model",
    "PlayerModel", "DressUpModel",
}

local frameMTs, byType = {}, {}
for _, t in ipairs(FRAME_TYPES) do
    local ok, obj = pcall(CreateFrame, t, nil, probeParent)
    local idx = ok and MT(obj)
    if type(idx) == "table" then
        frameMTs[#frameMTs + 1] = idx
        byType[t] = idx
        if obj.Hide then obj:Hide() end
    end
end

local texMT = MT(probeParent:CreateTexture())
local fsMT  = MT(probeParent:CreateFontString())
local agObj = probeParent:CreateAnimationGroup()
local agMT  = MT(agObj)
local animMTs, animByType = {}, {}
for _, t in ipairs({ "Animation", "Alpha", "Scale", "Translation", "Rotation", "Path" }) do
    local ok, a = pcall(agObj.CreateAnimation, agObj, t)
    local idx = ok and MT(a)
    if type(idx) == "table" then animMTs[#animMTs + 1] = idx; animByType[t] = idx end
end

local regionMTs = { texMT, fsMT }
for i = 1, #frameMTs do regionMTs[#regionMTs + 1] = frameMTs[i] end

local function AddMissing(list, name, fn)
    for i = 1, #list do
        local idx = list[i]
        if idx and idx[name] == nil then idx[name] = fn end
    end
end
local function AddMissingOne(idx, name, fn)
    if idx and idx[name] == nil then idx[name] = fn end
end
-- For methods the 3.3.5 client never has (decomp): ours even over another addon's
-- shim, which may be a stub (Details' compat335 sets SetToFinalAlpha to a noop).
local function SetOwn(idx, name, fn)
    if idx then idx[name] = fn end
end

C.frameMTs, C.texMT, C.fsMT, C.agMT, C.frameMTByType = frameMTs, texMT, fsMT, agMT, byType

-- HookScript where the object type supports it, else chain through SetScript.
local function SafeHook(obj, script, fn)
    if obj.HookScript then
        local ok = pcall(obj.HookScript, obj, script, fn)
        if ok then return end
    end
    local prev = obj:GetScript(script)
    if prev then
        obj:SetScript(script, function(...) prev(...); fn(...) end)
    else
        obj:SetScript(script, fn)
    end
end
C.SafeHook = SafeHook

--------------------------------------------------------------------------------
--  Region (frames, textures, font strings)
--------------------------------------------------------------------------------
AddMissing(regionMTs, "SetShown", function(self, shown) if shown then self:Show() else self:Hide() end end)
AddMissing(regionMTs, "SetSize", function(self, w, h) self:SetWidth(w); self:SetHeight(h or w) end)
AddMissing(regionMTs, "GetSize", function(self) return self:GetWidth(), self:GetHeight() end)
AddMissing(regionMTs, "IsSnappingToPixelGrid", retFalse)
-- 3.3.5a: no IsRectValid; a placed region has all four edges (Damage Meters' row range)
AddMissing(regionMTs, "IsRectValid", function(self) return (self:GetLeft() and self:GetRight() and self:GetTop() and self:GetBottom()) ~= nil end)
AddMissing(regionMTs, "GetTexelSnappingBias", function() return 0 end)
AddMissing(regionMTs, "IsIgnoringParentScale", retFalse)
AddMissing(regionMTs, "IsIgnoringParentAlpha", retFalse)
AddMissing(regionMTs, "IsForbidden", retFalse)
AddMissing(regionMTs, "ClearPointsOffset", noop)
AddMissing(regionMTs, "GetDebugName", function(self) return self:GetName() or tostring(self) end)
AddMissing(regionMTs, "SetAlphaFromBoolean", function(self, value, alphaTrue, alphaFalse)
    if value then self:SetAlpha(alphaTrue or 1) else self:SetAlpha(alphaFalse or 0) end
end)
AddMissing(regionMTs, "SetShownFromBoolean", function(self, value) if value then self:Show() else self:Hide() end end)
-- Region scale (textures / font strings) does not exist on 3.3.5.
AddMissing({ texMT, fsMT }, "SetScale", noop)
AddMissing({ texMT, fsMT }, "GetScale", function() return 1 end)
AddMissing({ texMT, fsMT }, "GetEffectiveScale", function(self)
    local p = self:GetParent()
    return p and p:GetEffectiveScale() or UIParent:GetEffectiveScale()
end)

--------------------------------------------------------------------------------
--  Frames
--------------------------------------------------------------------------------
-- No handler-less variant on 3.3.5; OnAttributeChanged scripts run as for SetAttribute
-- (a SecureHandler's _onattributechanged skips "_"-prefixed names on its own).
AddMissing(frameMTs, "SetAttributeNoHandler", function(self, k, v) self:SetAttribute(k, v) end)
AddMissing(frameMTs, "DoesClipChildren", retFalse)
-- The frame the mouse is over and that takes its motion (3.3.5: GetMouseFocus).
AddMissing(frameMTs, "IsMouseMotionFocus", function(self) return GetMouseFocus() == self end)
AddMissing(frameMTs, "SetUsingParentLevel", noop)
AddMissing(frameMTs, "SetIsFrameBuffer", noop)

-- Click vs motion mouse enabling collapses onto EnableMouse, which on 3.3.5
-- always catches clicks too. A frame that turned clicks OFF explicitly is a
-- click-through overlay (tab strips, fade catchers over the chat), so it stays
-- mouse-disabled and loses only its hover; motion alone with clicks never set
-- keeps the mouse on (plain tooltip regions).
local function ApplyMouseFlags(self)
    local click, motion = self.__euiMouseClick, self.__euiMouseMotion
    self:EnableMouse(click == true or (motion == true and click == nil))
end
AddMissing(frameMTs, "SetMouseClickEnabled", function(self, on)
    self.__euiMouseClick = on and true or false
    ApplyMouseFlags(self)
end)
AddMissing(frameMTs, "SetMouseMotionEnabled", function(self, on)
    self.__euiMouseMotion = on and true or false
    ApplyMouseFlags(self)
end)
AddMissing(frameMTs, "IsMouseClickEnabled", function(self) return self:IsMouseEnabled() end)
AddMissing(frameMTs, "IsMouseMotionEnabled", function(self) return self:IsMouseEnabled() end)

-- 3.3.5 has no key propagation: a keyboard-enabled frame eats every key.
-- A frame that asked to propagate only wanted to observe keys; never let it
-- swallow movement / bindings, so keyboard input is turned off for it.
AddMissing(frameMTs, "SetPropagateKeyboardInput", function(self, propagate)
    self.__euiPropagate = propagate and true or false
    if propagate then self:EnableKeyboard(false) end
end)
AddMissing(frameMTs, "GetPropagateKeyboardInput", function(self) return self.__euiPropagate == true end)

AddMissing(frameMTs, "SetResizeBounds", function(self, minW, minH, maxW, maxH)
    if minW then self:SetMinResize(minW, minH or minW) end
    if maxW then self:SetMaxResize(maxW, maxH or maxW) end
end)
AddMissing(frameMTs, "GetResizeBounds", function(self)
    local a, b = self:GetMinResize()
    local c, d = self:GetMaxResize()
    return a, b, c, d
end)

-- RegisterUnitEvent on a frame the env CreateFrame did not make (template
-- children, Blizzard frames): install the event shim on first use.
AddMissing(frameMTs, "RegisterUnitEvent", function(self, event, ...)
    C.InstallEventShim(self)
    return self:RegisterUnitEvent(event, ...)
end)

-- Buttons
local buttonish = { byType.Button, byType.CheckButton }
AddMissing(buttonish, "SetEnabled", function(self, on) if on then self:Enable() else self:Disable() end end)

-- Sliders / EditBoxes
AddMissingOne(byType.Slider, "SetObeyStepOnDrag", noop)
AddMissingOne(byType.Slider, "SetEnabled", function(self, on) if on then self:Enable() else self:Disable() end end)
AddMissingOne(byType.EditBox, "SetEnabled", function(self, on) if on then self:Enable() else self:Disable() end end)
AddMissingOne(byType.EditBox, "SetCountInvisibleLetters", noop)

--------------------------------------------------------------------------------
--  StatusBar
--------------------------------------------------------------------------------
local sb = byType.StatusBar
-- Reverse fill. The 3.3.5 StatusBar re-anchors its own fill texture from the
-- left (bottom) edge on every value/range/orientation change, so a reversed
-- bar is switched (once, on its first reverse request) to a fill texture of
-- its own: the native one is kept invisible and still tracks value/range
-- (OnValueChanged, GetValue keep working), while the own texture is laid
-- from the right (top) edge or the left (bottom) edge after every change.
-- GetStatusBarTexture/SetStatusBarTexture/SetStatusBarColor then address the
-- own texture, so anchors other code hangs off the fill follow it.
local nSetValue, nSetMinMax, nSetOrientation = sb.SetValue, sb.SetMinMaxValues, sb.SetOrientation
local nGetTex, nSetTex = sb.GetStatusBarTexture, sb.SetStatusBarTexture

local function RF_Layout(self)
    local st = self.__euiRF
    if not st then return end
    local tex = st.tex
    local mn, mx = self:GetMinMaxValues()
    local range = (mx or 0) - (mn or 0)
    local frac = range > 0 and ((self:GetValue() or 0) - mn) / range or 0
    if frac <= 0 then tex:Hide() return end
    if frac > 1 then frac = 1 end
    tex:Show()
    tex:ClearAllPoints()
    if self:GetOrientation() == "VERTICAL" then
        if st.reverse then
            tex:SetPoint("TOPLEFT"); tex:SetPoint("TOPRIGHT")
        else
            tex:SetPoint("BOTTOMLEFT"); tex:SetPoint("BOTTOMRIGHT")
        end
        local h = self:GetHeight() * frac
        tex:SetHeight(h > 0 and h or 0.001)
    else
        if st.reverse then
            tex:SetPoint("TOPRIGHT"); tex:SetPoint("BOTTOMRIGHT")
        else
            tex:SetPoint("TOPLEFT"); tex:SetPoint("BOTTOMLEFT")
        end
        local w = self:GetWidth() * frac
        tex:SetWidth(w > 0 and w or 0.001)
    end
end

-- Without its state (the options' frame pool wipes a reused bar's own keys but
-- keeps keys that shadow a method) a bar is a native one again: each method
-- then takes the native path.
local nGetColor, nSetColor = sb.GetStatusBarColor, sb.SetStatusBarColor
local function RF_SetValue(self, v) nSetValue(self, v); RF_Layout(self) end
local function RF_SetMinMax(self, a, b) nSetMinMax(self, a, b); RF_Layout(self) end
local function RF_SetOrientation(self, o) nSetOrientation(self, o); RF_Layout(self) end
local function RF_GetTex(self)
    local st = self.__euiRF
    if not st then return nGetTex(self) end
    return st.tex
end
local function RF_SetTex(self, t, layer)
    local st = self.__euiRF
    if not st then return nSetTex(self, t, layer) end
    if type(t) == "table" and t.GetTexture then t = t:GetTexture() end
    st.tex:SetTexture(t)
    if layer then st.tex:SetDrawLayer(layer) end
end
local function RF_SetColor(self, r, g, b, a)
    local st = self.__euiRF
    if not st then return nSetColor(self, r, g, b, a) end
    st.tex:SetVertexColor(r, g, b, a)
end
local function RF_GetColor(self)
    local st = self.__euiRF
    if not st then return nGetColor(self) end
    return st.tex:GetVertexColor()
end

local function RF_Enable(self)
    local st = self.__euiRF
    if st then return st end
    local native = nGetTex(self)
    local tex = self:CreateTexture(nil, native and native:GetDrawLayer() or "ARTWORK")
    if native then
        tex:SetTexture(native:GetTexture())
        tex:SetVertexColor(native:GetVertexColor())
        native:SetAlpha(0)
    end
    st = { tex = tex, reverse = false }
    self.__euiRF = st
    self.SetValue, self.SetMinMaxValues, self.SetOrientation = RF_SetValue, RF_SetMinMax, RF_SetOrientation
    self.GetStatusBarTexture, self.SetStatusBarTexture = RF_GetTex, RF_SetTex
    self.SetStatusBarColor, self.GetStatusBarColor = RF_SetColor, RF_GetColor
    self:HookScript("OnSizeChanged", RF_Layout)
    return st
end

local function SetReverse(self, on)
    on = on and true or false
    local st = self.__euiRF
    if not st then
        if not on then return end
        st = RF_Enable(self)
    end
    st.reverse = on
    RF_Layout(self)
end

AddMissingOne(sb, "SetReverseFill", SetReverse)
AddMissingOne(sb, "GetReverseFill", function(self) return self.__euiRF ~= nil and self.__euiRF.reverse end)
AddMissingOne(sb, "SetFillStyle", function(self, style)
    SetReverse(self, style == "REVERSE" or style == 2)   -- Enum.StatusBarFillStyle.Reverse
end)
AddMissingOne(sb, "GetFillStyle", function(self)
    return (self.__euiRF and self.__euiRF.reverse) and "REVERSE" or "STANDARD"
end)
AddMissingOne(sb, "SetRotatesTexture", noop)
AddMissingOne(sb, "SetStatusBarDesaturated", noop)
AddMissingOne(sb, "SetColorFill", function(self, r, g, b, a) self:SetStatusBarColor(r, g, b, a) end)
AddMissingOne(sb, "SetStatusBarAtlas", noop)

-- Retail engine timers. StatusBar:SetTimerDuration(duration, interpolation,
-- direction) fills the bar from a duration object (startTime, duration) with
-- no Lua of the caller's per frame; a duration text binding writes the
-- remaining time into a FontString through a formatter. Here one shared
-- driver frame paints both each frame while any runs. A bar's own SetValue
-- ends its timer (the caller took the bar back), as on retail; a finished
-- timer is painted once more at its end and left static.
local timedBars, textBindings = {}, {}
local timerDriving = false
local timerDriver = CreateFrame("Frame")
timerDriver:Hide()

local function PaintTimedBar(bar, t, now)
    local d = t.d
    local total = d.duration or 0
    local el = now - (d.startTime or 0)
    if el < 0 then el = 0 elseif el > total then el = total end
    timerDriving = true
    bar:SetMinMaxValues(0, total > 0 and total or 1)
    bar:SetValue(t.dir == 1 and (total - el) or el)   -- Enum.StatusBarTimerDirection.RemainingTime = 1
    timerDriving = false
    return el >= total
end

local function PaintBinding(b, now)
    local d = b.d
    local rem = 0
    if d and d.duration then
        rem = (d.startTime or 0) + d.duration - now
        if rem < 0 then rem = 0 end
    end
    b.fs:SetText(b.fmt and b.fmt(rem) or string.format("%.1f", rem))
end

timerDriver:SetScript("OnUpdate", function(self)
    local now = GetTime()
    local any = false
    for bar, t in pairs(timedBars) do
        if PaintTimedBar(bar, t, now) then timedBars[bar] = nil else any = true end
    end
    for b in pairs(textBindings) do
        any = true
        PaintBinding(b, now)
    end
    if not any then self:Hide() end
end)

AddMissingOne(sb, "SetTimerDuration", function(self, d, _, dir)
    if not d then
        timedBars[self] = nil
        return
    end
    if not self.__euiTimerHooked then
        self.__euiTimerHooked = true
        hooksecurefunc(self, "SetValue", function(bar)
            if not timerDriving then timedBars[bar] = nil end
        end)
    end
    local t = { d = d, dir = dir or 0 }
    timedBars[self] = t
    if not PaintTimedBar(self, t, GetTime()) then timerDriver:Show() else timedBars[self] = nil end
end)
AddMissingOne(sb, "ClearTimerDuration", function(self) timedBars[self] = nil end)

-- C_DurationUtil.CreateDurationTextBinding (Compat_API): SetFontString,
-- SetDuration, SetFormatter (a function of the remaining seconds), SetEnabled.
local Binding = {}
Binding.__index = Binding
local function SyncBinding(b)
    if b.on and b.fs then
        textBindings[b] = true
        PaintBinding(b, GetTime())
        timerDriver:Show()
    else
        textBindings[b] = nil
    end
end
function Binding:SetFontString(fs) self.fs = fs; SyncBinding(self) end
function Binding:SetDuration(d) self.d = d; SyncBinding(self) end
function Binding:SetFormatter(fmt) self.fmt = fmt; SyncBinding(self) end
function Binding:SetEnabled(on) self.on = on and true or false; SyncBinding(self) end
function Binding:IsEnabled() return self.on end
function C.NewDurationBinding()
    return setmetatable({ on = true }, Binding)
end

--------------------------------------------------------------------------------
--  Cooldown
--------------------------------------------------------------------------------
local cd = byType.Cooldown
-- SetSwipeColor/SetDrawSwipe/SetUseAuraDisplayTime: hook points for the Cooldown Manager (3.3.5 draws one fixed swipe)
for _, n in ipairs({ "SetDrawEdge", "SetBlingTexture", "SetSwipeColor", "SetDrawSwipe", "SetUseAuraDisplayTime" }) do
    AddMissingOne(cd, n, noop)
end
-- No built-in countdown text here; OmniCC & co. honour noCooldownCount.
AddMissingOne(cd, "SetHideCountdownNumbers", function(self, hide) self.noCooldownCount = hide and true or nil end)
AddMissingOne(cd, "SetCooldownDuration", function(self, duration) self:SetCooldown(GetTime(), duration or 0) end)
AddMissingOne(cd, "Clear", function(self) self:SetCooldown(0, 0) end)
AddMissingOne(cd, "SetCooldownFromDurationObject", function(self, d)
    if d then self:SetCooldown(d.startTime, d.duration) else self:SetCooldown(0, 0) end
end)
AddMissingOne(cd, "Pause", noop)
AddMissingOne(cd, "Resume", noop)

--------------------------------------------------------------------------------
--  Texture
--------------------------------------------------------------------------------
-- Retail atlases are not in the 3.3.5 client archives.
AddMissingOne(texMT, "SetAtlas", function(self) self:SetTexture(nil) end)

-- Atlas name -> 3.3.5 file + texcoords for the retail atlases we draw. A
-- post-hook (whoever owns SetAtlas: ours above or a shim like ClassicAPI's)
-- paints the 3.3.5 art; a name neither knows is blanked, never left showing
-- the texture's previous art.
local ROLES    = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
local PORTRAIT = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local R = 67 / 256  -- UI-LFG-ICON-ROLES grid (FrameXML GetTexCoordsForRole)
local BIG   = { TANK = { 0, R, R, 2 * R }, HEALER = { R, 2 * R, 0, R }, DPS = { R, 2 * R, R, 2 * R } }
local SMALL = { TANK = { 0, 19/64, 22/64, 41/64 }, HEALER = { 20/64, 39/64, 1/64, 20/64 }, DPS = { 20/64, 39/64, 22/64, 41/64 } }
local function Icon(name) return { "Interface\\Icons\\" .. name, 0.08, 0.92, 0.08, 0.92 } end
local ATLAS = {
    ["RaidFrame-Icon-DebuffMagic"]   = Icon("Spell_Holy_DispelMagic"),
    ["RaidFrame-Icon-DebuffCurse"]   = Icon("Spell_Holy_RemoveCurse"),
    ["RaidFrame-Icon-DebuffDisease"] = Icon("Spell_Holy_NullifyDisease"),
    ["RaidFrame-Icon-DebuffPoison"]  = Icon("Spell_Nature_NullifyPoison"),
    ["RaidFrame-Icon-DebuffBleed"]   = Icon("Ability_Gouge"),
    ["RaidFrame-Icon-Rez"]           = Icon("Spell_Holy_Resurrection"),
    -- Retail art exported with wow.export (interface/hud/uicooldownmanagerfx),
    -- shipped as a 64 px TGA: the whole file is the atlas.
    ["UI-CooldownManager-PandemicBorder"] =
        { "Interface\\AddOns\\EllesmereUI\\media\\glow\\PandemicBorder", 0, 1, 0, 1 },
    -- The window skins' close "X" (WSkin.CloseButton, FilterResetX): the
    -- house X the options and bags draw.
    ["uitools-icon-close"] = { "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-close", 0, 1, 0, 1 },
    -- Bags Protected Items: the Classic bank slot lock (not in retail's atlases),
    -- drawn with the 3.3.5 LFG frame's lock.
    ["bankslot-icon-lock-c60"] = { "Interface\\LFGFrame\\UI-LFG-ICON-LOCK", 0, 1, 0, 1 },
    -- The "Blizzard" cast bar texture: 3.3.5 CastingBarFrame's fill and background (CastingBarFrame.xml).
    ["UI-CastingBar-Fill"]       = { "Interface\\TargetingFrame\\UI-StatusBar", 0, 1, 0, 1 },
    ["UI-CastingBar-Background"] = { rgba = { 0, 0, 0, 0.5 } },
}
for _, role in ipairs({ "TANK", "HEALER", "DPS" }) do
    local cap = role == "DPS" and "DPS" or (role:sub(1, 1) .. role:sub(2):lower())
    local low = role == "DPS" and "dps" or role:lower()
    local b, s = BIG[role], SMALL[role]
    ATLAS["UI-LFG-RoleIcon-" .. cap]                     = { ROLES, b[1], b[2], b[3], b[4] }
    ATLAS["UI-LFG-RoleIcon-" .. cap .. "-Background"]    = { ROLES, b[1], b[2], b[3], b[4] }
    ATLAS["UI-LFG-RoleIcon-" .. cap .. "-Micro-GroupFinder"] = { PORTRAIT, s[1], s[2], s[3], s[4] }
    ATLAS["roleicon-tiny-" .. low]                       = { PORTRAIT, s[1], s[2], s[3], s[4] }
    ATLAS["GM-icon-role-" .. low]                        = { PORTRAIT, s[1], s[2], s[3], s[4] }
end
-- Retail atlases cut from their sheets by _dev/atlas335.py (Compat_AtlasData.lua,
-- loaded before this file): { file, l, r, t, b, width, height }.
local RETAIL = C.ATLAS_RETAIL or {}
for name, e in pairs(RETAIL) do ATLAS[name] = e end
C.ATLAS_335 = ATLAS

-- C_Texture.GetAtlasInfo inside the env answers for those (callers size and
-- feature-check with it); anything else goes to the client / ClassicAPI one.
do
    local CT = C.NS("C_Texture")
    local real = CT.GetAtlasInfo
    rawset(CT, "GetAtlasInfo", function(name)
        local e = name and RETAIL[name]
        if e then
            return { width = e[6], height = e[7], file = e[1], filename = e[1],
                leftTexCoord = e[2], rightTexCoord = e[3], topTexCoord = e[4], bottomTexCoord = e[5],
                tilesHorizontally = false, tilesVertically = false }
        end
        if real then return real(name) end
    end)
end

if type(texMT.SetAtlas) == "function" then
    hooksecurefunc(texMT, "SetAtlas", function(self, name, useAtlasSize)
        local e = name and ATLAS[name]
        if e and e.rgba then self:SetTexture(nil); self:SetTexture(unpack(e.rgba)); return end
        if e then
            self:SetTexture(e[1])
            self:SetTexCoord(e[2], e[3], e[4], e[5])
            if useAtlasSize and e[6] then self:SetSize(e[6], e[7]) end
            return
        end
        local CT = _G.C_Texture
        if not (CT and CT.GetAtlasInfo and CT.GetAtlasInfo(name)) then
            self:SetTexture(nil)
        end
    end)
end
AddMissingOne(texMT, "GetAtlas", retNil)
AddMissingOne(texMT, "SetMask", noop)
AddMissingOne(texMT, "GetNumMaskTextures", function() return 0 end)
AddMissingOne(texMT, "SetHorizTile", noop)
AddMissingOne(texMT, "SetVertTile", noop)
AddMissingOne(texMT, "SetBlockingLoadsRequested", noop)
AddMissingOne(texMT, "GetTextureFileID", retNil)
AddMissingOne(texMT, "GetTextureFilePath", function(self) return self:GetTexture() end)
AddMissingOne(texMT, "SetDesaturation", function(self, amount) self:SetDesaturated(amount and amount > 0) end)
AddMissingOne(texMT, "GetDesaturation", function(self) return self:IsDesaturated() and 1 or 0 end)

-- Rotation by texcoords (square textures, centre pivot).
AddMissingOne(texMT, "SetRotation", function(self, angle)
    local c, s = cos(angle or 0), sin(angle or 0)
    local h = 0.5
    local function rot(x, y) return h + (x - h) * c - (y - h) * s, h + (x - h) * s + (y - h) * c end
    local ULx, ULy = rot(0, 0)
    local LLx, LLy = rot(0, 1)
    local URx, URy = rot(1, 0)
    local LRx, LRy = rot(1, 1)
    self:SetTexCoord(ULx, ULy, LLx, LLy, URx, URy, LRx, LRy)
    self.__euiRotation = angle
end)
AddMissingOne(texMT, "GetRotation", function(self) return self.__euiRotation or 0 end)

-- Gradient: retail passes ColorMixin objects, 3.3.5 wants numbers.
do
    local origGradient = texMT.SetGradient
    local origGradientAlpha = texMT.SetGradientAlpha
    if origGradient and origGradientAlpha then
        texMT.SetGradient = function(self, orientation, a, b, ...)
            if type(a) == "table" then
                local minA = a.a or 1
                local maxA = (type(b) == "table" and b.a) or 1
                return origGradientAlpha(self, orientation, a.r, a.g, a.b, minA, b.r, b.g, b.b, maxA)
            end
            return origGradient(self, orientation, a, b, ...)
        end
    end
end

-- Retail FileDataIDs: 3.3.5 reads SetTexture(number) as a colour (a red
-- block) and the button/bar setters as a missing file. A post-hook (never a
-- replacement: Blizzard code calls these on secure paths) puts the texture's
-- path back on at once: from C.FILE_IDS (Compat_FileIDs.lua), the question
-- mark icon for a retail-only file. A real colour call passes g, b too.
do
    local FILE_IDS = C.FILE_IDS or {}
    local QMARK = "Interface\\Icons\\INV_Misc_QuestionMark"
    local function PathOf(id)
        local p = FILE_IDS[id]
        return p and ("Interface\\" .. p) or QMARK
    end
    C.FileIDPath = PathOf
    local function IdOf(v, g)
        if g ~= nil then return nil end
        local n = (type(v) == "number" or (type(v) == "string" and v:find("^%d+$"))) and tonumber(v)
        if n and n > 1 and n % 1 == 0 then return n end
    end
    hooksecurefunc(texMT, "SetTexture", function(self, v, g)
        local id = IdOf(v, g)
        if id then self:SetTexture(PathOf(id)) end
    end)
    local function HookSetter(list, name)
        for i = 1, #list do
            local idx = list[i]
            if idx and type(rawget(idx, name)) == "function" then
                hooksecurefunc(idx, name, function(self, v)
                    local id = IdOf(v)
                    if id then self[name](self, PathOf(id)) end
                end)
            end
        end
    end
    local buttons = { byType.Button, byType.CheckButton }
    for _, n in ipairs({ "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture",
                         "SetDisabledTexture", "SetCheckedTexture", "SetDisabledCheckedTexture" }) do
        HookSetter(buttons, n)
    end
    HookSetter({ byType.StatusBar }, "SetStatusBarTexture")
    -- 3.3.5 builds the fill texture only when the first file loads
    -- (CSimpleStatusBar::SetBarTexture), so a bad path leaves GetStatusBarTexture nil.
    hooksecurefunc(byType.StatusBar, "SetStatusBarTexture", function(self, v)
        if type(v) == "string" and not self:GetStatusBarTexture() then
            self:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        end
    end)
end

-- Mask textures: CreateMaskTexture hands back a hidden plain texture so the
-- chained SetTexture/SetAllPoints calls still work; nothing gets masked.
-- Another addon may already have put a placeholder here that returns nothing
-- (!!!ClassicAPI: CreateMaskTexture = Void); a constructor that hands back nil
-- on a probe frame is replaced, a working one is kept.
local function AddConstructor(name, fn)
    for i = 1, #frameMTs do
        local idx = frameMTs[i]
        local cur = idx[name]
        if cur == nil then
            idx[name] = fn
        else
            local ok, obj = pcall(cur, probeParent)
            if not (ok and obj) then idx[name] = fn end
        end
    end
end
AddConstructor("CreateMaskTexture", function(self, name, layer)
    local t = self:CreateTexture(name, layer or "ARTWORK")
    t:Hide()
    t.Show = noop
    return t
end)
-- A line is a texture with the line methods on a metatable of its own (texture
-- methods behind it): instance fields would be wiped by the frame pool's reset.
-- Nothing is drawn as a line; the thickness is kept for readers.
local lineIdx = setmetatable({
    SetStartPoint = noop, SetEndPoint = noop,
    SetThickness = function(self, w) self.__euiThickness = w end,
    GetThickness = function(self) return self.__euiThickness or 1 end,
}, { __index = texMT })
local lineMT = { __index = lineIdx }
-- Always ours (not AddConstructor): a shim's line (!!!ClassicAPI) carries its
-- methods as fields the pool's reset wipes. 3.3.5 has no CreateLine of its own.
local function CreateLine(self, name, layer)
    return setmetatable(self:CreateTexture(name, layer or "ARTWORK"), lineMT)
end
for i = 1, #frameMTs do frameMTs[i].CreateLine = CreateLine end

--------------------------------------------------------------------------------
--  FontString
--------------------------------------------------------------------------------
AddMissingOne(fsMT, "SetWordWrap", noop)
AddMissingOne(fsMT, "CanWordWrap", function() return true end)
AddMissingOne(fsMT, "SetMaxLines", noop)
AddMissingOne(fsMT, "GetMaxLines", function() return 0 end)
AddMissingOne(fsMT, "SetIndentedWordWrap", noop)
AddMissingOne(fsMT, "SetNonSpaceWrap", noop)
AddMissingOne(fsMT, "GetTextScale", function() return 1 end)
AddMissingOne(fsMT, "IsTruncated", retFalse)
-- 3.3.5's GetStringWidth already measures the whole text, whatever the width set.
AddMissingOne(fsMT, "GetUnboundedStringWidth", function(self) return self:GetStringWidth() end)
-- The width a text would take in this string's font (upstream 10.1's loot feed
-- sizes its coin columns with it): measured on one hidden scratch string.
local measureFS
AddMissingOne(fsMT, "GetUnboundedStringWidthForText", function(self, text)
    local font, size, flags = self:GetFont()
    if not font then return 0 end
    if not measureFS then
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:Hide()
        measureFS = holder:CreateFontString(nil, "OVERLAY")
    end
    measureFS:SetFont(font, size, flags)
    measureFS:SetText(text ~= nil and tostring(text) or "")
    return measureFS:GetStringWidth()
end)

--------------------------------------------------------------------------------
--  Animations
--------------------------------------------------------------------------------
AddMissingOne(agMT, "SetPlaying", function(self, on) if on then self:Play() else self:Stop() end end)

-- SetToFinalAlpha. 3.3.5 saves a region's alpha when a group with an Alpha
-- animation starts (CSimpleFrame::AnimActivated, after the animations' OnPlay)
-- and writes it back when the group ends (CScriptRegion::NotifyAnimEnd), which
-- runs AFTER the group's OnFinished: a SetAlpha there is undone, so a fade-in
-- ended at its start alpha (the confirm popup and wizard steps stayed at 0).
-- The target alpha is set by a driver frame instead. Per tick the client runs
-- each frame's OnUpdate and then its animations, strata by strata and level by
-- level (CSimpleTop::OnLayerUpdate), so a driver on the top strata and level
-- runs after every group that finished this tick and before the frame draws:
-- no frame at the old alpha. The driver watches the group through hooks on its
-- own Play/Stop (callers SetScript the group's OnFinished after this, which
-- would drop a script hook): a group that stops playing without a Stop call has
-- finished, and its region takes the target alpha.
local keepPlaying = setmetatable({}, { __mode = "k" })  -- group -> true while playing
-- 3.3.5a: a fade's end also writes each child frame's alpha at the fade's start (its own times
-- its parent's: 0 for a fade-in from 0) back as the child's own (CSimpleFrame::AnimDeactivated):
-- the driver puts the children's own alphas back once no keep group of the region plays
local kidsOf = setmetatable({}, { __mode = "k" })   -- region -> { child frame = own alpha }
local pending = setmetatable({}, { __mode = "k" })  -- region -> true: a keep group of it ended
local function SaveKids(f, t)
    for _, c in ipairs({ f:GetChildren() }) do t[c] = c:GetAlpha(); SaveKids(c, t) end
    return t
end
local finalizer = CreateFrame("Frame")
finalizer:SetFrameStrata("TOOLTIP")
finalizer:SetFrameLevel(120)
finalizer:Hide()
local function TargetAlpha(g)
    local to
    for _, a in ipairs({ g:GetAnimations() }) do
        if a:GetObjectType() == "Alpha" and a.GetToAlpha then to = a:GetToAlpha() end
    end
    return to
end
finalizer:SetScript("OnUpdate", function(self)
    for g in pairs(keepPlaying) do
        if not g:IsPlaying() then
            keepPlaying[g] = nil
            local to, region = TargetAlpha(g), g:GetParent()
            -- if g.__euiKeepAlpha and region and to then region:SetAlpha(to) end
            to = g.__euiSetAlpha or to
            if g.__euiKeepAlpha and region and to then region:SetAlpha(to) end
            if region then pending[region] = true end
        end
    end
    for region in pairs(pending) do
        local busy = false
        for g in pairs(keepPlaying) do if g:GetParent() == region then busy = true end end
        if not busy then
            pending[region] = nil
            local kids = kidsOf[region]
            kidsOf[region] = nil
            if kids then for c, a in pairs(kids) do c:SetAlpha(a) end end
        end
    end
    if not next(keepPlaying) and not next(pending) then self:Hide() end
end)
-- 3.3.5a: retail sets the final alpha, then runs OnFinished, whose own SetAlpha (a fade-out's
-- restore after its hide) wins; the OnFinished wrapper does the same and the driver keeps the result
local function KeepPlay(g)
    if not g.__euiKeepAlpha then return end
    keepPlaying[g] = true
    g.__euiSetAlpha = nil
    local region = g:GetParent()
    if region and not kidsOf[region] then kidsOf[region] = SaveKids(region, {}) end
    local fn = g:GetScript("OnFinished")
    if fn and fn ~= g.__euiFinWrap then
        g.__euiFinWrap = function(self, ...)
            local region, to = self:GetParent(), TargetAlpha(self)
            if region and to then region:SetAlpha(to) end
            fn(self, ...)
            self.__euiSetAlpha = region and region:GetAlpha()
        end
        g:SetScript("OnFinished", g.__euiFinWrap)
    end
    finalizer:Show()
end
-- local function KeepStop(g) keepPlaying[g] = nil end
local function KeepStop(g)
    keepPlaying[g] = nil
    local region = g:GetParent()
    if region and kidsOf[region] then pending[region] = true; finalizer:Show() end
end
SetOwn(agMT, "SetToFinalAlpha", function(self, keep)
    self.__euiKeepAlpha = keep and true or false
    if keep and not self.__euiKeepAlphaHooked then
        self.__euiKeepAlphaHooked = true
        hooksecurefunc(self, "Play", KeepPlay)
        hooksecurefunc(self, "Stop", KeepStop)
    end
end)

for i = 1, #animMTs do
    local idx = animMTs[i]
    AddMissingOne(idx, "SetTarget", noop)
    AddMissingOne(idx, "SetChildKey", noop)
    AddMissingOne(idx, "SetTargetKey", noop)
    AddMissingOne(idx, "SetTargetName", noop)
    AddMissingOne(idx, "SetTargetParent", noop)
end

-- Alpha from/to on top of 3.3.5's relative SetChange.
local alphaMT = animByType.Alpha
if alphaMT and alphaMT.SetChange then
    local function Track(anim)
        if anim.__euiTracked then return end
        anim.__euiTracked = true
        SafeHook(anim, "OnPlay", function(a)
            local region = a:GetRegionParent()
            if region and a.__euiFrom then region:SetAlpha(a.__euiFrom) end
        end)
    end
    local function Update(anim)
        anim:SetChange((anim.__euiTo or 1) - (anim.__euiFrom or 0))
    end
    -- Path: 3.3.5 names it SetCurve("NONE" | "SMOOTH").
    AddMissingOne(animByType.Path, "SetCurveType", function(self, curve) self:SetCurve(curve) end)
    SetOwn(alphaMT, "SetFromAlpha", function(self, a) Track(self); self.__euiFrom = a; Update(self) end)
    SetOwn(alphaMT, "SetToAlpha", function(self, a) Track(self); self.__euiTo = a; Update(self) end)
    SetOwn(alphaMT, "GetFromAlpha", function(self) return self.__euiFrom or 0 end)
    SetOwn(alphaMT, "GetToAlpha", function(self) return self.__euiTo or 1 end)
end

local scaleMT = animByType.Scale
if scaleMT and scaleMT.SetScale then
    local function Update(anim)
        local fx, fy = anim.__euiFromX or 1, anim.__euiFromY or 1
        local tx, ty = anim.__euiToX or 1, anim.__euiToY or 1
        anim:SetScale(fx ~= 0 and tx / fx or tx, fy ~= 0 and ty / fy or ty)
    end
    local function From(self, x, y) self.__euiFromX, self.__euiFromY = x, y or x; Update(self) end
    local function To(self, x, y) self.__euiToX, self.__euiToY = x, y or x; Update(self) end
    AddMissingOne(scaleMT, "SetScaleFrom", From)
    AddMissingOne(scaleMT, "SetFromScale", From)
    AddMissingOne(scaleMT, "SetScaleTo", To)
    AddMissingOne(scaleMT, "SetToScale", To)
end

--------------------------------------------------------------------------------
--  GameTooltip
--------------------------------------------------------------------------------
local tt = byType.GameTooltip
AddMissingOne(tt, "SetSpellByID", function(self, id) self:SetHyperlink("spell:" .. id) end)
AddMissingOne(tt, "SetItemByID", function(self, id) self:SetHyperlink("item:" .. id) end)
-- 3.3.5a: a toy is its item, a mount its summon spell
AddMissingOne(tt, "SetToyByItemID", function(self, id) self:SetHyperlink("item:" .. id) end)
AddMissingOne(tt, "SetMountBySpellID", function(self, id) self:SetHyperlink("spell:" .. id) end)
AddMissingOne(tt, "AddInstructionLine", function(self, text) self:AddLine(text, 0.1, 1, 0.1) end)
AddMissingOne(tt, "AddNormalLine", function(self, text) self:AddLine(text, 1, 0.82, 0) end)
AddMissingOne(tt, "AddHighlightLine", function(self, text) self:AddLine(text, 1, 1, 1) end)
AddMissingOne(tt, "AddErrorLine", function(self, text) self:AddLine(text, 1, 0.1, 0.1) end)
AddMissingOne(tt, "GetTooltipData", retNil)

C.Def("GameTooltip_AddNormalLine", function(tip, text, wrap) tip:AddLine(text, 1, 0.82, 0, wrap) end)
C.Def("GameTooltip_AddHighlightLine", function(tip, text, wrap) tip:AddLine(text, 1, 1, 1, wrap) end)
C.Def("GameTooltip_AddInstructionLine", function(tip, text, wrap) tip:AddLine(text, 0.1, 1, 0.1, wrap) end)
C.Def("GameTooltip_AddErrorLine", function(tip, text, wrap) tip:AddLine(text, 1, 0.1, 0.1, wrap) end)
C.Def("GameTooltip_AddBlankLineToTooltip", function(tip) tip:AddLine(" ") end)
-- Retail CooldownFrame_Set(cd, start, duration, enable, ...) is 3.3.5's
-- CooldownFrame_SetTimer(cd, start, duration, enable) (Cooldown.lua).
C.Def("CooldownFrame_Set", function(frame, start, duration, enable)
    CooldownFrame_SetTimer(frame, start, duration, enable)
end)
C.DefMissing("GameTooltip_SetTitle", function(tip, text) tip:SetText(text, 1, 1, 1) end)

--------------------------------------------------------------------------------
--  CreateFrame (env-only)
--------------------------------------------------------------------------------
local nativeCreateFrame = CreateFrame

local TYPE_MAP = {
    ItemButton = "Button",
    AuraContainer = "Frame",
    EventFrame = "Frame",
    ModelScene = "Frame",
    CinematicModel = "PlayerModel",
    ContainedAlertFrame = "Frame",
    UnitPositionFrame = "Frame",
    FogOfWarFrame = "Frame",
    OffScreenFrame = "Frame",
    ArchaeologyDigSiteFrame = "Frame",
}

-- Retail templates with no 3.3.5 definition: dropped (false) or mapped.
local TEMPLATE_MAP = {
    BackdropTemplate = false,
    InsecureActionButtonTemplate = "SecureActionButtonTemplate",
    MainMenuFrameButtonTemplate = false,
    BankPanelPurchaseButtonScriptTemplate = false,
    ScrollingEditBoxTemplate = false,
    MagicButtonTemplate = "UIPanelButtonTemplate",
    CustomAuraContainerTemplate = false,
    CastingBarFrameStagePipTemplate = false,
    TooltipBackdropTemplate = false,
    SharedTooltipTemplate = "GameTooltipTemplate",
    TooltipBorderedFrameTemplate = false,
    DefaultPanelTemplate = false,
    ButtonFrameTemplate = false,
    SearchBoxTemplate = "InputBoxTemplate",
    UIPanelCloseButtonNoScripts = "UIPanelCloseButton",
    UIPanelScrollFrameTemplate = "UIPanelScrollFrameTemplate",
    ScrollBoxTemplate = false,
    WowScrollBoxList = false,
    MinimalScrollBar = false,
}
C.TEMPLATE_MAP = TEMPLATE_MAP

local templateCache = {}
local function FilterTemplates(spec)
    local cached = templateCache[spec]
    if cached ~= nil then return cached or nil end
    local out = {}
    for raw in spec:gmatch("[^,]+") do
        local name = (raw:gsub("^%s+", ""):gsub("%s+$", ""))
        local mapped = TEMPLATE_MAP[name]
        if mapped == nil then
            out[#out + 1] = name
        elseif mapped then
            out[#out + 1] = mapped
        end
    end
    local result = #out > 0 and table.concat(out, ",") or false
    templateCache[spec] = result
    return result or nil
end
C.FilterTemplates = FilterTemplates

-- Retail's ItemButton widget: a Button with the item-button methods. 3.3.5's
-- ItemButtonTemplate names its parts after the button ($parentIconTexture,
-- $parentCount, ...) and its SetItemButton* helpers find them by that name,
-- so an unnamed item button gets one; the parts are mirrored onto the retail
-- keys (icon, Count, Cooldown, ...).
local ITEM_BUTTON_KEYS = {
    icon = "IconTexture", Count = "Count", Stock = "Stock", NormalTexture = "NormalTexture",
    Cooldown = "Cooldown", IconQuestTexture = "IconQuestTexture",
}
local ITEM_BUTTON_METHODS = {
    SetItemButtonTexture = function(self, texture) SetItemButtonTexture(self, texture) end,
    SetItemButtonCount = function(self, count) SetItemButtonCount(self, count) end,
    SetItemButtonDesaturated = function(self, on) SetItemButtonDesaturated(self, on) end,
    SetItemButtonTextureVertexColor = function(self, r, g, b) SetItemButtonTextureVertexColor(self, r, g, b) end,
    -- Retail tints its IconBorder by quality; 3.3.5's template has none.
    SetItemButtonQuality = function(self, quality)
        local border = self.IconBorder
        if not border then return end
        if quality and quality > 1 then
            local r, g, b = GetItemQualityColor(quality)
            border:SetVertexColor(r, g, b)
            border:Show()
        else
            border:Hide()
        end
    end,
}
local itemButtonSerial = 0

C.Def("CreateFrame", function(frameType, name, parent, template, id)
    local isItemButton = frameType == "ItemButton"
    frameType = TYPE_MAP[frameType] or frameType
    if type(template) == "string" then template = FilterTemplates(template) end
    if isItemButton and not name and template then
        itemButtonSerial = itemButtonSerial + 1
        name = "EUIItemButton" .. itemButtonSerial
    end
    local f = nativeCreateFrame(frameType, name, parent, template)
    if isItemButton then
        for key, suffix in pairs(ITEM_BUTTON_KEYS) do
            if f[key] == nil and name then f[key] = _G[name .. suffix] end
        end
        for key, fn in pairs(ITEM_BUTTON_METHODS) do f[key] = fn end
    end
    -- 3.3.5 SetFrameLevel moves a frame by at most 128 levels per call, and a new
    -- frame starts at 0: a child of a level-129+ parent stays at 128, BELOW its
    -- parent (a ScrollFrame then draws its content under the parent's background).
    if type(parent) == "table" and parent.GetFrameLevel then
        local want, cur = parent:GetFrameLevel() + 1, f:GetFrameLevel()
        while cur < want do
            f:SetFrameLevel(want)
            local now = f:GetFrameLevel()
            if now == cur then break end
            cur = now
        end
    end
    if id and f.SetID then f:SetID(id) end
    if C.InstallEventShim then C.InstallEventShim(f) end
    C.GuardFrameAnims(f)
    return f
end)

--------------------------------------------------------------------------------
--  Group headers: retail headers list their unit buttons as header[1..n];
--  3.3.5 keeps them only in the "childN" attributes. Mirror them after every
--  update (the secure code never reads these keys, so nothing taints).
--------------------------------------------------------------------------------
local function MirrorChildren(header)
    local i = 1
    local child = header:GetAttribute("child1")
    while child do
        header[i] = child
        i = i + 1
        child = header:GetAttribute("child" .. i)
    end
end
hooksecurefunc("SecureGroupHeader_Update", MirrorChildren)
hooksecurefunc("SecureGroupPetHeader_Update", MirrorChildren)

--------------------------------------------------------------------------------
--  3.3.5 button templates name their children ($parentIcon, $parentCooldown ...)
--  but set no parentKeys; retail code reads btn.icon / btn.cooldown / btn.Count.
--  Mirrors the named children onto the retail keys (fills only what is missing).
--------------------------------------------------------------------------------
local BUTTON_KEYS = {
    icon = "Icon", Icon = "Icon", cooldown = "Cooldown", Count = "Count", HotKey = "HotKey",
    Name = "Name", Border = "Border", Flash = "Flash", AutoCastable = "AutoCastable",
    AutoCastShine = "Shine",
}
C.Def("MirrorButtonKeys", function(btn)
    local n = btn and btn:GetName()
    if not n then return btn end
    for key, suffix in pairs(BUTTON_KEYS) do
        if btn[key] == nil then btn[key] = _G[n .. suffix] end
    end
    if btn.NormalTexture == nil and btn.GetNormalTexture then btn.NormalTexture = btn:GetNormalTexture() end
    if btn.PushedTexture == nil and btn.GetPushedTexture then btn.PushedTexture = btn:GetPushedTexture() end
    if btn.HighlightTexture == nil and btn.GetHighlightTexture then btn.HighlightTexture = btn:GetHighlightTexture() end
    if btn.CheckedTexture == nil and btn.GetCheckedTexture then btn.CheckedTexture = btn:GetCheckedTexture() end
    -- No texture sublevels on 3.3.5: a slot backdrop created at BACKGROUND
    -- "-1" lands on the icon's own layer and covers it. BORDER is free in
    -- the 3.3.5 button templates (Flash is ARTWORK, Border OVERLAY).
    if btn.icon and btn.icon.SetDrawLayer then btn.icon:SetDrawLayer("BORDER") end
    return btn
end)

--------------------------------------------------------------------------------
--  Mouse motion and models (unit frame portraits)
--------------------------------------------------------------------------------
-- EnableMouseMotion (hover without click capture): 3.3.5 only has EnableMouse,
-- which also takes clicks. Turning it on enables the mouse; off leaves it.
AddMissing(frameMTs, "EnableMouseMotion", function(self, on) if on then self:EnableMouse(true) end end)

-- 3.3.5 models have SetCamera (0 = portrait / head, 1 = full body) and no
-- portrait zoom, camera distance, view translation or keep-on-hide.
do
    local models = { byType.Model, byType.PlayerModel, byType.DressUpModel }
    AddMissing(models, "SetPortraitZoom", function(self, z) self:SetCamera((z or 0) >= 0.5 and 0 or 1) end)
    AddMissing(models, "SetCamDistanceScale", C.noop)
    AddMissing(models, "SetViewTranslation", C.noop)
    AddMissing(models, "SetKeepModelOnHide", C.noop)
    AddMissing(models, "GetModelFileID", function(self)
        local m = self:GetModel()
        return type(m) == "string" and m ~= "" and m or nil
    end)
end

--------------------------------------------------------------------------------
--  SetToDefaults (Retail): an object's settings back to a new object's
--------------------------------------------------------------------------------
-- The options' frame pool (EllesmereUIOptions/EllesmereUI_FramePool.lua) resets
-- reused widgets with it and checks only what it does not cover. 3.3.5 has no
-- SetToDefaults: here each type's values are read once from a new probe of
-- that type and put back through the setters, where they differ. Not covered:
-- a button's font objects (SetNormalFontObject refuses nil on 3.3.5) and a
-- status bar's fill texture (its colour lives on that texture, reset with it).
do
    local unpack, abs = unpack, math.abs
    local FRAME = {
        { "IsClampedToScreen", "SetClampedToScreen" }, { "GetClampRectInsets", "SetClampRectInsets" },
        { "GetHitRectInsets", "SetHitRectInsets" }, { "IsMovable", "SetMovable" },
        { "IsResizable", "SetResizable" }, { "GetID", "SetID" }, { "IsToplevel", "SetToplevel" },
    }
    local BUTTON = {
        { "GetMotionScriptsWhileDisabled", "SetMotionScriptsWhileDisabled" },
        { "GetButtonState", "SetButtonState" }, { "GetPushedTextOffset", "SetPushedTextOffset" },
    }
    local TEXT = {
        { "GetJustifyH", "SetJustifyH" }, { "GetJustifyV", "SetJustifyV" }, { "GetSpacing", "SetSpacing" },
        { "GetTextColor", "SetTextColor" }, { "GetIndentedWordWrap", "SetIndentedWordWrap" },
    }
    local BY_TYPE = {
        Button = { FRAME, BUTTON },
        CheckButton = { FRAME, BUTTON, { { "GetChecked", "SetChecked" } } },
        EditBox = { FRAME, TEXT, {
            { "GetMaxLetters", "SetMaxLetters" }, { "GetMaxBytes", "SetMaxBytes" },
            { "IsNumeric", "SetNumeric" }, { "IsMultiLine", "SetMultiLine" },
            { "GetTextInsets", "SetTextInsets" }, { "IsCountInvisibleLetters", "SetCountInvisibleLetters" },
        } },
        ScrollFrame = { FRAME, { { "GetVerticalScroll", "SetVerticalScroll" },
            { "GetHorizontalScroll", "SetHorizontalScroll" } } },
        StatusBar = { FRAME, { { "GetOrientation", "SetOrientation" } } },
        Texture = { {
            { "GetTexture", "SetTexture" }, { "GetVertexColor", "SetVertexColor" },
            { "GetTexCoord", "SetTexCoord" }, { "IsDesaturated", "SetDesaturated" },
            { "GetBlendMode", "SetBlendMode" }, { "GetHorizTile", "SetHorizTile" },
            { "GetVertTile", "SetVertTile" },
        } },
        FontString = { TEXT, {
            { "GetShadowColor", "SetShadowColor" }, { "GetShadowOffset", "SetShadowOffset" },
            { "CanWordWrap", "SetWordWrap" }, { "CanNonSpaceWrap", "SetNonSpaceWrap" },
        } },
    }
    local function Probe(kind)
        if kind == "Texture" then return probeParent:CreateTexture() end
        if kind == "FontString" then return probeParent:CreateFontString() end
        local ok, f = pcall(CreateFrame, kind, nil, probeParent)
        if ok and f then f:Hide(); return f end
    end
    -- { n, values... } of a getter that did not fail
    local function Pack(ok, ...)
        if ok then return { select("#", ...), ... } end
    end
    -- kind -> { { get =, set =, vals = { n, values... } }, ... }, read once from the probe
    local lists = {}
    local function ListFor(obj)
        local kind = obj:GetObjectType()
        local list = lists[kind]
        if list then return list end
        list = {}
        local p = Probe(kind)
        local idx = p and MT(p)
        if idx then
            for _, part in ipairs(BY_TYPE[kind] or { FRAME }) do
                for _, pair in ipairs(part) do
                    local get, set = idx[pair[1]], idx[pair[2]]
                    local vals = get and set and Pack(pcall(get, p))
                    if vals then
                        list[#list + 1] = { get = get, set = set, vals = vals, text = pair[2] == "SetTextColor" }
                    end
                end
            end
        end
        lists[kind] = list
        return list
    end
    local function Same(x, y)
        if x == y or (not x and not y) then return true end   -- 1/nil and true/false flags
        if type(x) == "number" and type(y) == "number" then return abs(x - y) < 0.0001 end
        return x == true and y == 1 or x == 1 and y == true
    end
    local function Differs(vals, ...)
        for i = 1, vals[1] do
            if not Same(vals[i + 1], (select(i, ...))) then return true end
        end
        return false
    end
    -- Text colour: a font string takes its font object's colour until the first
    -- SetTextColor, which ends that for good (CSimpleFontString flag 0x4, set only
    -- by the constructor). So the colour is never written where it is already
    -- right, and one with a font object gets that object's colour.
    local nGetFontObject = fsMT.GetFontObject
    local function RestoreTextColor(self, d)
        local fo = self:GetObjectType() == "FontString" and nGetFontObject(self)
        if fo then
            local r, g, b, a = fo:GetTextColor()
            if Differs({ 4, r, g, b, a }, d.get(self)) then d.set(self, r, g, b, a) end
        elseif Differs(d.vals, d.get(self)) then
            d.set(self, unpack(d.vals, 2, d.vals[1] + 1))
        end
    end
    local function Restore(self)
        local list = ListFor(self)
        for i = 1, #list do
            local d = list[i]
            local vals = d.vals
            if d.text then
                pcall(RestoreTextColor, self, d)
            elseif Differs(vals, d.get(self)) then
                pcall(d.set, self, unpack(vals, 2, vals[1] + 1))
            end
        end
    end
    local function FrameDefaults(self)
        self:ClearAllPoints()
        self:SetAlpha(1)
        self:SetScale(1)
        Restore(self)
    end
    local function RegionDefaults(self)
        self:ClearAllPoints()
        self:SetAlpha(1)
        Restore(self)
    end
    for i = 1, #frameMTs do SetOwn(frameMTs[i], "SetToDefaults", FrameDefaults) end
    SetOwn(texMT, "SetToDefaults", RegionDefaults)
    SetOwn(fsMT, "SetToDefaults", RegionDefaults)
end

--------------------------------------------------------------------------------
--  AnimationGroup:Stop inside the group's own end
--------------------------------------------------------------------------------
-- 3.3.5 crashes there (2026-12-09, ACCESS_VIOLATION in CSimpleAnimGroup::Stop):
-- AdvanceLoopState has moved m_currentOrder past the last list when it runs the
-- group's OnUpdate/OnFinished, and Stop then reads m_animLists[count]. Retail
-- allows it, so ported code stops groups from end handlers (directly, or by a
-- reset or a settle the handler starts). Lua sees that state as a group that
-- plays while every animation of it is done (CSimpleAnim m_progressWithDelay;
-- a Play resets them all). Such a group ends this very frame anyway, so its
-- Stop is skipped. Also true in the last animation's own OnFinished, where
-- the skip is harmless the same way.
-- C.SafeStop(group) stops any group; C.GuardStop(group) gives one of ours that
-- Stop as its own method (the AnimationGroup method itself stays native).
do
    local nStop, nIsPlaying, nGetAnimations = agMT.Stop, agMT.IsPlaying, agMT.GetAnimations
    local function AllDone(...)
        local n = select("#", ...)
        if n == 0 then return false end
        for i = 1, n do
            if not (select(i, ...)):IsDone() then return false end
        end
        return true
    end
    local function SafeStop(g)
        if nIsPlaying(g) and AllDone(nGetAnimations(g)) then return end
        return nStop(g)
    end
    C.SafeStop = SafeStop
    -- Button:IsEnabled() pushes a NUMBER on 3.3.5a (1 / 0, decomp
    -- Script_IsEnabled): 0 is true in Lua, so `if b:IsEnabled()` holds for a
    -- disabled button too. Callers test through this.
    C.Enabled = function(b)
        local e = b:IsEnabled()
        return (e and e ~= 0) and true or false
    end
    local function GuardStop(g)
        if g then rawset(g, "Stop", SafeStop) end
        return g
    end
    C.GuardStop = GuardStop
    -- Every frame the env CreateFrame makes (never a protected one, as the
    -- event shim) makes its groups with the guarded Stop: an instance method,
    -- so Blizzard's frames and the widget method stay native. Groups made
    -- elsewhere (regions, XML frames) take C.GuardStop where they are made.
    local function GuardedCreateAG(self, ...)
        return GuardStop(getmetatable(self).__index.CreateAnimationGroup(self, ...))
    end
    C.GuardFrameAnims = function(f)
        if f.IsProtected and f:IsProtected() then return end
        rawset(f, "CreateAnimationGroup", GuardedCreateAG)
    end
end

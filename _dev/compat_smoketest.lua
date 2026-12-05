-- Minimal 3.3.5a API mock to smoke-test the EllesmereUI compat layer.
-- Run: lua _dev/compat_smoketest.lua EllesmereUI/Compat   (from the repo root)
local COMPAT = arg[1]

unpack = table.unpack
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
-- Stock 5.1 xpcall ignores extra args: emulate that so the shim is exercised.
local realXpcall = xpcall
xpcall = function(f, h) return realXpcall(f, h) end
function geterrorhandler() return function(e) print("ERRORHANDLER: " .. tostring(e)) end end
function securecall(f, ...) return pcall(f, ...) end
function debugprofilestop() return os.clock() * 1000 end

local now = 100
function GetTime() return now end
function GetBuildInfo() return "3.3.5", "12340", "Jun 24 2010", 30300 end

-- Widgets ------------------------------------------------------------------
local allFrames = {}
local function newMT(methods) return { __index = methods } end
local Base = {}
function Base:Show() self._shown = true end
function Base:Hide() self._shown = false end
function Base:IsShown() return self._shown end
function Base:SetWidth(w) self._w = w end
function Base:SetHeight(h) self._h = h end
function Base:GetWidth() return self._w or 0 end
function Base:GetHeight() return self._h or 0 end
function Base:SetAlpha(a) self._alpha = a end
function Base:GetParent() return self._parent end
function Base:GetName() return self._name end
function Base:SetPoint() end
function Base:SetAllPoints() end
function Base:GetEffectiveScale() return 1 end
function Base:EnableMouse(on) self._mouse = on end
function Base:IsMouseEnabled() return self._mouse end
function Base:EnableKeyboard(on) self._kb = on end
function Base:SetMinResize() end
function Base:SetMaxResize() end
function Base:GetMinResize() return 0, 0 end
function Base:GetMaxResize() return 0, 0 end
function Base:SetID(id) self._id = id end
function Base:IsProtected() return self._protected or false end
function Base:RegisterEvent(e) self._events[e] = true end
function Base:UnregisterEvent(e) self._events[e] = nil end
function Base:UnregisterAllEvents() wipe(self._events) end
function Base:IsEventRegistered(e) return self._events[e] or false end
function Base:SetScript(s, fn) self._scripts[s] = fn end
function Base:GetScript(s) return self._scripts[s] end
function Base:HookScript(s, fn)
    local prev = self._scripts[s]
    self._scripts[s] = prev and function(...) prev(...); fn(...) end or fn
end

local Tex = setmetatable({}, { __index = Base })
function Tex:SetTexture(...) self._tex = { ... } end
function Tex:SetTexCoord(...) self._coords = { ... } end
function Tex:SetGradient(...) self._grad = { "num", ... } end
function Tex:SetGradientAlpha(...) self._grad = { "alpha", ... } end
function Tex:SetDesaturated(d) self._desat = d end
function Tex:IsDesaturated() return self._desat end
function Tex:GetTexture() return self._tex and self._tex[1] end
local texMT = newMT(Tex)
local FS = setmetatable({}, { __index = Base })
function FS:GetStringWidth() return 42 end
local fsMT = newMT(FS)

local Anim = {}
function Anim:GetParent() return self._parent end
function Anim:GetRegionParent() return self._parent._parent end
function Anim:SetScript(s, fn) self._scripts[s] = fn end
function Anim:GetScript(s) return self._scripts[s] end
local Alpha = setmetatable({}, { __index = Anim })
function Alpha:SetChange(c) self._change = c end
local animMTs = { Animation = newMT(Anim), Alpha = newMT(Alpha), Scale = newMT(setmetatable({ SetScale = function() end }, { __index = Anim })),
    Translation = newMT(Anim), Rotation = newMT(Anim) }
local AG = {}
function AG:CreateAnimation(t)
    return setmetatable({ _parent = self, _scripts = {} }, animMTs[t] or animMTs.Animation)
end
function AG:GetParent() return self._parent end
function AG:SetScript(s, fn) self._scripts[s] = fn end
function AG:GetScript(s) return self._scripts[s] end
function AG:HookScript(s, fn) local p = self._scripts[s]; self._scripts[s] = p and function(...) p(...); fn(...) end or fn end
local agMT = newMT(AG)

function Base:CreateTexture() return setmetatable({ _parent = self }, texMT) end
function Base:CreateFontString() return setmetatable({ _parent = self }, fsMT) end
function Base:CreateAnimationGroup() return setmetatable({ _parent = self, _scripts = {} }, agMT) end

local typeMTs = {}
for _, t in ipairs({ "Frame", "Button", "CheckButton", "StatusBar", "Slider", "EditBox", "ScrollFrame",
    "Cooldown", "GameTooltip", "MessageFrame", "ScrollingMessageFrame", "SimpleHTML", "ColorSelect",
    "Model", "PlayerModel", "DressUpModel" }) do
    local m = setmetatable({}, { __index = Base })
    if t == "StatusBar" then function m:SetStatusBarColor(...) self._sbc = { ... } end end
    if t == "Cooldown" then function m:SetCooldown(s, d) self._cd = { s, d } end end
    if t == "Button" or t == "CheckButton" then function m:Enable() self._en = true end function m:Disable() self._en = false end end
    if t == "GameTooltip" then function m:SetHyperlink(l) self._link = l end function m:AddLine(...) end end
    typeMTs[t] = newMT(m)
end

local KNOWN_TEMPLATES = { SecureActionButtonTemplate = true, UIPanelButtonTemplate = true, CooldownFrameTemplate = true }
local createdWithTemplate = {}
function CreateFrame(ftype, name, parent, template)
    local mt = typeMTs[ftype]
    assert(mt, "CreateFrame: unknown frame type " .. tostring(ftype))
    if template then
        for t in template:gmatch("[^,]+") do
            assert(KNOWN_TEMPLATES[t], "Couldn't find inherited node: " .. t)
        end
    end
    local f = setmetatable({ _events = {}, _scripts = {}, _shown = true, _name = name, _parent = parent }, mt)
    allFrames[#allFrames + 1] = f
    createdWithTemplate[f] = template
    return f
end
UIParent = CreateFrame("Frame")

local function Fire(event, ...)
    for _, f in ipairs(allFrames) do
        if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
    end
end
local function Frame(dt)
    now = now + (dt or 0.016)
    for _, f in ipairs(allFrames) do
        if f._shown and f._scripts.OnUpdate then f._scripts.OnUpdate(f, dt or 0.016) end
    end
end

-- Game API -----------------------------------------------------------------
RAID_CLASS_COLORS = { MAGE = { r = 0.41, g = 0.8, b = 0.94 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Magier", WARRIOR = "Krieger" }
local roles = { player = { false, true, false } }
function UnitGroupRolesAssigned(u) local r = roles[u] or { false, false, false }; return r[1], r[2], r[3] end
function UnitClass() return "Magier", "MAGE" end
function GetActiveTalentGroup() return 1 end
function GetNumTalentTabs() return 3 end
local talentPts = { 5, 51, 15 }
function GetTalentTabInfo(i) return ({ "Arkan", "Feuer", "Frost" })[i], "icon" .. i, talentPts[i] end
function UnitHealth() return 30 end
function UnitHealthMax() return 120 end
function UnitPower(u, t) return 77 end
function UnitPowerMax() return 100 end
function GetComboPoints() return 3 end
function GetNumRaidMembers() return 0 end
function GetNumPartyMembers() return 2 end
function UnitIsPartyLeader() return true end
function GetSpellInfo(id) if id == 133 or id == "Feuerball" then return "Feuerball", "Rang 16", "Interface\\Icons\\Spell_Fire_FlameBolt", 400, false, 0, 3000, 0, 35 end end
function GetSpellLink() return "|cff71d5ff|Hspell:42833|h[Feuerball]|h|r" end
function GetSpellCooldown() return 100, 1.5, 1 end
function IsSpellInRange() return 1 end
function IsSpellKnown(id) return id == 133 end
function UnitAura(u, i, f)
    if f == "HELPFUL" and i == 1 then return "Arkane Intelligenz", "", "icon", 0, nil, 3600, 2000, "player", false, false, 42995 end
end
function GetContainerItemInfo(b, s) if s == 1 then return "tex", 5, nil, -1, nil, nil, "|cffffffff|Hitem:6948:0|h[Ruhestein]|h|r" end end
function GetItemInfo(i) return "Ruhestein", "link", 1, 1, 1, "Misc", "Junk", 1, "", "tex" end
function GetActionCooldown() return 0, 0, 1 end
function IsMounted() return false end
function UnitCastingInfo() return "Feuerball", "Rang 16", "Feuerball", "tex", 1000, 4000, false, 55, true end
function UnitChannelInfo() return "Blizzard", "Rang 1", "Blizzard", "tex2", 1000, 9000, false, false end

-- Load compat --------------------------------------------------------------
EUI_CLIENT_335 = true
for _, f in ipairs({ "Compat_Env.lua", "Compat_Lua.lua", "Compat_Widgets.lua", "Compat_Timer.lua", "Compat_Events.lua", "Compat_API.lua" }) do
    local chunk = assert(loadfile(COMPAT .. "/" .. f))
    chunk()
end
local E = EUI_ENV

-- Tests --------------------------------------------------------------------
local pass, fail = 0, 0
local function check(name, cond, extra)
    if cond then pass = pass + 1 else fail = fail + 1; print("FAIL: " .. name .. (extra and (" -> " .. tostring(extra)) or "")) end
end

-- isolation
check("env does not leak C_Timer into _G", rawget(_G, "C_Timer") == nil)
check("env sees C_Timer", E.C_Timer ~= nil)
check("_G UnitGroupRolesAssigned untouched", select(2, UnitGroupRolesAssigned("player")) == true)
check("env UnitGroupRolesAssigned retail shape", E.UnitGroupRolesAssigned("player") == "HEALER")
check("writes go to _G", (function() E.EUI_TEST_GLOBAL = 1; return rawget(_G, "EUI_TEST_GLOBAL") == 1 and rawget(E, "EUI_TEST_GLOBAL") == nil end)())

-- xpcall varargs
local okx, a, b = E.xpcall(function(x, y) return x + y, y end, print, 2, 3)
check("xpcall passes args", okx and a == 5 and b == 3, a)

-- timers
local ran = 0
E.C_Timer.After(0, function() ran = ran + 1 end)
check("After(0) not synchronous", ran == 0)
Frame(); check("After(0) runs next frame", ran == 1, ran)
local ticks = 0
local tk = E.C_Timer.NewTicker(0.1, function(t) ticks = ticks + 1 end, 3)
for _ = 1, 40 do Frame(0.05) end
check("ticker runs 3 times", ticks == 3, ticks)
local fired = false
local h = E.C_Timer.NewTimer(0.2, function() fired = true end)
h:Cancel(); for _ = 1, 20 do Frame(0.05) end
check("cancelled timer does not fire", not fired and h:IsCancelled())
local nested = 0
E.C_Timer.After(0, function() E.C_Timer.After(0, function() nested = nested + 1 end) end)
Frame(); check("nested timer not same frame", nested == 0); Frame(); check("nested timer next frame", nested == 1)
E.C_Timer.After(0, function() error("boom") end)
local after = false
E.C_Timer.After(0, function() after = true end)
Frame(); check("error in one timer does not stop others", after)

-- CreateFrame templates / types
local f1 = E.CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate, BackdropTemplate")
check("BackdropTemplate stripped", createdWithTemplate[f1] == "SecureActionButtonTemplate", createdWithTemplate[f1])
local f2 = E.CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
check("sole BackdropTemplate -> no template", createdWithTemplate[f2] == nil)
local f3 = E.CreateFrame("ItemButton", nil, UIParent)
check("ItemButton -> Button", getmetatable(f3) == typeMTs.Button)

-- events
local got = {}
local ef = E.CreateFrame("Frame")
ef:SetScript("OnEvent", function(self, event, ...) got[#got + 1] = { event, ... } end)
ef:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
check("alias registers real events", ef._events.UNIT_MANA and ef._events.UNIT_RAGE)
Fire("UNIT_MANA", "target")
check("unit filter blocks other units", #got == 0)
Fire("UNIT_MANA", "player")
check("alias payload", got[1] and got[1][1] == "UNIT_POWER_UPDATE" and got[1][2] == "player" and got[1][3] == "MANA", got[1] and got[1][1])
got = {}
ef:RegisterEvent("UNIT_HEALTH")
ef:RegisterEvent("UNIT_HEALTH_FREQUENT")
Fire("UNIT_HEALTH", "party1")
check("native + alias on same real event both fire", #got == 2, #got)
ef:UnregisterEvent("UNIT_HEALTH_FREQUENT")
check("real event kept while native sub remains", ef._events.UNIT_HEALTH == true)
ef:UnregisterEvent("UNIT_HEALTH")
check("real event dropped when last sub gone", ef._events.UNIT_HEALTH == nil)
got = {}
ef:RegisterEvent("GROUP_ROSTER_UPDATE")
Fire("RAID_ROSTER_UPDATE")
check("GROUP_ROSTER_UPDATE from RAID_ROSTER_UPDATE", got[1] and got[1][1] == "GROUP_ROSTER_UPDATE" and got[1][2] == nil)
got = {}
ef:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Feuerball", "Rang 16", 77, 42833)
check("spellcast payload retail shape", got[1] and got[1][2] == "player" and got[1][3] == 77 and got[1][4] == 42833)
got = {}
ef:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
Fire("COMBAT_LOG_EVENT_UNFILTERED", 123.4, "SPELL_DAMAGE", "0xSRC", "Src", 0x511, "0xDST", "Dst", 0xa48, 133, "Feuerball", 4, 900)
local ci = { E.CombatLogGetCurrentEventInfo() }
check("CLEU handler gets no args", got[1] and got[1][2] == nil)
check("CLEU info reshaped", ci[2] == "SPELL_DAMAGE" and ci[3] == false and ci[4] == "0xSRC" and ci[7] == 0 and ci[8] == "0xDST" and ci[11] == 0 and ci[12] == 133 and ci[15] == 900, table.concat({ tostring(ci[12]), tostring(ci[15]) }, ","))
got = {}
ef:RegisterEvent("UNIT_AURA")
Fire("UNIT_AURA", "player")
check("UNIT_AURA gets updateInfo.isFullUpdate", got[1] and got[1][3] and got[1][3].isFullUpdate == true)
ef:RegisterEvent("PLAYER_SOFT_ENEMY_CHANGED")
check("dropped event accepted and reported registered", ef:IsEventRegistered("PLAYER_SOFT_ENEMY_CHANGED"))
got = {}
ef:RegisterEvent("BAG_UPDATE_DELAYED")
ef:RegisterEvent("BAG_UPDATE")
Fire("BAG_UPDATE", 0); Fire("BAG_UPDATE", 1)
check("BAG_UPDATE passes through", #got == 2)
Frame()
local delayed = 0
for _, g in ipairs(got) do if g[1] == "BAG_UPDATE_DELAYED" then delayed = delayed + 1 end end
check("BAG_UPDATE_DELAYED once after burst", delayed == 1, delayed)
check("GetScript returns user handler", ef:GetScript("OnEvent") ~= nil and ef._scripts.OnEvent ~= ef:GetScript("OnEvent"))
ef:UnregisterAllEvents()
check("UnregisterAllEvents clears", next(ef._events) == nil)

-- protected frames untouched
local pf = CreateFrame("Button"); pf._protected = true
EUI_COMPAT.InstallEventShim(pf)
check("protected frame not shimmed", rawget(pf, "RegisterEvent") == nil)

-- PEW initial flag for every frame in the first dispatch
local pewA, pewB
local fa = E.CreateFrame("Frame"); fa:SetScript("OnEvent", function(_, _, i) pewA = i end); fa:RegisterEvent("PLAYER_ENTERING_WORLD")
local fb = E.CreateFrame("Frame"); fb:SetScript("OnEvent", function(_, _, i) pewB = i end); fb:RegisterEvent("PLAYER_ENTERING_WORLD")
Fire("PLAYER_ENTERING_WORLD")
check("PEW isInitialLogin true for all frames", pewA == true and pewB == true)
Frame(); Fire("PLAYER_ENTERING_WORLD")
check("later PEW isInitialLogin false", pewA == false)

-- widgets
local t = UIParent:CreateTexture()
t:SetColorTexture(1, 0, 0, 0.5)
check("SetColorTexture -> SetTexture rgba", t._tex[1] == 1 and t._tex[4] == 0.5)
t:SetGradient("VERTICAL", E.CreateColor(1, 0, 0, 1), E.CreateColor(0, 0, 1, 0.5))
check("SetGradient(color) -> SetGradientAlpha", t._grad[1] == "alpha" and t._grad[10] == 0.5)
t:SetGradient("VERTICAL", 1, 0, 0, 0, 0, 1)
check("SetGradient(numbers) untouched", t._grad[1] == "num")
t:SetShown(false); check("SetShown(false)", t._shown == false)
local sbar = E.CreateFrame("StatusBar")
sbar:SetReverseFill(true); check("SetReverseFill stored", sbar:GetReverseFill() == true)
local btn = E.CreateFrame("Button"); btn:SetEnabled(false); check("SetEnabled(false)", btn._en == false)
local cdf = E.CreateFrame("Cooldown"); cdf:SetHideCountdownNumbers(true); check("noCooldownCount", cdf.noCooldownCount == true)
local ag = UIParent:CreateAnimationGroup(); local al = ag:CreateAnimation("Alpha")
al:SetFromAlpha(0.2); al:SetToAlpha(1); check("Alpha from/to -> SetChange", math.abs(al._change - 0.8) < 1e-9)

-- API
check("spec = tree with most points", E.GetSpecialization() == 2)
local sid, sname, _, _, srole = E.GetSpecializationInfo(2)
check("spec info Fire mage", sid == 63 and sname == "Feuer" and srole == "DAMAGER", sid)
check("spec by id other class", select(2, E.GetSpecializationInfoByID(73)) == "Protection" and select(5, E.GetSpecializationInfoByID(73)) == "TANK")
check("UnitClass classID", select(3, E.UnitClass("player")) == 8)
check("class colour mixin", E.RAID_CLASS_COLORS.MAGE:WrapTextInColorCode("x"):find("^|cff") ~= nil and RAID_CLASS_COLORS.MAGE.GetRGB == nil)
check("UnitHealthPercent ScaleTo100", E.UnitHealthPercent("player", true, E.CurveConstants.ScaleTo100) == 25)
local cc = E.C_CurveUtil.CreateColorCurve(); cc:AddPoint(0, E.CreateColor(1, 0, 0)); cc:AddPoint(1, E.CreateColor(0, 1, 0))
local mid = cc:Evaluate(0.5); check("colour curve lerp", math.abs(mid.r - 0.5) < 1e-9 and math.abs(mid.g - 0.5) < 1e-9)
check("combo points via UnitPower", E.UnitPower("player", E.Enum.PowerType.ComboPoints) == 3)
check("retail power type -> 0", E.UnitPower("player", E.Enum.PowerType.Chi) == 0)
check("GetNumGroupMembers party", E.GetNumGroupMembers() == 3 and E.IsInGroup() and not E.IsInRaid())
local si = E.C_Spell.GetSpellInfo(133)
check("C_Spell.GetSpellInfo table", si and si.name == "Feuerball" and si.spellID == 133 and si.castTime == 3000)
check("C_Spell.GetSpellInfo by name gets id from link", E.C_Spell.GetSpellInfo("Feuerball").spellID == 42833)
local cd = E.C_Spell.GetSpellCooldown(133)
check("C_Spell.GetSpellCooldown table", cd and cd.duration == 1.5 and cd.isEnabled)
check("C_Spell.IsSpellInRange bool", E.C_Spell.IsSpellInRange(133, "target") == true)
check("C_Spell.GetSpellCharges nil", E.C_Spell.GetSpellCharges(133) == nil)
local ci2 = E.C_Container.GetContainerItemInfo(0, 1)
check("C_Container item info", ci2 and ci2.stackCount == 5 and ci2.itemID == 6948 and ci2.quality == 1)
check("C_Container empty slot nil", E.C_Container.GetContainerItemInfo(0, 2) == nil)
local ad = E.C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL")
check("aura data", ad and ad.spellId == 42995 and ad.isFromPlayerOrPlayerPet and ad.auraInstanceID == 1)
check("aura by instance id", E.C_UnitAuras.GetAuraDataByAuraInstanceID("player", 1).name == "Arkane Intelligenz")
check("player aura by spellID", E.C_UnitAuras.GetPlayerAuraBySpellID(42995) ~= nil)
check("retail feature stubs false", E.C_Garrison.IsOnGarrisonMap() == false and E.C_ChallengeMode.IsChallengeModeActive() == false)
check("issecretvalue false", E.issecretvalue(5) == false)
check("TruncateWhenZero", E.C_StringUtil.TruncateWhenZero(0) == "" and E.C_StringUtil.TruncateWhenZero(12) == "12")
check("BreakUpLargeNumbers", E.BreakUpLargeNumbers(1234567) == "1,234,567" and E.BreakUpLargeNumbers(-1234) == "-1,234", E.BreakUpLargeNumbers(1234567))
check("AbbreviateNumbers", E.AbbreviateNumbers(1500) == "1.5K" and E.AbbreviateNumbers(2000000) == "2M", E.AbbreviateNumbers(2000000))
check("no awesome detected", EUI_COMPAT.HAS_AWESOME == false and E.C_NamePlate.GetNamePlateForUnit("target") == nil)

local cn, _, ctex, cs, ce, _, cid, cni, csid = E.UnitCastingInfo("target")
check("UnitCastingInfo retail shape", cn == "Feuerball" and ctex == "tex" and cs == 1000 and ce == 4000 and cid == 55 and cni == true and csid == 42833)
local hn, _, htex, _, _, _, hni = E.UnitChannelInfo("target")
check("UnitChannelInfo retail shape", hn == "Blizzard" and htex == "tex2" and hni == false)
check("_G UnitCastingInfo untouched", select(2, UnitCastingInfo()) == "Rang 16")
print(("compat smoke test: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)

--------------------------------------------------------------------------------
--  Compat_HealPrediction.lua  (3.3.5a backport)
--
--  Retail heal prediction and absorbs on top of LibHealComm-4.0 (incoming
--  heals, shared between addons over the addon channel) and
--  SpecializedAbsorbs-1.0 (shield tracking from the combat log), the pair
--  WeakAuras-WotLK and ElvUI_ProjectZidras use:
--
--    UnitGetIncomingHeals(unit[, healer]), UnitGetTotalAbsorbs(unit),
--    UnitGetTotalHealAbsorbs(unit), CreateUnitHealPredictionCalculator(),
--    UnitGetDetailedHealPrediction(unit, healer, calc)
--
--  and the unit events UNIT_HEAL_PREDICTION, UNIT_ABSORB_AMOUNT_CHANGED and
--  UNIT_HEAL_ABSORB_AMOUNT_CHANGED, fired as synthetic events for every unit
--  token that currently shows the changed GUID.
--------------------------------------------------------------------------------
if not EUI_CLIENT_335 then return end
local C = EUI_COMPAT
local Def = C.Def

local HealComm = LibStub("LibHealComm-4.0", true)
local Absorbs = LibStub("SpecializedAbsorbs-1.0", true)
if not (HealComm and Absorbs) then return end

local UnitGUID, UnitHealth, UnitHealthMax = UnitGUID, UnitHealth, UnitHealthMax
local max, min, select, tonumber = math.max, math.min, select, tonumber
local CASTED = HealComm.CASTED_HEALS

--------------------------------------------------------------------------------
--  Amounts
--------------------------------------------------------------------------------
local function IncomingHeals(guid, healerGUID)
    local amount = tonumber((HealComm:GetHealAmount(guid, CASTED, nil, healerGUID)))
    if not amount then return 0 end
    return amount * (HealComm:GetHealModifier(guid) or 1)
end

local function TotalAbsorbs(guid)
    return max(0, tonumber((Absorbs.UnitTotal(guid))) or 0)
end

local function TotalHealAbsorbs(guid)
    return max(0, tonumber((Absorbs.UnitTotalHealAbsorbs(guid))) or 0)
end

Def("UnitGetIncomingHeals", function(unit, healer)
    local guid = unit and UnitGUID(unit)
    if not guid then return nil end
    local healerGUID = healer and UnitGUID(healer)
    if healer and not healerGUID then return nil end
    return IncomingHeals(guid, healerGUID)
end)

Def("UnitGetTotalAbsorbs", function(unit)
    local guid = unit and UnitGUID(unit)
    return guid and TotalAbsorbs(guid) or 0
end)

Def("UnitGetTotalHealAbsorbs", function(unit)
    local guid = unit and UnitGUID(unit)
    return guid and TotalHealAbsorbs(guid) or 0
end)

--------------------------------------------------------------------------------
--  Calculator (the retail UnitHealPredictionCalculator surface the suite uses)
--------------------------------------------------------------------------------
local Enum = EUI_ENV.Enum
Enum.UnitDamageAbsorbClampMode = Enum.UnitDamageAbsorbClampMode or { MaximumHealth = 0, MissingHealth = 1 }
Enum.UnitIncomingHealClampMode = Enum.UnitIncomingHealClampMode or { MaximumHealth = 0, MissingHealth = 1 }
Enum.UnitHealAbsorbClampMode = Enum.UnitHealAbsorbClampMode or { MaximumHealth = 0, CurrentHealth = 1 }
Enum.UnitHealAbsorbMode = Enum.UnitHealAbsorbMode or { Total = 0, ReducedByIncomingHeals = 1 }
local MAX_DEFAULT, MAX_WITH_ABSORBS = Enum.UnitMaximumHealthMode.Default, Enum.UnitMaximumHealthMode.WithAbsorbs
local DMG_MISSING = Enum.UnitDamageAbsorbClampMode.MissingHealth
local HEAL_MISSING = Enum.UnitIncomingHealClampMode.MissingHealth
local HA_REDUCED = Enum.UnitHealAbsorbMode.ReducedByIncomingHeals

local Calc = {}
Calc.__index = Calc

function Calc:SetMaximumHealthMode(m) self.maxMode = m end
function Calc:SetDamageAbsorbClampMode(m) self.dmgClamp = m end
function Calc:SetIncomingHealClampMode(m) self.healClamp = m end
function Calc:SetHealAbsorbClampMode(m) self.haClamp = m end
function Calc:SetHealAbsorbMode(m) self.haMode = m end

function Calc:GetCurrentHealth() return self.cur end
function Calc:GetMaximumHealth()
    if self.maxMode == MAX_WITH_ABSORBS then return max(self.max, self.cur + self.absorb) end
    return self.max
end
-- amount (clamped), clamped
function Calc:GetDamageAbsorbs()
    local cap = (self.dmgClamp == DMG_MISSING) and (self.max - self.cur) or self.max
    if cap < 0 then cap = 0 end
    return min(self.absorb, cap), self.absorb > cap
end
-- total, fromHealer, fromOthers (clamped)
function Calc:GetIncomingHeals()
    local mine, others = self.mine, self.others
    if self.haMode == HA_REDUCED and self.healAbsorb > 0 then
        local eat = min(self.healAbsorb, mine + others)
        local fromOthers = min(eat, others)
        others = others - fromOthers
        mine = mine - (eat - fromOthers)
    end
    local cap = (self.healClamp == HEAL_MISSING) and (self.max - self.cur) or self.max
    if cap < 0 then cap = 0 end
    local total = mine + others
    if total > cap then
        local scale = total > 0 and cap / total or 0
        mine, others, total = mine * scale, others * scale, cap
    end
    return total, mine, others
end
function Calc:GetHealAbsorbs() return self.healAbsorb end

Def("CreateUnitHealPredictionCalculator", function()
    return setmetatable({ maxMode = MAX_DEFAULT, cur = 0, max = 0, absorb = 0,
        healAbsorb = 0, mine = 0, others = 0 }, Calc)
end)

Def("UnitGetDetailedHealPrediction", function(unit, healer, calc)
    if not calc then return end
    local guid = unit and UnitGUID(unit)
    calc.cur = UnitHealth(unit) or 0
    calc.max = UnitHealthMax(unit) or 0
    if not guid then
        calc.absorb, calc.healAbsorb, calc.mine, calc.others = 0, 0, 0, 0
        return
    end
    calc.absorb = TotalAbsorbs(guid)
    calc.healAbsorb = TotalHealAbsorbs(guid)
    local healerGUID = healer and UnitGUID(healer)
    local all = IncomingHeals(guid)
    local mine = healerGUID and IncomingHeals(guid, healerGUID) or 0
    calc.mine, calc.others = mine, max(all - mine, 0)
end)

--------------------------------------------------------------------------------
--  Events: retail unit events, fired for every token showing the GUID
--------------------------------------------------------------------------------
local EV_HEAL, EV_ABS, EV_HABS = "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED"
for _, e in ipairs({ EV_HEAL, EV_ABS, EV_HABS }) do
    C.EVENT_DROP[e] = nil
    C.EVENT_SYNTH[e] = true
end

local UNITS = { "player", "pet", "target", "focus", "targettarget", "focustarget", "mouseover" }
for i = 1, 4 do UNITS[#UNITS + 1] = "party" .. i; UNITS[#UNITS + 1] = "partypet" .. i end
for i = 1, MAX_BOSS_FRAMES or 4 do UNITS[#UNITS + 1] = "boss" .. i end
for i = 1, 40 do UNITS[#UNITS + 1] = "raid" .. i end
local NUM_UNITS = #UNITS

local FireSynthetic, HasSubs = C.FireSynthetic, C.HasSyntheticSubs
local function FireFor(event, guid)
    if not guid or not HasSubs(event) then return end
    for i = 1, NUM_UNITS do
        local u = UNITS[i]
        if UnitGUID(u) == guid then FireSynthetic(event, u) end
    end
end

local bridge = {}
local function HealChanged(_, _, _, _, _, ...)
    for i = 1, select("#", ...) do FireFor(EV_HEAL, (select(i, ...))) end
end
local function HealGUIDChanged(_, guid) FireFor(EV_HEAL, guid) end
HealComm.RegisterCallback(bridge, "HealComm_HealStarted", HealChanged)
HealComm.RegisterCallback(bridge, "HealComm_HealUpdated", HealChanged)
HealComm.RegisterCallback(bridge, "HealComm_HealDelayed", HealChanged)
HealComm.RegisterCallback(bridge, "HealComm_HealStopped", HealChanged)
HealComm.RegisterCallback(bridge, "HealComm_ModifierChanged", HealGUIDChanged)
HealComm.RegisterCallback(bridge, "HealComm_GUIDDisappeared", HealGUIDChanged)

local function AbsorbChanged(_, guid)
    FireFor(EV_ABS, guid)
    FireFor(EV_HABS, guid)
end
Absorbs.RegisterUnitCallbacks(bridge, AbsorbChanged, AbsorbChanged)

--------------------------------------------------------------------------------
--  Compat_NamePlates.lua  (3.3.5a backport)
--
--  Nameplates without awesome_wotlk: a WorldFrame scan behind the interface
--  awesome_wotlk gives (C_NamePlate, nameplateN unit tokens, NAME_PLATE_*
--  events), so the Nameplates module runs on either.
--
--  A 3.3.5 plate is an unnamed WorldFrame child whose first region is the
--  threat flash texture. Each one found gets a token for its life
--  (nameplate1, nameplate2, ...); showing and hiding it are the unit's
--  ADDED and REMOVED. The client gives a plate no unit, so a token resolves to
--  a real unit only where one can be told: the target (its plate is the one
--  the client leaves at full alpha), the mouseover (its highlight shows), and
--  a group member, its pet, the focus, a boss or an arena opponent (by GUID or
--  name; an NPC's name must be unique among the shown plates and its health
--  match). Unit functions in the env take the tokens: a resolved one is asked
--  with its real unit, any other is answered from the plate (name, level,
--  health bar, reaction and class from the bar's color, classification and
--  raid icons, threat glow) and from what is known of its GUID.
--
--  A plate's GUID: its real unit's while resolved, kept after that while the
--  plate shows; a player's by name (names are unique), learned from units and
--  the combat log; a marked NPC's by the raid icon flags in the combat log.
--  With a GUID an unresolved plate keeps its auras (the last UnitAura scan of
--  that GUID, kept current by the combat log: durations and dispel types as
--  seen in earlier scans) and shows casts (SPELL_CAST_START with the spell's
--  base cast time; channels are not in the combat log's start events).
--
--  Unit events for a token: the plate's health bar reports its changes
--  (UNIT_HEALTH, UNIT_MAXHEALTH); a scan per frame reports threat, reaction
--  and name changes; client unit events for a resolved real unit are passed
--  on under the token; the combat log gives UNIT_AURA and UNIT_SPELLCAST_*.
--  All through C.FireUnitEvent, so they reach the suite's frames with the
--  usual unit filters and payload transforms.
--
--  Same model as ElvUI's 3.3.5 nameplates (WorldFrame children, bar color,
--  parent alpha, highlight region, GUID by name and raid icon).
--------------------------------------------------------------------------------
local C = EUI_COMPAT
if not C or C.HAS_AWESOME then return end
local env = EUI_ENV
local Def = C.Def

local select, pairs, ipairs, type, tonumber, wipe = select, pairs, ipairs, type, tonumber, wipe
local abs, floor = math.abs, math.floor
local find, gsub, match = string.find, string.gsub, string.match
local band = bit.band
local UnitExists, UnitName, UnitGUID, UnitIsPlayer = UnitExists, UnitName, UnitGUID, UnitIsPlayer
local UnitHealth, UnitHealthMax, UnitIsUnit, UnitAura = UnitHealth, UnitHealthMax, UnitIsUnit, UnitAura
local GetTime = GetTime
local WorldFrame = WorldFrame

local OVERLAY = "Interface\\TargetingFrame\\UI-TargetingFrame-Flash"

local ST = {}       -- [plate] = state
local byToken = {}  -- [token] = state
local shown = {}    -- [state] = true while its plate shows
local numKids, numPlates = 0, 0
local FireUnit = C.FireUnitEvent

--------------------------------------------------------------------------------
--  Reading a plate
--------------------------------------------------------------------------------
-- Class by bar color (enemy players with class colors on): RAID_CLASS_COLORS.
local function ClassOfColor(r, g, b)
    for file, c in pairs(RAID_CLASS_COLORS) do
        if abs(c.r - r) < 0.02 and abs(c.g - g) < 0.02 and abs(c.b - b) < 0.02 then return file end
    end
end

-- reaction (UnitReaction scale), isPlayer, class file, from the bar color:
-- green friendly NPC, blue friendly player, yellow neutral, red hostile,
-- grey tapped by others; anything else is a class-colored enemy player.
local function ReadReaction(st)
    local r, g, b = st.health:GetStatusBarColor()
    if r < 0.01 then
        if b < 0.01 and g > 0.99 then return 5, false end
        if b > 0.99 and g < 0.01 then return 5, true end
    elseif r > 0.99 then
        if b < 0.01 and g > 0.99 then return 4, false end
        if b < 0.01 and g < 0.01 then return 2, false end
    elseif r > 0.5 and r < 0.6 and g > 0.5 and g < 0.6 and b > 0.5 and b < 0.6 then
        return 1, false
    end
    return 2, true, ClassOfColor(r, g, b)
end

-- Threat status (UnitThreatSituation scale) from the glow; an enemy NPC whose
-- name is red is in combat with the player without aggro (0).
local function ReadThreat(st)
    local t = st.threat
    if t and t:IsShown() then
        local r, g, b = t:GetVertexColor()
        if r > 0 then
            if g > 0 then
                if b > 0 then return 1 end
                return 2
            end
            return 3
        end
    end
    if st.nameFS and not st.isPlayer and st.reaction and st.reaction <= 4 then
        local r, g = st.nameFS:GetTextColor()
        if r > 0.5 and g < 0.5 then return 0 end
    end
end

-- Raid icon index (1 star .. 8 skull) from the icon's texture coordinates on
-- UI-RaidTargetingIcons (four per row, a quarter each).
local function ReadRaidIcon(st)
    local t = st.raidIcon
    if not (t and t:IsShown()) then return nil end
    local ux, uy = t:GetTexCoord()
    local i = floor(uy * 4 + 0.5) * 4 + floor(ux * 4 + 0.5) + 1
    return (i >= 1 and i <= 8) and i or nil
end

local function Health(st) return st.health:GetValue() or 0 end
local function HealthMax(st) return select(2, st.health:GetMinMaxValues()) or 0 end

--------------------------------------------------------------------------------
--  Real units: target, mouseover, and the units with a fixed token (group
--  members and their pets, focus, bosses, arena opponents)
--------------------------------------------------------------------------------
local playerGUID = {}           -- [name] = GUID of a player (names are unique)
local iconGUID, iconName = {}, {} -- [raid icon] = GUID / name of the marked unit
local unitByGUID = {}           -- [GUID] = fixed unit token
local unitByName = {}           -- [name] = fixed unit token, false when two carry it
-- [name] = class file of a player seen as group member, target, mouseover or
-- focus (wish 2026-12-10): 3.3.5 colours friendly player plates by reaction
-- only, so an unresolved friendly plate knows its class from here. With
-- awesome_wotlk this file does not run: its real nameplate tokens answer
-- UnitClass themselves, this cache is the fallback without it.
local classByName = {}
local LearnClass   -- below: repaints shown plates of a newly learnt name

local function AddUnit(u)
    if not UnitExists(u) then return end
    local g, n = UnitGUID(u), UnitName(u)
    if g and not unitByGUID[g] then unitByGUID[g] = u end
    if not n then return end
    if UnitIsPlayer(u) and g then playerGUID[n] = g end
    if LearnClass then LearnClass(u, n) end
    local had = unitByName[n]
    if had == nil then
        unitByName[n] = u
    elseif had and UnitGUID(had) ~= g then
        unitByName[n] = false
    end
end

local function RebuildUnits()
    wipe(unitByGUID); wipe(unitByName)
    local n = GetNumRaidMembers()
    if n > 0 then
        for i = 1, n do AddUnit("raid" .. i) end
        for i = 1, n do AddUnit("raidpet" .. i) end
    else
        for i = 1, GetNumPartyMembers() do AddUnit("party" .. i) end
        for i = 1, GetNumPartyMembers() do AddUnit("partypet" .. i) end
    end
    AddUnit("pet")
    AddUnit("focus")
    for i = 1, 4 do AddUnit("boss" .. i) end
    for i = 1, 5 do AddUnit("arena" .. i) end
    for i = 1, 5 do AddUnit("arenapet" .. i) end
end

LearnClass = function(u, n)
    if not UnitIsPlayer(u) then return end
    n = n or UnitName(u)
    local _, file = UnitClass(u)
    if not (n and file) or classByName[n] == file then return end
    classByName[n] = file
    -- plates already shown under that name: their name colour follows now
    for st in pairs(shown) do
        if st.name == n and st.isPlayer then FireUnit("UNIT_NAME_UPDATE", st.token) end
    end
end

local function RealUnit(st)
    if st.isTarget then return "target" end
    if st.isMouse then return "mouseover" end
    return st.fixed
end

local function ShownNamed(name)
    local n = 0
    for st in pairs(shown) do
        if st.name == name then n = n + 1 end
    end
    return n
end

-- The fixed unit a plate shows: by its GUID, else by its name (an NPC's only
-- when no other shown plate has that name and the health agrees).
local function ResolveFixed(st)
    local name = st.name
    local g = st.guid or (st.isPlayer and name and playerGUID[name])
    if g and unitByGUID[g] then return unitByGUID[g] end
    local u = name and unitByName[name]
    if not u then return nil end
    if st.isPlayer then return u end
    if ShownNamed(name) ~= 1 then return nil end
    local mx, umx = HealthMax(st), UnitHealthMax(u)
    if mx <= 0 or umx <= 0 or abs(Health(st) / mx - UnitHealth(u) / umx) > 0.02 then return nil end
    return u
end

-- The plate's GUID: its real unit's (kept for the plate's life), a player's
-- by name, a marked NPC's by its raid icon.
local function PlateGUID(st)
    local real = RealUnit(st)
    if real then
        local g = UnitGUID(real)
        if g then st.guid = g end
        return g
    end
    if st.guid then return st.guid end
    local name = st.name
    if not name then return nil end
    if st.isPlayer and playerGUID[name] then
        st.guid = playerGUID[name]
        return st.guid
    end
    local i = ReadRaidIcon(st)
    if i and iconName[i] == name then return iconGUID[i] end
end

-- The name the client wrote: an addon's own text on the native name (the
-- friendly "80 | Name" form) is not the unit's name. The client writes from C,
-- so the SetText post-hook (Adopt) records only addon writes (2026-12-10: the
-- scan read "80 | 80 | ... | Jaina" back and re-showed the plate every pass).
local function NativeName(st)
    local t = st.nameFS and st.nameFS:GetText() or nil
    if t ~= nil and t == st.ownText then return st.name end
    return t
end

local function ResolveName(st)
    -- st.name = st.nameFS and st.nameFS:GetText() or nil
    st.name = NativeName(st)
    st.reaction, st.isPlayer, st.class = ReadReaction(st)
    st.fixed = ResolveFixed(st)
end

--------------------------------------------------------------------------------
--  Auras by GUID: the last UnitAura scan, kept current by the combat log
--------------------------------------------------------------------------------
local auraOf = {}    -- [GUID] = { seen = time, [i] = aura }
local learned = {}   -- [spellId] = { duration, dispelType } as last scanned

local function CasterOf(unit)
    if not unit then return nil end
    if UnitIsUnit(unit, "player") then return "player" end
    if UnitIsUnit(unit, "pet") then return "pet" end
end

local function Snapshot(unit)
    local g = UnitGUID(unit)
    if not g then return end
    local list = { seen = GetTime() }
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
        for i = 1, 40 do
            local name, _, icon, count, dtype, dur, exp, caster, steal, _, id = UnitAura(unit, i, filter)
            if not name then break end
            list[#list + 1] = { name = name, icon = icon, count = count or 0, dtype = dtype, dur = dur or 0,
                exp = exp or 0, caster = CasterOf(caster), src = caster and UnitGUID(caster), id = id,
                steal = steal, harmful = filter == "HARMFUL" }
            if id then learned[id] = { dur or 0, dtype } end
        end
    end
    auraOf[g] = list
end

-- The earliest expiry still to come, 0 when none.
local function NextExpiry(list, now)
    local t = 0
    for i = 1, #list do
        local e = list[i].exp
        if e > now and (t == 0 or e < t) then t = e end
    end
    return t
end

local function FireAura(st)
    local g = PlateGUID(st)
    local list = g and auraOf[g]
    st.auraCheck = list and NextExpiry(list, GetTime()) or 0
    FireUnit("UNIT_AURA", st.token)
end

local function AuraChanged(guid)
    for st in pairs(shown) do
        if not RealUnit(st) and PlateGUID(st) == guid then FireAura(st) end
    end
end

local function FindAura(list, id, src)
    for i = 1, #list do
        local a = list[i]
        if a.id == id and (not src or not a.src or a.src == src) then return i, a end
    end
end

local function AuraEvent(kind, src, dst, id, spellName, auraType, amount)
    local list = auraOf[dst]
    if not list then
        if kind == "remove" then return end
        list = {}
        auraOf[dst] = list
    end
    list.seen = GetTime()
    src = src ~= "" and src or nil
    local i, a = FindAura(list, id, src)
    if kind == "remove" then
        if i then table.remove(list, i) end
    elseif kind == "dose" then
        if a then a.count = amount or a.count end
    else
        local info = learned[id]
        local dur = info and info[1] or 0
        if not a then
            local _, _, icon = GetSpellInfo(id)
            local me, pet = UnitGUID("player"), UnitGUID("pet")
            a = { name = spellName, icon = icon, count = 0, dtype = info and info[2], dur = dur,
                  caster = (src and src == me) and "player" or (src and src == pet) and "pet" or nil,
                  src = src, id = id, harmful = auraType == "DEBUFF" }
            list[#list + 1] = a
        end
        a.dur = dur
        a.exp = dur > 0 and GetTime() + dur or 0
    end
    AuraChanged(dst)
end

-- UnitAura(token, index or name[, rank], filter) from the GUID's list. The
-- combat log tells HELPFUL, HARMFUL and PLAYER; any other filter token
-- (RAID, CANCELABLE, ...) matches nothing.
local function PlateAura(st, index, a2, a3, extra)
    local g = PlateGUID(st)
    local list = g and auraOf[g]
    if not list then return nil end
    local byName = type(index) == "string" and index
    local filter = (byName and a3 or a2) or "HELPFUL"
    if extra then filter = extra .. "|" .. filter end
    local harmful = find(filter, "HARMFUL") ~= nil
    local mine = find(filter, "PLAYER") ~= nil
    if match(gsub(gsub(gsub(filter, "HARMFUL", ""), "HELPFUL", ""), "PLAYER", ""), "%a") then return nil end
    local now, n = GetTime(), 0
    for i = 1, #list do
        local a = list[i]
        if a.harmful == harmful and (not mine or a.caster == "player") and (a.exp == 0 or a.exp > now) then
            n = n + 1
            if (byName and a.name == byName) or n == index then
                return a.name, "", a.icon, a.count, a.dtype, a.dur, a.exp, a.caster, a.steal, nil, a.id
            end
        end
    end
end

--------------------------------------------------------------------------------
--  Casts by GUID: SPELL_CAST_START to its end in the combat log
--------------------------------------------------------------------------------
local castOf = {}   -- [GUID] = { name, icon, s, e (ms), id, castID }
local castSeq = 0

local function CastEvent(guid, event, c)
    for st in pairs(shown) do
        if not RealUnit(st) and PlateGUID(st) == guid then
            FireUnit(event, st.token, c.name, "", c.castID)
        end
    end
end

local function EndCast(guid, event, id)
    local c = castOf[guid]
    if not c or (id and c.id ~= id) then return end
    castOf[guid] = nil
    if event ~= "UNIT_SPELLCAST_STOP" then CastEvent(guid, event, c) end
    CastEvent(guid, "UNIT_SPELLCAST_STOP", c)
end

local function PlateCast(st)
    local g = PlateGUID(st)
    local c = g and castOf[g]
    if not c or GetTime() * 1000 >= c.e then return nil end
    return c.name, c.name, c.icon, c.s, c.e, false, c.castID, false, c.id
end

--------------------------------------------------------------------------------
--  The combat log: GUIDs by name and raid icon, auras, casts
--------------------------------------------------------------------------------
local TYPE_PLAYER = 0x00000400
local RAIDTARGET1, RAIDTARGET_MASK = 0x00100000, 0x0FF00000

local function Learn(guid, name, flags)
    if not (guid and name and flags) or guid == "" then return end
    if band(flags, TYPE_PLAYER) > 0 then playerGUID[match(name, "^[^%-]+")] = guid end
    local m = band(flags, RAIDTARGET_MASK)
    if m > 0 then
        local i = 1
        while m > RAIDTARGET1 do m = m / 2; i = i + 1 end
        iconGUID[i], iconName[i] = guid, name
    end
end

local AURA = {
    SPELL_AURA_APPLIED = "apply", SPELL_AURA_REFRESH = "apply",
    SPELL_AURA_APPLIED_DOSE = "dose", SPELL_AURA_REMOVED_DOSE = "dose",
    SPELL_AURA_REMOVED = "remove", SPELL_AURA_BROKEN = "remove", SPELL_AURA_BROKEN_SPELL = "remove",
}

local function OnCombatLog(_, event, src, srcName, srcFlags, dst, dstName, dstFlags, id, spellName, _, auraType, amount)
    Learn(src, srcName, srcFlags)
    Learn(dst, dstName, dstFlags)
    local kind = AURA[event]
    if kind then
        if dst and dst ~= "" and id then AuraEvent(kind, src, dst, id, spellName, auraType, amount) end
    elseif event == "SPELL_CAST_START" then
        local name, _, icon, _, _, _, castTime = GetSpellInfo(id)
        if src and src ~= "" and name and castTime and castTime > 0 then
            castSeq = castSeq + 1
            local s = GetTime() * 1000
            local c = { name = name, icon = icon, s = s, e = s + castTime, id = id, castID = castSeq }
            castOf[src] = c
            CastEvent(src, "UNIT_SPELLCAST_START", c)
        end
    elseif event == "SPELL_CAST_SUCCESS" then
        EndCast(src, "UNIT_SPELLCAST_STOP", id)
    elseif event == "SPELL_CAST_FAILED" then
        EndCast(src, "UNIT_SPELLCAST_FAILED")
    elseif event == "SPELL_INTERRUPT" then
        EndCast(dst, "UNIT_SPELLCAST_INTERRUPTED")
    elseif event == "UNIT_DIED" or event == "UNIT_DESTROYED" then
        EndCast(dst, "UNIT_SPELLCAST_STOP")
        if auraOf[dst] then
            auraOf[dst] = nil
            AuraChanged(dst)
        end
    end
end

--------------------------------------------------------------------------------
--  Plate discovery, show and hide
--------------------------------------------------------------------------------
local REFRESH = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_THREAT_LIST_UPDATE",
    "UNIT_SPELLCAST_DELAYED", "UNIT_NAME_UPDATE" }
-- The plate's real unit came or went: what it answers changed wholesale.
local function Refresh(st)
    local real = RealUnit(st)
    if real then Snapshot(real) end
    PlateGUID(st)
    for i = 1, #REFRESH do FireUnit(REFRESH[i], st.token) end
    FireAura(st)
    FireUnit("RAID_TARGET_UPDATE")
end

local function SetReal(st, target, mouse)
    local before = RealUnit(st)
    st.isTarget, st.isMouse = target, mouse
    if RealUnit(st) ~= before then Refresh(st) end
end

local function OnShow(plate)
    local st = ST[plate]
    if not st or shown[st] then return end
    st.guid = nil
    shown[st] = true
    ResolveName(st)
    st.isTarget, st.isMouse = false, false
    st.threatStatus = ReadThreat(st)
    st.icon = ReadRaidIcon(st)
    st.auraCheck = 0
    C.FireSynthetic("NAME_PLATE_UNIT_ADDED", st.token)
end

local function OnHide(plate)
    local st = ST[plate]
    if not st or not shown[st] then return end
    C.FireSynthetic("NAME_PLATE_UNIT_REMOVED", st.token)
    shown[st] = nil
    st.isTarget, st.isMouse, st.fixed, st.guid = false, false, nil, nil
    st.ownText = nil
end

local function Adopt(plate)
    numPlates = numPlates + 1
    local health, cast = plate:GetChildren()
    local threat, _, _, _, _, highlight, name, level, boss, raidIcon, elite = plate:GetRegions()
    local st = { plate = plate, token = "nameplate" .. numPlates, health = health, cast = cast,
                 threat = threat, highlight = highlight, nameFS = name, levelFS = level,
                 boss = boss, raidIcon = raidIcon, elite = elite }
    ST[plate] = st
    byToken[st.token] = st
    plate.unit = st.token
    C.NativeUnitFrame(plate)
    health:HookScript("OnValueChanged", function()
        if shown[st] and not RealUnit(st) then FireUnit("UNIT_HEALTH", st.token) end
    end)
    health:HookScript("OnMinMaxChanged", function()
        if shown[st] and not RealUnit(st) then FireUnit("UNIT_MAXHEALTH", st.token) end
    end)
    if name then
        hooksecurefunc(name, "SetText", function(fs) st.ownText = fs:GetText() end)
    end
    plate:HookScript("OnShow", OnShow)
    plate:HookScript("OnHide", OnHide)
    C.FireSynthetic("NAME_PLATE_CREATED", plate)
    if plate:IsShown() then OnShow(plate) end
end

local function Scan(...)
    for i = numKids + 1, select("#", ...) do
        local f = select(i, ...)
        if not ST[f] and not f:GetName() then
            local region = f:GetRegions()
            if region and region.GetObjectType and region:GetObjectType() == "Texture"
                and region:GetTexture() == OVERLAY then
                Adopt(f)
            end
        end
    end
end

-- Group, focus, boss or arena units changed: each plate's fixed unit anew.
local function Reresolve()
    RebuildUnits()
    for st in pairs(shown) do
        local before = RealUnit(st)
        st.fixed = ResolveFixed(st)
        if RealUnit(st) ~= before then Refresh(st) end
    end
end

--------------------------------------------------------------------------------
--  The per-frame pass: new plates, target and mouseover, threat, reaction;
--  every tenth of a second raid icons and the ends of cached auras and casts
--------------------------------------------------------------------------------
-- Runs only while the Nameplates module is loaded: the pass gives every plate
-- full alpha, which Blizzard's own plates would otherwise keep dimmed.
local driver = CreateFrame("Frame")
driver:Hide()
driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent", function(self, _, name)
    if name == "EllesmereUINameplates" then
        self:UnregisterEvent("ADDON_LOADED")
        self:Show()
    end
end)

local slow, prune = 0, 0
local function SlowPass(now)
    local nowMS = now * 1000
    for g, c in pairs(castOf) do
        if nowMS > c.e + 300 then EndCast(g, "UNIT_SPELLCAST_STOP") end
    end
    for st in pairs(shown) do
        if not RealUnit(st) then
            local icon = ReadRaidIcon(st)
            if icon ~= st.icon then
                st.icon = icon
                FireUnit("RAID_TARGET_UPDATE")
            end
            if st.auraCheck > 0 and now >= st.auraCheck then FireAura(st) end
        end
    end
    -- GUIDs out of sight for five minutes: their auras are dropped.
    if now > prune then
        prune = now + 30
        for g, list in pairs(auraOf) do
            if now - (list.seen or 0) > 300 then auraOf[g] = nil end
        end
    end
end

driver:SetScript("OnUpdate", function(_, elapsed)
    local n = WorldFrame:GetNumChildren()
    if n ~= numKids then
        Scan(WorldFrame:GetChildren())
        numKids = n
    end
    local hasTarget = UnitExists("target")
    local hasMouse = UnitExists("mouseover")
    local targetName = hasTarget and UnitName("target")
    local renamed
    for st in pairs(shown) do
        local plate = st.plate
        -- The client dims every plate but the target's while there is one:
        -- read that, then give the plate full alpha (the suite fades its own).
        local a = plate:GetAlpha()
        if a < 1 then plate:SetAlpha(1) end
        -- A plate passed to another unit without hiding: removed and added
        -- (after this loop, which must not add to the table it walks).
        -- if st.nameFS and st.nameFS:GetText() ~= st.name then
        if st.nameFS and NativeName(st) ~= st.name then
            renamed = renamed or {}
            renamed[#renamed + 1] = plate
        end
        local isTarget = (hasTarget and a > 0.99 and st.name == targetName) and true or false
        local isMouse = (hasMouse and not isTarget and st.highlight and st.highlight:IsShown()) and true or false
        if isTarget ~= st.isTarget or isMouse ~= st.isMouse then SetReal(st, isTarget, isMouse) end
        if not RealUnit(st) then
            local reaction = ReadReaction(st)
            if reaction ~= st.reaction then
                ResolveName(st)
                FireUnit("UNIT_FACTION", st.token)
            end
            local status = ReadThreat(st)
            if status ~= st.threatStatus then
                st.threatStatus = status
                FireUnit("UNIT_THREAT_SITUATION_UPDATE", st.token)
                FireUnit("UNIT_THREAT_LIST_UPDATE", st.token)
            end
        end
    end
    if renamed then
        for i = 1, #renamed do
            OnHide(renamed[i])
            OnShow(renamed[i])
        end
    end
    slow = slow + (elapsed or 0)
    if slow >= 0.1 then
        slow = 0
        SlowPass(GetTime())
    end
end)

-- Client unit events for a resolved real unit, passed on under the token.
local FORWARD = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_AURA", "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS",
    "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
    "UNIT_TARGET", "UNIT_MANA", "UNIT_RAGE", "UNIT_ENERGY", "UNIT_RUNIC_POWER", "UNIT_DISPLAYPOWER",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE",
    "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}
-- Units whose auras are scanned on UNIT_AURA, for their plates after they
-- stop being that unit (group members' plates resolve to them for good).
local SNAPSHOT = { target = true, mouseover = true, focus = true }
for i = 1, 4 do SNAPSHOT["boss" .. i] = true end
for i = 1, 5 do SNAPSHOT["arena" .. i] = true end

local REBUILD = { PARTY_MEMBERS_CHANGED = true, RAID_ROSTER_UPDATE = true, UNIT_PET = true,
    PLAYER_FOCUS_CHANGED = true, INSTANCE_ENCOUNTER_ENGAGE_UNIT = true, ARENA_OPPONENT_UPDATE = true }

local watch = CreateFrame("Frame")
for i = 1, #FORWARD do watch:RegisterEvent(FORWARD[i]) end
for e in pairs(REBUILD) do watch:RegisterEvent(e) end
watch:RegisterEvent("PLAYER_TARGET_CHANGED")
watch:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
watch:RegisterEvent("PLAYER_ENTERING_WORLD")
watch:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
watch:SetScript("OnEvent", function(_, event, unit, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        OnCombatLog(unit, ...)
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- Before the suite's handlers (this frame registered first): the
        -- target's plate by name when only one shown plate carries it; the
        -- per-frame pass settles a tie by the client's alpha a frame later.
        local name = UnitExists("target") and UnitName("target")
        local hit, ties = nil, 0
        if name then
            Learn(UnitGUID("target"), name, UnitIsPlayer("target") and TYPE_PLAYER or 0)
            LearnClass("target", name)
            for st in pairs(shown) do
                if st.name == name then hit = st; ties = ties + 1 end
            end
        end
        for st in pairs(shown) do
            SetReal(st, ties == 1 and st == hit, (st.isMouse and st ~= hit) and true or false)
        end
        return
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        if UnitExists("mouseover") then
            Learn(UnitGUID("mouseover"), UnitName("mouseover"), UnitIsPlayer("mouseover") and TYPE_PLAYER or 0)
            LearnClass("mouseover")
            Snapshot("mouseover")
        end
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- wipe(auraOf); wipe(castOf); wipe(iconGUID); wipe(iconName)
        wipe(auraOf); wipe(castOf); wipe(iconGUID); wipe(iconName); wipe(playerGUID)   -- only here (login, reload, loading screens): the combat log refills it
        Reresolve()
        return
    elseif REBUILD[event] then
        Reresolve()
        return
    end
    if type(unit) ~= "string" then return end
    if event == "UNIT_AURA" and SNAPSHOT[unit] then Snapshot(unit) end
    for st in pairs(shown) do
        if RealUnit(st) == unit then FireUnit(event, st.token, ...) end
    end
end)

--------------------------------------------------------------------------------
--  C_NamePlate
--------------------------------------------------------------------------------
local NP = C.NS("C_NamePlate")
local list = {}
NP.GetNamePlates = function()
    wipe(list)
    for st in pairs(shown) do list[#list + 1] = st.plate end
    return list
end
NP.GetNamePlateForUnit = function(unit)
    if type(unit) ~= "string" then return nil end
    local st = byToken[unit]
    if st then return shown[st] and st.plate or nil end
    for s in pairs(shown) do
        local real = RealUnit(s)
        if real and (real == unit or UnitIsUnit(real, unit)) then return s.plate end
    end
end
NP.GetNamePlateByGUID = function(guid)
    if not guid then return nil end
    for s in pairs(shown) do
        if PlateGUID(s) == guid then return s.plate end
    end
end

--------------------------------------------------------------------------------
--  Unit functions that take the tokens
--------------------------------------------------------------------------------
-- The token's state while its plate shows.
local function Plate(u)
    local st = type(u) == "string" and byToken[u]
    return st and shown[st] and st or nil
end

-- One unit argument: a resolved token asks its real unit, an unresolved one
-- the plate (fromPlate), else what the client says about an unknown unit.
local function Wrap(name, fromPlate)
    local prev = env[name]
    if type(prev) ~= "function" then return end
    Def(name, function(u, ...)
        local st = Plate(u)
        if st then
            local real = RealUnit(st)
            if real then return prev(real, ...) end
            if fromPlate then return fromPlate(st, ...) end
        end
        return prev(u, ...)
    end)
end

-- Two unit arguments (UnitReaction("player", u) and the like): fromPlate gets
-- the plate's state and the other unit when one side is an unresolved token.
local function Wrap2(name, fromPlate)
    local prev = env[name]
    if type(prev) ~= "function" then return end
    Def(name, function(a, b, ...)
        local sa, sb = Plate(a), Plate(b)
        if sa then a = RealUnit(sa) or a end
        if sb then b = RealUnit(sb) or b end
        local pa = sa and a == sa.token
        local pb = sb and b == sb.token
        if (pa or pb) and fromPlate then
            if pa then return fromPlate(sa, b, ...) end
            return fromPlate(sb, a, ...)
        end
        return prev(a, b, ...)
    end)
end

local function IsPlayerUnit(u) return u == "player" or UnitIsUnit(u, "player") end

Wrap("UnitExists", function() return 1 end)
Wrap("UnitName", function(st) return st.name end)
Wrap("UnitHealth", Health)
Wrap("UnitHealthMax", HealthMax)
Wrap("UnitHealthPercent", function(st, _, curve)
    local mx = HealthMax(st)
    local p = mx > 0 and Health(st) / mx or 0
    if curve then return curve:Evaluate(p) end
    return p
end)
local function Level(st)
    if st.boss and st.boss:IsShown() then return -1 end
    return tonumber(st.levelFS and st.levelFS:GetText()) or -1
end
Wrap("UnitLevel", Level)
Wrap("UnitEffectiveLevel", Level)
Wrap("UnitClassification", function(st)
    if st.boss and st.boss:IsShown() then return "worldboss" end
    if st.elite and st.elite:IsShown() then return "elite" end
    return "normal"
end)
Wrap("UnitIsPlayer", function(st) return st.isPlayer and 1 or nil end)
Wrap("UnitPlayerControlled", function(st) return st.isPlayer and 1 or nil end)
Wrap("UnitClass", function(st)
    -- local file = st.class
    local file = st.class or (st.isPlayer and st.name and classByName[st.name])
    if not file then return nil end
    local loc = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file] or file
    return loc, file, C.CLASS_ID and C.CLASS_ID[file]
end)
-- Wrap("UnitClassBase", function(st) return st.class, st.class and C.CLASS_ID and C.CLASS_ID[st.class] end)
Wrap("UnitClassBase", function(st)
    local file = st.class or (st.isPlayer and st.name and classByName[st.name])
    return file, file and C.CLASS_ID and C.CLASS_ID[file]
end)
Wrap("UnitIsTapDenied", function(st) return st.reaction == 1 end)
Wrap("UnitIsDeadOrGhost", function(st) return Health(st) <= 0 and 1 or nil end)
Wrap("UnitIsDead", function(st) return Health(st) <= 0 and 1 or nil end)
Wrap("UnitAffectingCombat", function(st) return st.threatStatus ~= nil and 1 or nil end)
Wrap("UnitSelectionColor", function(st) return st.health:GetStatusBarColor() end)
Wrap("UnitGUID", PlateGUID)
Wrap("GetRaidTargetIndex", ReadRaidIcon)
Wrap("UnitAura", PlateAura)
Wrap("UnitBuff", function(st, i, a2, a3) return PlateAura(st, i, a2, a3, "HELPFUL") end)
Wrap("UnitDebuff", function(st, i, a2, a3) return PlateAura(st, i, a2, a3, "HARMFUL") end)
Wrap("UnitCastingInfo", PlateCast)
-- Asked of the real unit only (an unresolved token: the client's nil).
for _, name in pairs({ "UnitChannelInfo", "UnitPower", "UnitPowerMax", "UnitPowerType", "UnitIsPVP",
    "UnitFactionGroup", "UnitInRaid", "UnitInParty", "UnitIsConnected", "UnitIsAFK", "UnitIsDND",
    "UnitPVPName", "UnitGroupRolesAssigned", "UnitIsGroupLeader", "UnitRace", "UnitCreatureType",
    "UnitPlayerOrPetInRaid", "UnitPlayerOrPetInParty", "UnitIsInMyGuild", "UnitIsCharmed" }) do
    Wrap(name)
end

Wrap2("UnitIsUnit", function(st, other)
    local so = Plate(other)
    if so then return (so == st) and 1 or nil end
    -- A plate known by GUID is that unit (the target it was a moment ago).
    local g = PlateGUID(st)
    return (g and other and UnitGUID(other) == g) and 1 or nil
end)
Wrap2("UnitReaction", function(st, other)
    if IsPlayerUnit(other) then return st.reaction end
end)
Wrap2("UnitCanAttack", function(st, other)
    if IsPlayerUnit(other) then return st.reaction <= 4 and 1 or nil end
end)
Wrap2("UnitIsEnemy", function(st, other)
    if IsPlayerUnit(other) then return st.reaction <= 2 and 1 or nil end
end)
Wrap2("UnitIsFriend", function(st, other)
    if IsPlayerUnit(other) then return st.reaction >= 5 and 1 or nil end
end)
Wrap2("UnitCanAssist", function(st, other)
    if IsPlayerUnit(other) then return st.reaction >= 5 and 1 or nil end
end)
-- (unit, mob): the player's threat on the plate's mob.
Wrap2("UnitThreatSituation", function(st, other)
    if IsPlayerUnit(other) then return st.threatStatus end
end)
Wrap2("UnitDetailedThreatSituation", function(st, other)
    if not IsPlayerUnit(other) then return nil end
    local s = st.threatStatus
    if s == nil then return nil end
    return s == 3 and 1 or nil, s, nil, nil, nil
end)

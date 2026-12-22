if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-- 3.3.5a: grown out of the EllesmereUI-wotlk fork's Skada backend (reused with understyx's permission); API and events env-private
-------------------------------------------------------------------------------
--  SkadaAdapter.lua
--  C_DamageMeter and C_DeathRecap for WotLK 3.3.5a. The meter's own types come
--  from Compat\Recorder.lua. Skada, if it runs, adds its other modes as meter
--  types and Avoidable Damage Taken (its Fails); those read Skada's sets.
-------------------------------------------------------------------------------
local addonName, ns = ...
local EUI = EllesmereUI
local Rec = ns.Recorder

-- ---------------------------------------------------------------------------
--  Enums & Global Namespaces
-- ---------------------------------------------------------------------------
-- _G.Enum = _G.Enum or {}
local C = EUI_COMPAT

Enum.DamageMeterType = Enum.DamageMeterType or {
    DamageDone           = 1,
    HealingDone          = 2,
    DamageTaken          = 3,
    AvoidableDamageTaken = 4,
    EnemyDamageTaken     = 5,
    Interrupts           = 6,
    Dispels              = 7,
    Deaths               = 8,
}

Enum.DamageMeterSessionType = Enum.DamageMeterSessionType or {
    Current = 0,
    Overall = 1,
}

Enum.AddOnProfilerMetric = Enum.AddOnProfilerMetric or {
    LastTime    = 1,
    AverageTime = 2,
    PeakTime    = 3,
    Count       = 4,
}

-- _G.C_DamageMeter = _G.C_DamageMeter or {}
-- _G.C_DeathRecap  = _G.C_DeathRecap or {}
local C_DamageMeter, C_DeathRecap = {}, {}
C.Def("C_DamageMeter", C_DamageMeter)
C.Def("C_DeathRecap", C_DeathRecap)

local DT, ST = Enum.DamageMeterType, Enum.DamageMeterSessionType

-- Skada's modules the meter has as its own types (Fails is Avoidable Damage Taken)
local OWN_MODES = {
    ["Damage"] = true, ["Healing"] = true, ["Damage Taken"] = true, ["Fails"] = true,
    ["Enemy Damage Taken"] = true, ["Interrupts"] = true, ["Dispels"] = true, ["Deaths"] = true,
}
-- Public channels the Report menu leaves out.
ns.REPORT_IGNORED_CHANNELS = {
    ["Trade"] = true, ["General"] = true, ["LocalDefense"] = true,
    ["LookingForGroup"] = true, ["WorldDefense"] = true, ["GuildRecruitment"] = true,
}

-- ---------------------------------------------------------------------------
--  Spec Icon Lookup for WotLK 3.3.5
-- ---------------------------------------------------------------------------
local SPEC_ICONS = {
    -- Warrior
    [71]  = [[Interface\Icons\Ability_Warrior_SavageBlow]],       -- Arms
    [72]  = [[Interface\Icons\Ability_Warrior_InnerRage]],        -- Fury
    [73]  = [[Interface\Icons\Ability_Warrior_DefensiveStance]],  -- Protection
    -- Paladin
    [65]  = [[Interface\Icons\Spell_Holy_HolyBolt]],              -- Holy
    [66]  = [[Interface\Icons\Spell_Holy_DevotionAura]],          -- Protection
    [70]  = [[Interface\Icons\Spell_Holy_AuraOfLight]],           -- Retribution
    -- Hunter
    [253] = [[Interface\Icons\Ability_Hunter_BeastTaming]],       -- Beast Mastery
    [254] = [[Interface\Icons\Ability_Marksmanship]],             -- Marksmanship
    [255] = [[Interface\Icons\Ability_Hunter_SwiftStrike]],       -- Survival
    -- Rogue
    [259] = [[Interface\Icons\Ability_Rogue_Eviscerate]],         -- Assassination
    [260] = [[Interface\Icons\Ability_BackStab]],                 -- Combat
    [261] = [[Interface\Icons\Ability_Stealth]],                  -- Subtlety
    -- Priest
    [256] = [[Interface\Icons\Spell_Holy_PowerWordShield]],       -- Discipline
    [257] = [[Interface\Icons\Spell_Holy_GuardianSpirit]],        -- Holy
    [258] = [[Interface\Icons\Spell_Shadow_ShadowWordPain]],      -- Shadow
    -- Death Knight
    [250] = [[Interface\Icons\Spell_Deathknight_BloodPresence]],  -- Blood
    [251] = [[Interface\Icons\Spell_Deathknight_FrostPresence]],  -- Frost
    [252] = [[Interface\Icons\Spell_Deathknight_UnholyPresence]], -- Unholy
    -- Shaman
    [262] = [[Interface\Icons\Spell_Nature_Lightning]],           -- Elemental
    [263] = [[Interface\Icons\Spell_Nature_LightningShield]],     -- Enhancement
    [264] = [[Interface\Icons\Spell_Nature_MagicImmunity]],       -- Restoration
    -- Mage
    [62]  = [[Interface\Icons\Spell_Holy_MagicalSentry]],         -- Arcane
    [63]  = [[Interface\Icons\Spell_Fire_FireBolt02]],            -- Fire
    [64]  = [[Interface\Icons\Spell_Frost_FrostBolt02]],          -- Frost
    -- Warlock
    [265] = [[Interface\Icons\Spell_Shadow_DeathCoil]],           -- Affliction
    [266] = [[Interface\Icons\Spell_Shadow_Metamorphosis]],       -- Demonology
    [267] = [[Interface\Icons\Spell_Shadow_RainOfFire]],          -- Destruction
    -- Druid
    [102] = [[Interface\Icons\Spell_Nature_StarFall]],            -- Balance
    [103] = [[Interface\Icons\Ability_Racial_BearForm]],          -- Feral
    [104] = [[Interface\Icons\Ability_Racial_BearForm]],          -- Skada's own ID for Feral tanks
    [105] = [[Interface\Icons\Spell_Nature_HealingTouch]],        -- Restoration
}

local function ResolveSpecIcon(specID, classFilename)
    if specID and SPEC_ICONS[specID] then
        return SPEC_ICONS[specID]
    end
    if specID and EUI and EUI.Spec and EUI.Spec.GetInfoByID then
        local info = EUI.Spec:GetInfoByID(specID)
        if info and info.icon then return info.icon end
    end
    return nil
end

local function GetSkada()
    return _G.Skada
end

-- ---------------------------------------------------------------------------
--  Spell keys: a spell id, or "id.school[.suffix]" (Skada, and the recorder's pet spells)
-- ---------------------------------------------------------------------------
local function SplitSpellKey(spellKey)
    if type(spellKey) == "number" then return spellKey end
    local id, sch, sfx = strsplit(".", spellKey, 3)
    return tonumber(id), tonumber(sch), sfx
end

-- ---------------------------------------------------------------------------
--  Player Identity
--  Class: GetPlayerInfoByGUID, which answers for any player the client has seen.
--  Spec, best first:
--    1. Signature spells in this set: what they actually played in that fight,
--       needs no inspect, and stays right after a dual-spec swap.
--    2. Talents (local player, LibGroupTalents for the group).
--    4. The spec stored on the actor, for sets restored after a reload.
--    4. The spec Skada stored on the actor, for sets restored after a reload.
-- ---------------------------------------------------------------------------
-- Deep talents only, and only ones that show up in the combat log. Hunters have
-- no such spell for Beast Mastery, nor Warlocks for Demonology: those two rely on
-- talents.
local SPEC_SIGNATURE_SPELLS = {
    WARRIOR     = { [12294] = 71, [46924] = 71, [23881] = 72, [47498] = 73, [46968] = 73 },
    PALADIN     = { [20473] = 65, [53563] = 65, [31935] = 66, [35395] = 70, [53385] = 70 },
    HUNTER      = { [53209] = 254, [53301] = 255 },
    ROGUE       = { [1329] = 259, [51690] = 260, [16511] = 261 },
    PRIEST      = { [47540] = 256, [34861] = 257, [34914] = 258 },
    DEATHKNIGHT = { [45902] = 250, [49143] = 251, [49184] = 251, [55090] = 252 },
    SHAMAN      = { [51490] = 262, [17364] = 263, [61295] = 264, [974] = 264 },
    MAGE        = { [44425] = 62, [44457] = 63, [44572] = 64 },
    WARLOCK     = { [48181] = 265, [30108] = 265, [50769] = 267 },
    DRUID       = { [48505] = 102, [50516] = 102, [33876] = 103, [33878] = 103,
                    [48438] = 105, [18562] = 105 },
}

local SPELL_SCAN_INTERVAL = 5
local _signatureByName = {}                             -- classFile -> { spell name -> specID }
local _spellScans = setmetatable({}, { __mode = "k" })  -- actor -> { at, specID }
local _classByGUID = {}
local _specByGUID = {}

local function GetSignatureNames(classFilename)
    local names = _signatureByName[classFilename]
    if names then return names end
    local spells = SPEC_SIGNATURE_SPELLS[classFilename]
    if not spells then return nil end
    names = {}
    for spellID, specID in pairs(spells) do
        local name = GetSpellInfo(spellID)
        if name then names[name] = specID end
    end
    _signatureByName[classFilename] = names
    return names
end

-- Largest amount wins, so a mid-set respec resolves to the spec played most.
local function ScanSignatureSpells(spells, names, best)
    if not spells then return end
    for spellKey, spell in pairs(spells) do
        local spellID, _, suffix = SplitSpellKey(spellKey)
        -- A suffix marks pet damage ("Frostbolt (Mirror Image)")
        local name = spellID and not suffix and GetSpellInfo(math.abs(spellID))
        local specID = name and names[name]
        local amount = type(spell) == "table" and spell.amount or spell
        if specID and amount > best.amount then
            best.specID, best.amount = specID, amount
        end
    end
end

local function SpecFromActorSpells(actor, classFilename)
    local names = GetSignatureNames(classFilename)
    if not names then return nil end
    local scan = _spellScans[actor]
    local now = GetTime()
    if scan and now - scan.at < SPELL_SCAN_INTERVAL then return scan.specID end
    local best = { amount = 0 }
    ScanSignatureSpells(actor.damagespells, names, best)
    ScanSignatureSpells(actor.healspells, names, best)
    if not scan then
        scan = {}
        _spellScans[actor] = scan
    end
    scan.at, scan.specID = now, best.specID
    return best.specID
end

local function ResolveActorSpec(actor, classFilename)
    local specID = SpecFromActorSpells(actor, classFilename)
    if specID then actor.spec = specID; return specID end

    local guid = actor.id
    local detector = EUI and EUI.RoleDetector
    specID = detector and detector:GetSpecIDByGUID(guid, classFilename)
    if specID then
        _specByGUID[guid], actor.spec = specID, specID
        return specID
    end
    return (guid and _specByGUID[guid]) or actor.spec
end

local function ResolveActorSpecIcon(actor, classFilename)
    return ResolveSpecIcon(ResolveActorSpec(actor, classFilename), classFilename)
end

local function ClassFromGUID(guid)
    if type(guid) ~= "string" or string.sub(guid, 1, 2) ~= "0x" then return nil end
    local class = _classByGUID[guid]
    if class then return class end
    if not GetPlayerInfoByGUID then return nil end
    local _, playerClass = GetPlayerInfoByGUID(guid)
    if playerClass and playerClass ~= "" then
        _classByGUID[guid] = playerClass
        return playerClass
    end
    return nil
end

-- ---------------------------------------------------------------------------
--  Spell Data Resolution Helper (handles negative IDs for DoT/HoT, pets, suffixes)
-- ---------------------------------------------------------------------------
local function ResolveSpellData(spellKey, isHot)
    local Skada = GetSkada()
    local spellid, school, suffix = SplitSpellKey(spellKey)

    local rawID = spellid or 0
    local cleanID = math.abs(rawID)
    local isPeriodic = (rawID < 0)

    -- Get icon and base name
    local name, icon
    if Skada and Skada.spellnames and Skada.spellnames[rawID] then
        name = Skada.spellnames[rawID]
        icon = Skada.spellicons and Skada.spellicons[rawID]
    elseif Skada and Skada.Private and Skada.Private.SpellInfo then
        local n, _, ic = Skada.Private.SpellInfo(rawID)
        name, icon = n, ic
    end

    if not name or name == "" then
        if cleanID > 0 and C_Spell and C_Spell.GetSpellName then
            name = C_Spell.GetSpellName(cleanID)
        elseif cleanID > 0 and GetSpellInfo then
            name = GetSpellInfo(cleanID)
        end
    end

    if not icon and cleanID > 0 then
        if C_Spell and C_Spell.GetSpellTexture then
            icon = C_Spell.GetSpellTexture(cleanID)
        elseif GetSpellInfo then
            icon = select(3, GetSpellInfo(cleanID))
        end
    end

    -- Special fallbacks for WoW melee / auto shot / common IDs
    -- The environment's damage, melee and Auto Shot
    local env = type(spellKey) == "string" and _G["ACTION_ENVIRONMENTAL_DAMAGE_" .. spellKey]
    if env then
        name, icon = env, [[Interface\Icons\Spell_Fire_Fire]]
    elseif cleanID == 6603 then
        name, icon = ACTION_SWING, [[Interface\Icons\inv_sword_04]]
    elseif cleanID == 75 then
        name, icon = name or "Auto Shot", icon or [[Interface\Icons\inv_weapon_bow_07]]
    end

    if not name or name == "" then
        name = tostring(spellKey or "Unknown")
    end

    -- Suffix / Pet / Extra attacks handling (mimic Skada's Window:spell format)
    local L_DoT = (Skada and Skada.Locale and Skada.Locale["DoT"]) or "DoT"
    local L_HoT = (Skada and Skada.Locale and Skada.Locale["HoT"]) or "HoT"

    local label = name
    if tonumber(suffix) then
        local extraID = tonumber(suffix)
        local extraName = (Skada and Skada.spellnames and Skada.spellnames[extraID])
            or (cleanID > 0 and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(extraID))
            or (GetSpellInfo and GetSpellInfo(extraID))
            or tostring(extraID)
        label = string.format("%s (%s)", extraName, name)
    elseif suffix and suffix ~= "" then
        label = string.format("%s (%s)", name, suffix)
    end

    if isPeriodic and isHot ~= false then
        local tag = isHot and L_HoT or L_DoT
        label = string.format("%s (%s)", label, tag)
    end

    return cleanID, label, icon, school
end

-- ---------------------------------------------------------------------------
--  Death Recap Cache & C_DeathRecap Implementation
-- ---------------------------------------------------------------------------
local _deathRecaps = setmetatable({}, { __mode = "v" })
local _recapIDs = setmetatable({}, { __mode = "k" })
local _lastRecap = 0
-- One ID per death, not a new one on every refresh
local function RecapID(death)
    local id = _recapIDs[death]
    if not id then
        _lastRecap = _lastRecap + 1
        id = _lastRecap
        _deathRecaps[id], _recapIDs[death] = death, id
    end
    return id
end

function C_DeathRecap.GetRecapEvents(recapID)
    if not recapID or recapID <= 0 then return nil end
    local dlog = _deathRecaps[recapID]
    if not dlog or not dlog.log or #dlog.log == 0 then return nil end

    local events = {}
    for _, logEntry in ipairs(dlog.log) do
        local rawID = logEntry.id
        local isHeal = logEntry.amt and logEntry.amt > 0
        local sid, sname, sicon = ResolveSpellData(rawID, isHeal)

        local evType = isHeal and "SPELL_HEAL" or "SPELL_DAMAGE"
        if sid == 6603 then evType = "SWING_DAMAGE" end

        events[#events + 1] = {
            spellId   = sid,
            spellName = sname,
            icon      = sicon,
            event     = evType,
            currentHP = logEntry.hp or 0,
            amount    = math.abs(logEntry.amt or 0),
            overkill  = logEntry.ovk or 0,
            timestamp = logEntry.time or 0,
        }
    end

    return events
end

function C_DeathRecap.GetRecapMaxHealth(recapID)
    if not recapID or recapID <= 0 then return 1 end
    local dlog = _deathRecaps[recapID]
    return (dlog and dlog.hpm and dlog.hpm > 0) and dlog.hpm or 1
end

-- ---------------------------------------------------------------------------
--  Sets: the recorder's for the meter's own types, Skada's for its modes
-- ---------------------------------------------------------------------------
local function FromSkada(dmType)
    return dmType == DT.AvoidableDamageTaken or type(dmType) == "string"
end

-- Avoidable Damage Taken without Skada: the tooltip of its greyed-out entries
function ns.DMTypeMissing(dmType)
    if dmType == DT.AvoidableDamageTaken and not GetSkada() then
        return EUI.DisabledTooltip("the Skada addon")
    end
end

local function GetSet(dmType, sessionType, sessionID)
    if not FromSkada(dmType) then
        if sessionID then return Rec.Get(sessionID) end
        return sessionType == ST.Overall and Rec.Total() or Rec.Current()
    end
    local Skada = GetSkada()
    if not Skada then return nil end
    if sessionID then
        -- Skada's segment of the same fight
        local own, best, diff = Rec.Get(sessionID), nil, 10
        for _, set in ipairs(own and Skada.sets or {}) do
            local d = math.abs((set.starttime or 0) - own.starttime)
            if d < diff then best, diff = set, d end
        end
        return best
    end
    if sessionType == ST.Overall then return Skada.total end
    return Skada.current or Skada.last or (Skada.sets and Skada.sets[1])
end

local function GetSetDuration(dmType, set)
    if not FromSkada(dmType) then return Rec.Duration(set) end
    return set and (set.GetTime and set:GetTime() or set.time) or 0
end

local function ResolveClassFilename(actor, actorName)
    local guidClass = ClassFromGUID(actor.id)
    if guidClass then return guidClass end
    local c = actor.class
    if c and c ~= "" and c ~= "UNKNOWN" and c ~= "PLAYER" then
        return c
    end
    if actorName then
        local _, unitClass = UnitClass(actorName)
        if unitClass then return unitClass end
    end
    if actor.id and UnitExists(actor.id) then
        local _, unitClass = UnitClass(actor.id)
        if unitClass then return unitClass end
    end
    return actor.class or "UNKNOWN"
end

-- An actor's class and spec icon fields, shared by every row
local function IsLocal(actor, name)
    return actor.id == UnitGUID("player") or name == UnitName("player")
end

-- A creature GUID's entry (0xF13 creature, 0xF15 vehicle), nil for players
local function CreatureID(guid)
    if type(guid) == "string" and guid:find("^0xF1[35]") then return tonumber(guid:sub(7, 12), 16) end
end

local function FindActor(actors, guid, creatureID)
    if not actors then return nil end
    if guid and actors[guid] then return actors[guid] end
    for name, actor in pairs(actors) do
        actor.name = actor.name or name
        if guid and actor.id == guid or creatureID and CreatureID(actor.id) == creatureID then return actor end
    end
end

-- ---------------------------------------------------------------------------
--  Virtual Skada Window for generic mode execution
-- ---------------------------------------------------------------------------
local virtualWin = {
    dataset = {},
    metadata = {},
    history = {},
    selectedset = nil,
    db = {
        columns = {},
        showtotals = false,
    },
}

function virtualWin:GetSelectedSet()
    return self.selectedset
end

function virtualWin:show_actor(actor, set, strict)
    if not actor then return false end
    if self.class and actor.class ~= self.class then return false end
    if strict and actor.fake then return false end
    if strict and actor.enemy and not (set and set.arena) then return false end
    return true
end

function virtualWin:nr(index)
    local d = self.dataset[index]
    if d then
        wipe(d)
        return d
    end
    d = {}
    self.dataset[index] = d
    return d
end

function virtualWin:actor(d, actor, is_enemy, actorname)
    if type(d) == "number" then d = self:nr(d) end
    if not actor then return d end
    if type(actor) == "string" then
        d.id = actor
        d.label = actorname or actor
        return d
    end
    d.id = actor.id or actorname
    d.label = actorname or (actor.name) or "Unknown"
    if string.match(d.label, "^%<(.+)%>$") then
        d.class = "PET"
        return d
    end
    if is_enemy then
        d.class = actor.class or "ENEMY"
        d.role = actor.role
        d.spec = actor.spec
        return d
    end
    d.class = actor.class or "UNKNOWN"
    d.role = actor.role
    d.spec = actor.spec
    return d
end

function virtualWin:spell(d, spell, is_hot)
    if type(d) == "number" then d = self:nr(d) end
    if not spell then return d end
    d.id = spell
    local sid, sname, sicon, sschool = ResolveSpellData(spell, is_hot)
    d.spellid = sid
    d.spellschool = sschool
    d.icon = sicon
    d.label = sname
    return d
end

function virtualWin:color(d, set, is_enemy)
end

function virtualWin:reset()
    self.title = nil
    self.class = nil
    self.actorid = nil
    self.actorname = nil
    wipe(self.dataset)
    wipe(self.metadata)
end

local function FindSkadaMode(name)
    local Skada = GetSkada()
    for _, mode in ipairs(Skada and Skada.GetModes and Skada:GetModes() or {}) do
        if mode.moduleName == name then return mode end
    end
end

local function GetSkadaModes()
    local Skada = GetSkada()
    if not Skada or not Skada.GetModes then return {} end
    local rawModes = Skada:GetModes()
    local list = {}
    for _, m in ipairs(rawModes) do
        list[#list + 1] = {
            moduleName = m.moduleName,
            localeName = m.localeName or m.moduleName,
            category   = m.category or "Other",
            icon       = m.metadata and m.metadata.icon,
        }
    end
    return list
end

-- 3.3.5a port: Skada's other modes as meter types, keyed by module name like upstream's
-- WoW Forever "threat" (names, glyphs, home cards, saved types). Glyphs from the fork.
local SKADA_MEDIA = "Interface\\AddOns\\EllesmereUIDamageMeters\\Media\\"
local SKADA_MODE_ICONS = {
    ["DPS"]                    = "dm_skada_dps.tga",
    ["Damage Done By Spell"]   = "dm_skada_spell.tga",
    ["Damage Done By School"]  = "dm_skada_school.tga",
    ["Useful Damage"]          = "dm_skada_useful.tga",
    ["Overkill"]               = "dm_skada_overkill.tga",
    ["Absorbed Damage"]        = "dm_skada_absorbed.tga",
    ["Friendly Fire"]          = "dm_skada_friendlyfire.tga",
    ["Enemy Damage Done"]      = "dm_skada_enemydone.tga",
    ["My Spells"]              = "dm_skada_myspells.tga",
    ["Comparison"]             = "dm_skada_compare.tga",
    ["DTPS"]                   = "dm_skada_dtps.tga",
    ["Damage Taken By Spell"]  = "dm_skada_takenspell.tga",
    ["Avoidance & Mitigation"] = "dm_skada_avoidance.tga",
    ["Parry-Haste"]            = "dm_skada_parry.tga",
    ["HPS"]                    = "dm_skada_hps.tga",
    ["Healing Done By Spell"]  = "dm_skada_healspell.tga",
    ["Healing Taken"]          = "dm_skada_healtaken.tga",
    ["Overhealing"]            = "dm_skada_overheal.tga",
    ["Total Healing"]          = "dm_skada_totalheal.tga",
    ["Absorbs"]                = "dm_skada_absorbs.tga",
    ["Absorbs and Healing"]    = "dm_skada_absorbheal.tga",
    ["Enemy Healing Done"]     = "dm_skada_enemyheal.tga",
    ["Buffs"]                  = "dm_skada_buffs.tga",
    ["Debuffs"]                = "dm_skada_debuffs.tga",
    ["Enemy Buffs"]            = "dm_skada_enemybuffs.tga",
    ["Enemy Debuffs"]          = "dm_skada_enemydebuffs.tga",
    ["CC Done"]                = "dm_skada_ccdone.tga",
    ["CC Taken"]               = "dm_skada_cctaken.tga",
    ["CC Breaks"]              = "dm_skada_ccbreaks.tga",
    ["Activity"]               = "dm_skada_activity.tga",
    ["Threat"]                 = "dm_skada_threat.tga",
    ["Potions"]                = "dm_skada_potions.tga",
    ["Healthstones"]           = "dm_skada_healthstones.tga",
    ["Resurrects"]             = "dm_skada_resurrects.tga",
    ["Sunder Counter"]         = "dm_skada_sunder.tga",
    ["Resources"]              = "dm_skada_mana.tga",
    -- the fork's "Power gained: ..." keys name no Skada module
    ["Mana Restored"]          = "dm_skada_mana.tga",
    ["Rage Generated"]         = "dm_skada_rage.tga",
    ["Energy Generated"]       = "dm_skada_energy.tga",
    ["Runic Power Generated"]  = "dm_skada_runic.tga",
}
-- third-party Skada modules: their category's glyph
local SKADA_CATEGORY_ICONS = {
    ["Damage Done"]         = "dm_home_damage.tga",
    ["Damage Taken"]        = "dm_home_taken.tga",
    ["Absorbs and Healing"] = "dm_home_healing.tga",
    ["Buffs and Debuffs"]   = "dm_skada_buffs.tga",
    ["Crowd Control"]       = "dm_skada_ccdone.tga",
    ["Enemies"]             = "dm_home_enemytaken.tga",
    ["Resources"]           = "dm_skada_mana.tga",
}
ns.SKADA_MODE_CATEGORY = {}
-- Skada adds its modes on enable (its PLAYER_LOGIN runs first); the windows are built later.
local skadaModesBoot = CreateFrame("Frame")
skadaModesBoot:RegisterEvent("PLAYER_LOGIN")
skadaModesBoot:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    for _, m in ipairs(GetSkadaModes()) do
        local key = m.moduleName
        if key and not OWN_MODES[key] then
            ns._DM_TYPE_NAMES[key] = m.localeName
            ns._DM_TYPE_ICONS[key] = SKADA_MEDIA .. (SKADA_MODE_ICONS[key] or SKADA_CATEGORY_ICONS[m.category] or "dm_skada_other.tga")
            ns.SKADA_MODE_CATEGORY[key] = m.category
        end
    end
end)
-- Skada's modes for a menu, one submenu per Skada category; entry(label, dmType) makes an item (nil skips it).
function ns.DMSkadaModeItems(items, entry, cur)
    local cats, order = {}, {}
    for key, cat in pairs(ns.SKADA_MODE_CATEGORY) do
        local e = entry(ns._DM_TYPE_NAMES[key], key)
        if e then
            if not cats[cat] then cats[cat] = {}; order[#order + 1] = cat end
            cats[cat][#cats[cat] + 1] = e
        end
    end
    if #order == 0 then return end
    table.sort(order)
    items[#items + 1] = "---"
    for _, cat in ipairs(order) do
        table.sort(cats[cat], function(a, b) return a.text < b.text end)
        items[#items + 1] = { text = cat, isActive = ns.SKADA_MODE_CATEGORY[cur] == cat, children = cats[cat] }
    end
end

-- ---------------------------------------------------------------------------
--  Combat Session Builder (set -> C_DamageMeter structure)
-- ---------------------------------------------------------------------------
local TOTAL = {
    [DT.DamageDone] = "damage", [DT.DamageTaken] = "damaged", [DT.AvoidableDamageTaken] = "fail",
    [DT.Interrupts] = "interrupt", [DT.Dispels] = "dispel",
}
local SPELLS = {
    [DT.DamageDone] = "damagespells", [DT.HealingDone] = "healspells", [DT.DamageTaken] = "damagedspells",
    [DT.AvoidableDamageTaken] = "failspells", [DT.Interrupts] = "interruptspells", [DT.Dispels] = "dispelspells",
}
local function ByAmount(a, b) return a.totalAmount > b.totalAmount end

local function BuildCombatSources(set, dmType, sessionType)
    if not set or not set.actors then return {} end
    local Skada = GetSkada()
    local setTime = math.max(1, GetSetDuration(dmType, set))
    local playerGUID, playerName = UnitGUID("player"), UnitName("player")
    local sources = {}

    if dmType == DT.EnemyDamageTaken then
        for name, enemy in pairs(set.enemies) do
            sources[#sources + 1] = {
                name             = name,
                sourceGUID       = enemy.id,
                sourceCreatureID = CreatureID(enemy.id),
                classFilename    = enemy.class or "MONSTER",
                totalAmount      = enemy.damaged,
                amountPerSecond  = enemy.damaged / setTime,
                isLocalPlayer    = false,
            }
        end
        table.sort(sources, ByAmount)

    elseif dmType == DT.Deaths then
        for name, actor in pairs(set.actors) do
            local class = actor.deaths and ResolveClassFilename(actor, name)
            for _, death in ipairs(actor.deaths or {}) do
                sources[#sources + 1] = {
                    name             = name,
                    sourceGUID       = actor.id,
                    classFilename    = class,
                    specIconID       = ResolveActorSpecIcon(actor, class),
                    deathTimeSeconds = sessionType == ST.Overall and death.otime or death.time,
                    deathRecapID     = RecapID(death),
                    totalAmount      = 1,
                    amountPerSecond  = 0,
                    isLocalPlayer    = IsLocal(actor, name),
                }
            end
        end
        -- newest first like retail's API; the window turns the list around
        table.sort(sources, function(a, b) return a.deathTimeSeconds > b.deathTimeSeconds end)

    elseif type(dmType) == "number" then
        for name, actor in pairs(set.actors) do
            local amount
            if dmType == DT.HealingDone then amount = (actor.heal or 0) + (actor.absorb or 0)
            else amount = actor[TOTAL[dmType]] or 0 end
            if amount > 0 and not actor.enemy then
                local class = ResolveClassFilename(actor, name)
                sources[#sources + 1] = {
                    name            = name,
                    sourceGUID      = actor.id,
                    classFilename   = class,
                    specIconID      = ResolveActorSpecIcon(actor, class),
                    totalAmount     = amount,
                    amountPerSecond = amount / setTime,
                    isLocalPlayer   = IsLocal(actor, name),
                }
            end
        end
        table.sort(sources, ByAmount)

    else
        -- Run a Skada mode via the virtual window
        local mode = FindSkadaMode(dmType)
        if mode and mode.Update then
            virtualWin:reset()
            virtualWin.selectedset = set
            if mode.metadata then
                for k, v in pairs(mode.metadata) do
                    virtualWin.metadata[k] = v
                end
            end
            local ok = pcall(mode.Update, mode, virtualWin, set)
            if ok and virtualWin.dataset then
                for _, d in ipairs(virtualWin.dataset) do
                    if not d.ignore and (d.value or d.valuetext) then
                        local cFilename = d.class or "UNKNOWN"
                        local resolvedName = d.label or tostring(d.id or "Unknown")
                        local actor = set and set.actors and (set.actors[resolvedName] or (d.id and set.actors[d.id]))
                        if (not cFilename or cFilename == "UNKNOWN") and actor then
                            cFilename = ResolveClassFilename(actor, resolvedName)
                        end
                        if (not cFilename or cFilename == "UNKNOWN") and resolvedName then
                            local _, uClass = UnitClass(resolvedName)
                            if uClass then cFilename = uClass end
                        end

                        local specIcon = d.icon
                        if not specIcon then
                            if actor then specIcon = ResolveActorSpecIcon(actor, cFilename)
                            else specIcon = ResolveSpecIcon(d.spec, cFilename) end
                        end
                        local isLocal = (d.id == playerGUID) or (resolvedName == playerName) or (Skada and Skada.userGUID and d.id == Skada.userGUID)
                        local val = type(d.value) == "number" and d.value or 0
                        local aps = setTime > 0 and (val / setTime) or 0

                        sources[#sources + 1] = {
                            name            = resolvedName,
                            sourceGUID      = d.id or resolvedName,
                            classFilename   = cFilename,
                            specIconID      = specIcon,
                            totalAmount     = val,
                            amountPerSecond = aps,
                            formattedValue  = d.valuetext,
                            isLocalPlayer   = isLocal,
                            icon            = d.icon,
                            color           = d.color,
                        }
                    end
                end

                if not (mode.metadata and mode.metadata.ordersort) then
                    table.sort(sources, function(a, b) return a.totalAmount > b.totalAmount end)
                end
            end
        end
    end

    return sources
end

-- ---------------------------------------------------------------------------
--  Combat Session Source Breakdown Builder (Spells / Targets)
-- ---------------------------------------------------------------------------
local function BuildSourceBreakdown(set, dmType, guid, creatureID)
    if not set then return nil end
    local actor = FindActor(dmType == DT.EnemyDamageTaken and set.enemies or set.actors, guid, creatureID)
    if not actor and type(dmType) == "number" then return nil end

    local resolvedName = (actor and actor.name) or (guid and tostring(guid)) or "Unknown"
    local setTime = math.max(1, GetSetDuration(dmType, set))
    local combatSpells = {}
    local combatTargets = nil

    local function AddSpells(list, isHot)
        for key, amount in pairs(list or {}) do
            local sid, sname, sicon = ResolveSpellData(key, isHot)
            combatSpells[#combatSpells + 1] = {
                spellID            = sid,
                name               = sname,
                icon               = sicon,
                totalAmount        = amount,
                amountPerSecond    = amount / setTime,
                combatSpellDetails = {},
            }
        end
    end

    if dmType == DT.EnemyDamageTaken then
        -- For an enemy, breakdown shows the players that dealt damage to it
        for pName, amount in pairs(actor.sources) do
            local pActor = set.actors[pName]
            local pClass = pActor and ResolveClassFilename(pActor, pName)
            combatSpells[#combatSpells + 1] = {
                spellID            = 135274, -- Default melee/attack icon
                name               = pName,
                totalAmount        = amount,
                amountPerSecond    = amount / setTime,
                combatSpellDetails = {
                    unitName          = pName,
                    unitClassFilename = pClass,
                    specIconID        = pActor and ResolveActorSpecIcon(pActor, pClass),
                },
            }
        end
        table.sort(combatSpells, ByAmount)

    elseif type(dmType) == "number" then
        AddSpells(actor[SPELLS[dmType]], dmType == DT.HealingDone or nil)
        if dmType == DT.HealingDone then AddSpells(actor.absorbspells) end
        table.sort(combatSpells, ByAmount)
        if dmType == DT.DamageDone then
            combatTargets = {}
            for tName, total in pairs(actor.targets or {}) do
                combatTargets[#combatTargets + 1] = { name = tName, total = total, amountPerSecond = total / setTime }
            end
            table.sort(combatTargets, function(a, b) return a.total > b.total end)
        end

    else
        -- Generic mode subview (drilldown / click1)
        local mode = FindSkadaMode(dmType)
        if mode and mode.metadata and mode.metadata.click1 then
            local submode = mode.metadata.click1
            virtualWin:reset()
            virtualWin.selectedset = set
            if submode.metadata then
                for k, v in pairs(submode.metadata) do
                    virtualWin.metadata[k] = v
                end
            end
            local targetID = (actor and actor.id) or guid or resolvedName
            if submode.Enter then
                pcall(submode.Enter, submode, virtualWin, targetID, resolvedName)
            end
            if submode.Update then
                local ok = pcall(submode.Update, submode, virtualWin, set)
                if ok and virtualWin.dataset then
                    for _, d in ipairs(virtualWin.dataset) do
                        if not d.ignore and (d.value or d.valuetext) then
                            local sid = d.spellid or tonumber(d.id) or 0
                            local sname = d.label or tostring(d.id or "Unknown")
                            local val = type(d.value) == "number" and d.value or 0
                            local aps = setTime > 0 and (val / setTime) or 0
                            combatSpells[#combatSpells + 1] = {
                                spellID            = sid,
                                name               = sname,
                                totalAmount        = val,
                                amountPerSecond    = aps,
                                formattedValue     = d.valuetext,
                                icon               = d.icon,
                                combatSpellDetails = {
                                    unitName          = d.label,
                                    unitClassFilename = d.class,
                                    specIconID        = ResolveSpecIcon(d.spec, d.class) or d.icon,
                                },
                            }
                        end
                    end
                    table.sort(combatSpells, function(a, b) return a.totalAmount > b.totalAmount end)
                end
            end
        end
    end

    return {
        name          = resolvedName,
        sourceGUID    = (actor and actor.id) or guid,
        combatSpells  = combatSpells,
        combatTargets = combatTargets,
    }
end

-- ---------------------------------------------------------------------------
--  C_DamageMeter API Implementation
-- ---------------------------------------------------------------------------

function C_DamageMeter.GetSessionDurationSeconds(sessionType)
    return Rec.Duration(GetSet(nil, sessionType))
end

-- Oldest first, as on retail: the segment menu shows the end of the list
function C_DamageMeter.GetAvailableCombatSessions()
    local list = {}
    for i, set in ipairs(Rec.Sets()) do
        list[i] = {
            sessionID       = set.id,
            name            = set.name,
            durationSeconds = set.time,
            inProgress      = false,
            timestamp       = set.starttime,
        }
    end
    return list
end

local function Session(dmType, sessionType, sessionID)
    local set = GetSet(dmType, sessionType, sessionID)
    return {
        durationSeconds = GetSetDuration(dmType, set),
        combatSources   = BuildCombatSources(set, dmType, sessionType),
    }
end
function C_DamageMeter.GetCombatSessionFromType(sessionType, dmType) return Session(dmType, sessionType) end
function C_DamageMeter.GetCombatSessionFromID(sessionID, dmType) return Session(dmType, nil, sessionID) end
function C_DamageMeter.GetCombatSessionSourceFromType(sessionType, dmType, guid, creatureID)
    return BuildSourceBreakdown(GetSet(dmType, sessionType), dmType, guid, creatureID)
end
function C_DamageMeter.GetCombatSessionSourceFromID(sessionID, dmType, guid, creatureID)
    return BuildSourceBreakdown(GetSet(dmType, nil, sessionID), dmType, guid, creatureID)
end

function C_DamageMeter.ResetAllCombatSessions()
    Rec.Reset()
    local Skada = GetSkada()
    if Skada and Skada.Reset then Skada:Reset(true) end   -- its modes show in the same windows
    C.FireSynthetic("DAMAGE_METER_RESET")
end

-- ---------------------------------------------------------------------------
--  Report: a window's type and segment as chat lines
-- ---------------------------------------------------------------------------
function ns.DMReportLines(dmType, sessionType, sessionID, maxLines)
    local session = Session(dmType, sessionType, sessionID)
    local setName = sessionType == ST.Overall and not sessionID and EllesmereUI.L("Overall")
    if not setName then
        local own = sessionID and Rec.Get(sessionID) or not sessionID and Rec.Current()
        setName = own and own.name or EllesmereUI.L("Current")
    end
    local dur = session.durationSeconds
    local lines = { ("%s - %s (%d:%02d)"):format(EllesmereUI.L(ns._DM_TYPE_NAMES[dmType] or "Damage Done"), setName, dur / 60, dur % 60) }
    local sources = session.combatSources
    local total = 0
    for _, src in ipairs(sources) do total = total + src.totalAmount end
    -- the numbers behind each type's name, as its rows show them
    local n = #sources
    for i = 1, math.min(n, maxLines) do
        local src, value = sources[i], nil
        if dmType == DT.Deaths then
            src = sources[n + 1 - i]   -- first death first, as in the window
            value = ("%d:%02d"):format(src.deathTimeSeconds / 60, src.deathTimeSeconds % 60)
        elseif src.formattedValue then
            value = src.formattedValue
        elseif dmType == DT.Interrupts or dmType == DT.Dispels or dmType == DT.AvoidableDamageTaken then
            value = src.totalAmount
        else
            value = ("%s (%s, %.1f%%)"):format(ns._dmInternals.AbbrevNumber(src.totalAmount), ns._dmInternals.AbbrevNumber(src.amountPerSecond), 100 * src.totalAmount / total)
        end
        lines[#lines + 1] = i .. ". " .. src.name .. "  " .. value
    end
    return lines
end

function ns.DMReport(chan, chantype, ...)
    local lines = ns.DMReportLines(...)
    for i, line in ipairs(lines) do
        -- the server drops chat lines with colour codes
        lines[i] = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "")
    end
    if chan == "text" then
        EllesmereUI:ShowCopyPopup(EllesmereUI.L("Report"), "", table.concat(lines, "\n"))
        return
    end
    for i, line in ipairs(lines) do
        if chantype == "self" then
            DEFAULT_CHAT_FRAME:AddMessage(line)
        else
            -- spaced out: ten lines within a second mute the player (the server's chat flood limit)
            C_Timer.After((i - 1) * 0.15, function()
                if chantype == "whisper" then SendChatMessage(line, "WHISPER", nil, chan)
                elseif chantype == "channel" then SendChatMessage(line, "CHANNEL", nil, (GetChannelName(chan)))
                else SendChatMessage(line, chan:upper()) end
            end)
        end
    end
end

-- ---------------------------------------------------------------------------
--  Skada Window Suppression & Frame Creation Stub
-- ---------------------------------------------------------------------------
function ns.StubbedSkadaCreateWindow(self, name, db, display)
    -- Stub function: Prevent Skada from creating visual GUI frames / bargroups
    return nil
end

local function StubSkadaCreateWindow()
    local Skada = GetSkada()
    if not Skada then return end

    if not ns.OrigSkadaCreateWindow and Skada.CreateWindow and Skada.CreateWindow ~= ns.StubbedSkadaCreateWindow then
        ns.OrigSkadaCreateWindow = Skada.CreateWindow
    end

    Skada.CreateWindow = ns.StubbedSkadaCreateWindow

    -- Clean up and hide any windows that may already have been created
    if Skada.GetWindows then
        local windows = Skada:GetWindows()
        if windows and #windows > 0 then
            for i = #windows, 1, -1 do
                local win = windows[i]
                if win then
                    if win.Destroy then
                        pcall(win.Destroy, win)
                    elseif win.bargroup and win.bargroup.Hide then
                        pcall(win.bargroup.Hide, win.bargroup)
                    end
                end
                windows[i] = nil
            end
        end
    end
end

local function RestoreSkadaCreateWindow()
    local Skada = GetSkada()
    if not Skada then return end

    if ns.OrigSkadaCreateWindow then
        Skada.CreateWindow = ns.OrigSkadaCreateWindow
    end

    -- Re-create profile windows if Skada is loaded and has window configurations
    if Skada.data and Skada.data.profile and Skada.data.profile.windows then
        local wins = Skada.data.profile.windows
        for i = 1, #wins do
            local win = wins[i]
            if win and Skada.CreateWindow and Skada.CreateWindow ~= ns.StubbedSkadaCreateWindow then
                pcall(Skada.CreateWindow, Skada, win.name, win)
            end
        end
    end
end

function ns.ApplySkadaWindowVisibility()
    local Skada = GetSkada()
    if not Skada then return end

    -- local hideSkada = true
    -- if EllesmereUIDamageMetersDB and EllesmereUIDamageMetersDB.profile and EllesmereUIDamageMetersDB.profile.dm then
    --     if EllesmereUIDamageMetersDB.profile.dm.hideSkadaWindows ~= nil then
    --         hideSkada = (EllesmereUIDamageMetersDB.profile.dm.hideSkadaWindows == true)
    --     end
    -- end
    -- 3.3.5a port: the saved variable keeps profiles[name]; read the active profile through the module
    local hideSkada = not ns.EDM or ns.EDM.DB().hideSkadaWindows ~= false

    if hideSkada then
        StubSkadaCreateWindow()
    else
        RestoreSkadaCreateWindow()
    end
end

-- Immediately stub if Skada is already present when this file is evaluated
if _G.Skada and _G.Skada.CreateWindow then
    StubSkadaCreateWindow()
end

-- Initialization frame for Skada hooking and window management
local adapterInit = (EllesmereUI and EllesmereUI.SafeCreateFrame and EllesmereUI.SafeCreateFrame("Frame")) or (CreateFrame and CreateFrame("Frame"))
if adapterInit then
    adapterInit:RegisterEvent("ADDON_LOADED")
    adapterInit:RegisterEvent("PLAYER_LOGIN")
    adapterInit:RegisterEvent("PLAYER_ENTERING_WORLD")
    adapterInit:SetScript("OnEvent", function(self, event, arg1)
        if event == "ADDON_LOADED" and arg1 and type(arg1) == "string" and string.lower(arg1) ~= "skada" and string.lower(arg1) ~= "ellesmereuidamagemeters" then
            return
        end
        ns.ApplySkadaWindowVisibility()
    end)
end

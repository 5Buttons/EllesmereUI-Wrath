--------------------------------------------------------------------------------
--  Compat_API.lua  (3.3.5a backport)
--
--  Retail game API shapes on top of the 3.3.5 API, env-only:
--    Enum, C_Spell, C_SpellBook, C_Item, C_Container, C_AddOns, C_CVar,
--    C_UnitAuras / AuraUtil, C_ActionBar, C_CurveUtil + UnitHealthPercent,
--    specializations (mapped onto the three talent trees, real retail specIDs),
--    group / unit helpers, and "is this retail feature active" stubs that
--    answer false (garrison, housing, mythic+, pet battles, ...).
--
--  Rule: shim what has a real 3.3.5 equivalent or a safe constant answer.
--  Retail systems with no equivalent (cooldown viewer, damage meter, edit
--  mode, duration objects) stay nil so the suite's own feature checks
--  ("if C_X and C_X.Fn then") skip them. Bank tabs are the WoW Forever model:
--  the bank (-1) and its bag slots (5-11), see C_Bank below.
--------------------------------------------------------------------------------
if not EUI_CLIENT_335 then return end
local C = EUI_COMPAT
local Def, DefMissing, NS = C.Def, C.DefMissing, C.NS
local retFalse, retNil, retZero, noop = C.retFalse, C.retNil, C.retZero, C.noop

local type, tonumber, tostring, select, pairs, ipairs, pcall = type, tonumber, tostring, select, pairs, ipairs, pcall
local floor, max, min = math.floor, math.max, math.min
local match = string.match

local function Stub(nsName, fnName, fn)
    local ns = NS(nsName)
    if ns[fnName] == nil then ns[fnName] = fn end
end

--------------------------------------------------------------------------------
--  Enum
--------------------------------------------------------------------------------
-- Only values that mean something on 3.3.5. Power types use the 3.3.5
-- numbering (4 = Happiness); retail-only types keep their retail numbers and
-- UnitPower() below answers 0 for them. ComboPoints is a pseudo type routed
-- to GetComboPoints().
local COMBO = 104
local Enum = {
    PowerType = {
        HealthCost = -2, None = -1, Mana = 0, Rage = 1, Focus = 2, Energy = 3,
        Happiness = 4, Runes = 5, RunicPower = 6, ComboPoints = COMBO,
        SoulShards = 7, LunarPower = 8, HolyPower = 9, Alternate = 10, Maelstrom = 11,
        Chi = 12, Insanity = 13, ArcaneCharges = 16, Fury = 17, Pain = 18, Essence = 19,
    },
    LootMethod = { Freeforall = 0, Roundrobin = 1, Masterlooter = 2, Group = 3, Needbeforegreed = 4, Personal = 5 },
    ItemQuality = {
        Poor = 0, Common = 1, Uncommon = 2, Good = 2, Rare = 3, Superior = 3,
        Epic = 4, Legendary = 5, Artifact = 6, Heirloom = 7, WoWToken = 8,
    },
    ItemClass = {
        Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4, Reagent = 5,
        Projectile = 6, Tradegoods = 7, Recipe = 9, Quiver = 11, Questitem = 12,
        Key = 13, Miscellaneous = 15, Glyph = 16,
        Profession = 19, Housing = 20, -- retail only: no 3.3.5 item has them
    },
    ItemWeaponSubclass = {
        Axe1H = 0, Axe2H = 1, Bows = 2, Bow = 2, Guns = 3, Gun = 3, Mace1H = 4, Mace2H = 5,
        Polearm = 6, Sword1H = 7, Sword2H = 8, Staff = 10, Unarmed = 13, Generic = 14,
        Dagger = 15, Thrown = 16, Crossbow = 18, Wand = 19, Fishingpole = 20,
    },
    ItemArmorSubclass = {
        Generic = 0, Cloth = 1, Leather = 2, Mail = 3, Plate = 4, Shield = 6,
        Libram = 7, Idol = 8, Totem = 9, Sigil = 10,
        Cosmetic = 5, -- retail only: no 3.3.5 item has it
    },
    -- Retail binds past Quest never occur on 3.3.5 (BoA is a flag there, not a bind type).
    ItemBind = { None = 0, OnAcquire = 1, OnEquip = 2, OnUse = 3, Quest = 4,
        ToWoWAccount = 7, ToBnetAccount = 8, ToBnetAccountUntilEquipped = 9 },
    -- Character bank tabs as on WoW Forever: tab 1 is the bank, tabs 2-8 its bag slots.
    BagIndex = {
        Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4,
        Bank = -1, Keyring = -2, BankBag_1 = 5, BankBag_2 = 6, BankBag_3 = 7,
        BankBag_4 = 8, BankBag_5 = 9, BankBag_6 = 10, BankBag_7 = 11,
        CharacterBankTab_1 = -1, CharacterBankTab_2 = 5, CharacterBankTab_3 = 6, CharacterBankTab_4 = 7,
        CharacterBankTab_5 = 8, CharacterBankTab_6 = 9, CharacterBankTab_7 = 10, CharacterBankTab_8 = 11,
    },
    BankType = { Character = 0, Guild = 1, Account = 2 },
    -- Tab deposit filters (retail values); 3.3.5 bank bags have none.
    BagSlotFlags = { DisableAutoSort = 1, ClassEquipment = 2, ClassConsumables = 4, ClassProfessionGoods = 8,
        ClassJunk = 16, ClassQuestItems = 32, ExcludeJunkSell = 64, ClassReagents = 128 },
    StatusBarFillStyle = { Standard = 0, Center = 1, Reverse = 2, StandardNoRangeFill = 3 },
    SpellBookSpellBank = { Player = 0, Pet = 1 },
    SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
    NamePlateType = { Friendly = 0, Enemy = 1 },
    UnitMaximumHealthMode = { Default = 0, WithAbsorbs = 1 },
    LuaCurveType = { Linear = 0, Step = 1, Cosine = 2, Cubic = 3 },
    SummonStatus = { None = 0, Pending = 1, Accepted = 2, Declined = 3 },
    UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 },
    -- Internal to the backport: the interaction tracker (Compat_Events.lua)
    -- and C_PlayerInteractionManager use these, nothing else compares them.
    PlayerInteractionType = {
        None = 0, TradePartner = 1, Item = 2, Gossip = 3, QuestGiver = 4, Merchant = 5,
        TaxiNode = 6, Trainer = 7, Banker = 8, GuildBanker = 10, Registrar = 11,
        Vendor = 12, PetitionVendor = 13, GuildTabardVendor = 14, TalentMaster = 15,
        MailInfo = 17, Auctioneer = 21, StableMaster = 22,
        -- Retail-only interactions: never reported.
        AccountBanker = -68, CharacterBanker = -69, ItemUpgrade = -32,
    },
    TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Corpse = 3, Object = 4, Currency = 5,
        BattlePet = 6, UnitAura = 7, AzeriteEssence = 8, CompanionPet = 9, Mount = 10,
        PetAction = 11, Achievement = 12, EnhancedConduit = 13, EquipmentSet = 14,
        InstanceLock = 15, PvPBrawl = 16, RecipeRankInfo = 17, Totem = 18, Toy = 19,
        CorruptionCleanser = 20, MinimapMouseover = 21, Flyout = 22, Quest = 23,
        QuestPartyProgress = 24, Macro = 25, Debug = 26 },
    CompressionMethod = { Deflate = 0, Zlib = 1 },
    -- 10.x load-time constants; the widget calls that take them are no-ops
    -- or emulated per feature (RoundedCorners, ManaRegenSpark).
    UITextureSliceMode = { Stretched = 0, Tiled = 1 },
    StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 },
    StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 },
}
Def("Enum", Enum)

--------------------------------------------------------------------------------
--  Class data
--------------------------------------------------------------------------------
local CLASS_BY_ID = {
    [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST",
    [6] = "DEATHKNIGHT", [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID",
}
local CLASS_ID = {}
for id, file in pairs(CLASS_BY_ID) do CLASS_ID[file] = id end
C.CLASS_BY_ID, C.CLASS_ID = CLASS_BY_ID, CLASS_ID

local function ClassName(file)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]) or file
end

local nativeUnitClass = UnitClass
Def("UnitClass", function(unit)
    local name, file = nativeUnitClass(unit)
    return name, file, file and CLASS_ID[file]
end)
DefMissing("UnitClassBase", function(unit)
    local _, file = nativeUnitClass(unit)
    return file, file and CLASS_ID[file]
end)
DefMissing("GetNumClasses", function() return 11 end)
DefMissing("GetServerTime", function() return time() end)
-- 3.3.5a names the player/pet cast bars CastingBarFrame/PetCastingBarFrame; the
-- suppression helpers (EllesmereUI_SharedHelpers) look for the Retail name.
DefMissing("PlayerCastingBarFrame", CastingBarFrame)
-- Retail color/string globals the tooltip skin reads (values from Retail FrameXML).
DefMissing("PLAYER_FACTION_COLORS", { [0] = EUI_ENV.CreateColor(0.90, 0.05, 0.07), [1] = EUI_ENV.CreateColor(0.29, 0.33, 0.91) })
DefMissing("LIGHTGRAY_FONT_COLOR", EUI_ENV.CreateColor(0.6, 0.6, 0.6))
DefMissing("MAP_LEGEND_RARE", "Rare")
DefMissing("MAP_LEGEND_RAREELITE", "Rare Elite")
DefMissing("GetClassInfo", function(classID)
    local file = CLASS_BY_ID[classID]
    if not file then return nil end
    return ClassName(file), file, classID
end)
Stub("C_CreatureInfo", "GetClassInfo", function(classID)
    local file = CLASS_BY_ID[classID]
    if not file then return nil end
    return { className = ClassName(file), classFile = file, classID = classID }
end)
Stub("C_ClassColor", "GetClassColor", function(classFile) return EUI_ENV.RAID_CLASS_COLORS[classFile] end)
DefMissing("GetClassColor", function(classFile)
    local c = EUI_ENV.RAID_CLASS_COLORS[classFile]
    if not c then return 1, 1, 1, "ffffffff" end
    return c.r, c.g, c.b, c.colorStr
end)

--------------------------------------------------------------------------------
--  Specializations = talent trees (real retail specIDs)
--------------------------------------------------------------------------------
local SPEC_IDS = {
    WARRIOR = { 71, 72, 73 }, PALADIN = { 65, 66, 70 }, HUNTER = { 253, 254, 255 },
    ROGUE = { 259, 260, 261 }, PRIEST = { 256, 257, 258 }, DEATHKNIGHT = { 250, 251, 252 },
    SHAMAN = { 262, 263, 264 }, MAGE = { 62, 63, 64 }, WARLOCK = { 265, 266, 267 },
    DRUID = { 102, 103, 105 },
}
local SPEC_ROLE = {
    [73] = "TANK", [66] = "TANK", [250] = "TANK",
    [65] = "HEALER", [256] = "HEALER", [257] = "HEALER", [264] = "HEALER", [105] = "HEALER",
}
local SPEC_NAME_EN = {
    [71] = "Arms", [72] = "Fury", [73] = "Protection", [65] = "Holy", [66] = "Protection",
    [70] = "Retribution", [253] = "Beast Mastery", [254] = "Marksmanship", [255] = "Survival",
    [259] = "Assassination", [260] = "Combat", [261] = "Subtlety", [256] = "Discipline",
    [257] = "Holy", [258] = "Shadow", [250] = "Blood", [251] = "Frost", [252] = "Unholy",
    [262] = "Elemental", [263] = "Enhancement", [264] = "Restoration", [62] = "Arcane",
    [63] = "Fire", [64] = "Frost", [265] = "Affliction", [266] = "Demonology",
    [267] = "Destruction", [102] = "Balance", [103] = "Feral Combat", [105] = "Restoration",
}
local SPEC_CLASS = {}
for file, ids in pairs(SPEC_IDS) do for i, id in ipairs(ids) do SPEC_CLASS[id] = { file, i } end end
C.SPEC_IDS = SPEC_IDS

local function PlayerClassFile() local _, f = nativeUnitClass("player"); return f end

-- The tree with the most points in the active talent group; nil with no points.
local function GetSpecialization(isInspect, isPet, group)
    if isInspect or isPet then return nil end
    group = group or (GetActiveTalentGroup and GetActiveTalentGroup()) or 1
    local best, bestPts = nil, 0
    for i = 1, (GetNumTalentTabs() or 0) do
        local _, _, pts = GetTalentTabInfo(i, false, false, group)
        if pts and pts > bestPts then best, bestPts = i, pts end
    end
    return best
end

local function SpecInfoFor(file, index, ownClass)
    local ids = SPEC_IDS[file]
    local id = ids and ids[index]
    if not id then return nil end
    local name, icon
    if ownClass then
        local n, tex = GetTalentTabInfo(index)
        name, icon = n, tex
    end
    return id, name or SPEC_NAME_EN[id], "", icon or "Interface\\Icons\\INV_Misc_QuestionMark", SPEC_ROLE[id] or "DAMAGER"
end

Def("GetSpecialization", GetSpecialization)
Def("GetNumSpecializations", function() return GetNumTalentTabs() or 3 end)
Def("GetSpecializationInfo", function(index, isInspect, isPet)
    if isInspect or isPet then return nil end
    local id, name, desc, icon, role = SpecInfoFor(PlayerClassFile(), index, true)
    return id, name, desc, icon, role, nil
end)
Def("GetSpecializationRole", function(index)
    local _, _, _, _, role = SpecInfoFor(PlayerClassFile(), index, false)
    return role
end)
Def("GetSpecializationInfoByID", function(specID)
    local sc = SPEC_CLASS[specID]
    if not sc then return nil end
    local file, index = sc[1], sc[2]
    local id, name, desc, icon, role = SpecInfoFor(file, index, file == PlayerClassFile())
    return id, name, desc, icon, role, file, ClassName(file)
end)
Def("GetNumSpecializationsForClassID", function(classID) return CLASS_BY_ID[classID] and 3 or 0 end)
Def("GetSpecializationInfoForClassID", function(classID, index)
    local file = CLASS_BY_ID[classID]
    if not file then return nil end
    local id, name, desc, icon, role = SpecInfoFor(file, index, file == PlayerClassFile())
    return id, name, desc, icon, role, false, true
end)
Def("GetLootSpecialization", retZero)
Def("GetNumSpecGroups", function() return GetNumTalentGroups(false, false) end)
Def("SetLootSpecialization", noop)
do
    local SI = NS("C_SpecializationInfo")
    SI.GetSpecialization = GetSpecialization
    SI.GetSpecializationInfo = EUI_ENV.GetSpecializationInfo
    SI.GetNumSpecializationsForClassID = EUI_ENV.GetNumSpecializationsForClassID
    SI.CanPlayerUseTalentSpecUI = retFalse
    SI.IsInitialized = function() return true end
    SI.GetActiveSpecGroup = function() return GetActiveTalentGroup(false, false) end
end

--------------------------------------------------------------------------------
--  Group / unit helpers
--------------------------------------------------------------------------------
local function InRaid() return GetNumRaidMembers() > 0 end
local function InGroup() return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0 end
DefMissing("IsInRaid", InRaid)
DefMissing("IsInGroup", InGroup)
DefMissing("GetNumGroupMembers", function()
    local r = GetNumRaidMembers()
    if r > 0 then return r end
    local p = GetNumPartyMembers()
    return p > 0 and p + 1 or 0
end)
DefMissing("GetNumSubgroupMembers", function() return GetNumPartyMembers() end)

-- EventUtil.ContinueOnAddOnLoaded: run now if the addon is loaded, else on its ADDON_LOADED.
do
    local EU = NS("EventUtil")
    if not EU.ContinueOnAddOnLoaded then
        local waiting, watcher = {}, nil
        function EU.ContinueOnAddOnLoaded(addon, fn)
            if IsAddOnLoaded(addon) then fn(); return end
            local list = waiting[addon]
            if not list then list = {}; waiting[addon] = list end
            list[#list + 1] = fn
            if not watcher then
                watcher = CreateFrame("Frame")
                watcher:RegisterEvent("ADDON_LOADED")
                watcher:SetScript("OnEvent", function(_, _, name)
                    local fns = waiting[name]
                    if not fns then return end
                    waiting[name] = nil
                    for i = 1, #fns do fns[i]() end
                end)
            end
        end
    end
end

-- C_PetInfo (Classic): happiness and diet are native; WotLK has no loyalty.
-- 3.3.5 cannot ask which food a pet eats, so CanPetEatItem answers for every
-- Food & Drink item (the client refuses the rest when fed).
do
    local PI = NS("C_PetInfo")
    if not PI.GetPetHappiness then
        PI.GetPetHappiness = function() return GetPetHappiness() end
        PI.GetPetLoyalty = function() return nil end
        PI.GetPetFoodTypes = function() return { GetPetFoodTypes() } end
        local foodSub
        PI.CanPetEatItem = function(itemID)
            -- Consumable is auction class 4; its first subclass is Food & Drink.
            foodSub = foodSub or (GetAuctionItemSubClasses(4))
            local _, _, _, _, _, _, subType = GetItemInfo(itemID)
            return subType ~= nil and subType == foodSub
        end
    end
end

-- Shapeshift form IDs (Cata+). 3.3.5 only has the stance-bar index: warrior
-- stances sit in fixed order, other forms are recognised by their icon.
local WARRIOR_FORM_IDS = { 17, 18, 19 }   -- Battle, Defensive, Berserker
local FORM_ICONS = {
    { "ability_druid_catform", 1 },
    { "ability_druid_treeoflife", 2 },
    { "ability_druid_travelform", 3 },
    { "ability_druid_aquaticform", 4 },
    { "ability_racial_bearform", 5 },     -- 8 with Dire Bear Form known
    { "spell_nature_spiritwolf", 16 },
    { "ability_druid_flightform", 27 },   -- 29 with Swift Flight Form known
    { "spell_shadow_shadowform", 28 },
    { "ability_stealth", 30 },
    { "spell_nature_forceofnature", 31 },
}
DefMissing("GetShapeshiftFormID", function()
    local index = GetShapeshiftForm()
    if not index or index == 0 then return nil end
    if select(2, UnitClass("player")) == "WARRIOR" then return WARRIOR_FORM_IDS[index] end
    local icon = GetShapeshiftFormInfo(index)
    if type(icon) ~= "string" then return nil end
    icon = icon:lower()
    for i = 1, #FORM_ICONS do
        local e = FORM_ICONS[i]
        if icon:find(e[1], 1, true) then
            if e[2] == 5 and IsSpellKnown(9634) then return 8 end
            if e[2] == 27 and IsSpellKnown(40120) then return 29 end
            return e[2]
        end
    end
    return nil
end)

local function RaidRank(unit)
    if not InRaid() then return nil end
    for i = 1, GetNumRaidMembers() do
        if UnitIsUnit("raid" .. i, unit) then
            local _, rank = GetRaidRosterInfo(i)
            return rank
        end
    end
end
DefMissing("UnitIsGroupLeader", function(unit)
    if InRaid() then return RaidRank(unit) == 2 end
    return UnitIsPartyLeader(unit) and true or false
end)
DefMissing("UnitIsGroupAssistant", function(unit) return RaidRank(unit) == 1 end)
DefMissing("IsInInstance", IsInInstance)

-- Three booleans on 3.3.5, a role string on retail. Outside the dungeon finder
-- nobody has an assigned role, so the talent role from LibGroupTalents (the
-- WeakAuras-WotLK source) fills in: tank/healer as is, melee/caster as damage.
local nativeRoles = UnitGroupRolesAssigned
local LGT = LibStub("LibGroupTalents-1.0", true)
local LGT_ROLE = { tank = "TANK", healer = "HEALER", melee = "DAMAGER", caster = "DAMAGER" }
Def("UnitGroupRolesAssigned", function(unit)
    if nativeRoles then
        local tank, healer, dps = nativeRoles(unit)
        if tank then return "TANK" elseif healer then return "HEALER" elseif dps then return "DAMAGER" end
    end
    local role = LGT and unit and LGT:GetUnitRole(unit)
    return LGT_ROLE[role] or "NONE"
end)
-- PLAYER_ROLES_ASSIGNED also fires when a talent role changes.
C.EVENT_SYNTH.PLAYER_ROLES_ASSIGNED = true
do
    local function RolesChanged() C.FireSynthetic("PLAYER_ROLES_ASSIGNED") end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ROLES_ASSIGNED")
    f:SetScript("OnEvent", RolesChanged)
    if LGT then LGT.RegisterCallback(f, "LibGroupTalents_RoleChange", RolesChanged) end
end

--------------------------------------------------------------------------------
--  Incoming resurrection: a group member casting a rez spell, with the target
--  taken from <caster>target at cast start (the player: UNIT_SPELLCAST_SENT).
--  Fires INCOMING_RESURRECT_CHANGED(unit) for every group token on that GUID.
--------------------------------------------------------------------------------
do
    local REZ = {}
    for _, id in ipairs({ 2006, 2008, 7328, 50769, 20484, 61999 }) do
        local name = GetSpellInfo(id)
        if name then REZ[name] = true end
    end
    local casting, incoming, sentTarget = {}, {}, nil   -- casterGUID -> targetGUID; targetGUID -> count

    local EV = "INCOMING_RESURRECT_CHANGED"
    C.EVENT_DROP[EV] = nil
    C.EVENT_SYNTH[EV] = true
    local UNITS = { "player" }
    for i = 1, 4 do UNITS[#UNITS + 1] = "party" .. i end
    for i = 1, 40 do UNITS[#UNITS + 1] = "raid" .. i end
    local function Fire(guid)
        if not C.HasSyntheticSubs(EV) then return end
        for i = 1, #UNITS do
            if UnitGUID(UNITS[i]) == guid then C.FireSynthetic(EV, UNITS[i]) end
        end
    end
    local function Stop(caster)
        local t = casting[caster]
        if not t then return end
        casting[caster] = nil
        local n = (incoming[t] or 1) - 1
        incoming[t] = n > 0 and n or nil
        Fire(t)
    end

    local f = CreateFrame("Frame")
    f:RegisterEvent("UNIT_SPELLCAST_SENT")
    f:RegisterEvent("UNIT_SPELLCAST_START")
    f:RegisterEvent("UNIT_SPELLCAST_STOP")
    f:RegisterEvent("UNIT_SPELLCAST_FAILED")
    f:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
    f:SetScript("OnEvent", function(_, event, unit, spell, _, target)
        if not (unit and REZ[spell]) then return end
        if event == "UNIT_SPELLCAST_SENT" then sentTarget = target; return end
        if not (unit == "player" or unit:match("^party%d") or unit:match("^raid%d")) then return end
        local caster = UnitGUID(unit)
        if not caster then return end
        if event ~= "UNIT_SPELLCAST_START" then Stop(caster); return end
        local t
        if unit == "player" then
            for i = 1, #UNITS do
                if sentTarget and UnitName(UNITS[i]) == sentTarget then t = UnitGUID(UNITS[i]); break end
            end
        else
            t = UnitGUID(unit .. "target")
        end
        Stop(caster)
        if not t then return end
        casting[caster] = t
        incoming[t] = (incoming[t] or 0) + 1
        Fire(t)
    end)

    DefMissing("UnitHasIncomingResurrection", function(unit)
        local g = unit and UnitGUID(unit)
        return g and incoming[g] ~= nil or false
    end)
end

DefMissing("UnitIsTapDenied", function(unit)
    return UnitIsTapped(unit) and not UnitIsTappedByPlayer(unit) and not UnitIsTappedByAllThreatList(unit)
end)
DefMissing("UnitEffectiveLevel", function(unit) return UnitLevel(unit) end)
DefMissing("UnitInPartyIsAI", retFalse)
DefMissing("UnitIsMercenary", retFalse)
DefMissing("UnitIsWildBattlePet", retFalse)
DefMissing("UnitIsBattlePetCompanion", retFalse)
DefMissing("UnitBattlePetLevel", retZero)
DefMissing("UnitIsGameObject", retFalse)
DefMissing("UnitIsLieutenant", retFalse)
DefMissing("UnitIsBossMob", function(unit) return UnitClassification(unit) == "worldboss" end)
DefMissing("UnitFullName", function(unit) return UnitName(unit) end)
DefMissing("UnitStagger", retZero)
DefMissing("UnitShouldDisplayName", function() return true end)
DefMissing("UnitHasPowerType", function(unit, ptype) return UnitPowerType(unit) == ptype end)
DefMissing("UnitTokenFromGUID", function(guid)
    if not guid then return nil end
    local units = { "player", "target", "focus", "pet", "mouseover", "targettarget" }
    for i = 1, #units do if UnitGUID(units[i]) == guid then return units[i] end end
    local r = GetNumRaidMembers()
    if r > 0 then
        for i = 1, r do if UnitGUID("raid" .. i) == guid then return "raid" .. i end end
    else
        for i = 1, GetNumPartyMembers() do if UnitGUID("party" .. i) == guid then return "party" .. i end end
    end
    return nil
end)

-- Power: combo points are not a power type here; retail-only types are 0.
local nativeUnitPower, nativeUnitPowerMax = UnitPower, UnitPowerMax
Def("UnitPower", function(unit, ptype, ...)
    if ptype == COMBO then return GetComboPoints(unit == "vehicle" and "vehicle" or "player", "target") or 0 end
    if ptype and ptype > 6 then return 0 end
    return nativeUnitPower(unit, ptype, ...)
end)
Def("UnitPowerMax", function(unit, ptype, ...)
    if ptype == COMBO then return MAX_COMBO_POINTS or 5 end
    if ptype and ptype > 6 then return 0 end
    return nativeUnitPowerMax(unit, ptype, ...)
end)

-- Level helpers
local function MaxLevel()
    local t = MAX_PLAYER_LEVEL_TABLE
    return (t and GetAccountExpansionLevel and t[GetAccountExpansionLevel()]) or MAX_PLAYER_LEVEL or 80
end
DefMissing("GetMaxPlayerLevel", MaxLevel)
DefMissing("GetMaxLevelForPlayerExpansion", MaxLevel)
DefMissing("IsPlayerAtEffectiveMaxLevel", function() return UnitLevel("player") >= MaxLevel() end)
DefMissing("IsLevelAtEffectiveMaxLevel", function(l) return (l or 0) >= MaxLevel() end)

-- Stats
DefMissing("GetHaste", function() return GetCombatRatingBonus(CR_HASTE_SPELL) or 0 end)
DefMissing("GetMeleeHaste", function() return GetCombatRatingBonus(CR_HASTE_MELEE) or 0 end)
DefMissing("GetRangedHaste", function() return GetCombatRatingBonus(CR_HASTE_RANGED) or 0 end)
DefMissing("UnitSpellHaste", function() return GetCombatRatingBonus(CR_HASTE_SPELL) or 0 end)
DefMissing("GetMasteryEffect", retZero)
DefMissing("GetVersatilityBonus", retZero)
DefMissing("GetLifesteal", retZero)
DefMissing("GetAvoidance", retZero)
DefMissing("GetSpeed", retZero)
-- Mean item level over the equipped slots but the shirt (inspected units: after
-- INSPECT_TALENT_READY). shortcut: a two-hander counts once, as Retail counts it twice.
local function AvgItemLevel(unit)
    local total, n = 0, 0
    for slot = 1, 18 do
        if slot ~= 4 then
            local link = GetInventoryItemLink(unit, slot)
            if link then
                local _, _, _, ilvl = GetItemInfo(link)
                if ilvl then total = total + ilvl; n = n + 1 end
            end
        end
    end
    return n > 0 and total / n or 0
end
Stub("C_PaperDollInfo", "GetInspectItemLevel", AvgItemLevel)
DefMissing("GetAverageItemLevel", function()
    local avg = AvgItemLevel("player")
    return avg, avg, avg
end)

--------------------------------------------------------------------------------
--  MenuUtil.CreateContextMenu on UIDropDownMenu: the generator fills a
--  description tree (buttons, checkboxes, titles, dividers; a button with
--  children opens a submenu), shown at the cursor.
--------------------------------------------------------------------------------
local Desc = {}
Desc.__index = Desc
local function NewDesc(kind, text, a, b, data)
    return setmetatable({ kind = kind, text = text, a = a, b = b, data = data }, Desc)
end
function Desc:Add(d)
    local items = self.items or {}
    self.items = items
    items[#items + 1] = d
    return d
end
function Desc:CreateButton(text, fn, data) return self:Add(NewDesc("button", text, fn, nil, data)) end
function Desc:CreateCheckbox(text, isSel, setSel, data) return self:Add(NewDesc("check", text, isSel, setSel, data)) end
Desc.CreateRadio = Desc.CreateCheckbox
function Desc:CreateTitle(text) return self:Add(NewDesc("title", text)) end
function Desc:CreateDivider() return self:Add(NewDesc("divider", "")) end
function Desc:SetEnabled(v) self.enabled = v end
Desc.SetScrollMode, Desc.SetTooltip = noop, noop

local function MenuInit(frame, level, menuList)
    local node = menuList or frame.root
    local items = node and node.items
    if not items then return end
    for i = 1, #items do
        local d = items[i]
        local info = UIDropDownMenu_CreateInfo()
        info.text = d.text
        info.notCheckable = d.kind ~= "check" and 1 or nil
        if d.kind == "title" then
            info.isTitle = true
        elseif d.kind == "divider" then
            info.disabled = true  -- 3.3.5 lists have no separator line: a blank row
        elseif d.kind == "check" then
            info.checked = d.a(d.data) and true or nil
            info.keepShownOnClick = 1
            info.func = function() d.b(d.data) end
        else
            if d.a then info.func = function() d.a(d.data) end end
            if d.items then info.hasArrow = true; info.menuList = d end
        end
        local en = d.enabled
        if type(en) == "function" then en = en() end
        if en == false then info.disabled = true end
        UIDropDownMenu_AddButton(info, level)
    end
end

local menuFrame
Stub("MenuUtil", "CreateContextMenu", function(owner, generator)
    if not menuFrame then
        menuFrame = CreateFrame("Frame", "EUI_CompatContextMenu", UIParent, "UIDropDownMenuTemplate")
        menuFrame.displayMode = "MENU"
        menuFrame.initialize = MenuInit
    end
    local root = NewDesc("root")
    generator(owner, root)
    menuFrame.root = root
    CloseDropDownMenus()
    ToggleDropDownMenu(1, nil, menuFrame, "cursor", 0, 0)
    return root
end)

-- Action bar paging (3.3.5: vehicle actions live on page 11)
DefMissing("HasTempShapeshiftActionBar", retFalse)
DefMissing("HasOverrideActionBar", retFalse)
DefMissing("GetVehicleBarIndex", function() return 11 end)
DefMissing("GetOverrideBarIndex", function() return 11 end)
Def("GetTempShapeshiftBarIndex", function() return 11 end)  -- no temp shapeshift bar; [shapeshift] folds to false

--------------------------------------------------------------------------------
--  C_Spell / C_SpellBook
--------------------------------------------------------------------------------
local function SpellIDFromLink(link)
    return link and tonumber(match(link, "spell:(%d+)"))
end

-- Resolve to a name the by-name APIs accept (only known spells resolve).
local function SpellName(spell)
    if type(spell) == "number" then return (GetSpellInfo(spell)) end
    return spell
end

local CSpell = NS("C_Spell")
-- PickupSpell takes a book slot or "Name(Rank N)", never an ID.
function CSpell.PickupSpell(spell)
    local name, rank = GetSpellInfo(spell)
    if name then PickupSpell(rank and rank ~= "" and name .. "(" .. rank .. ")" or name) end
end
function CSpell.GetSpellInfo(spell)
    if spell == nil then return nil end
    local name, rank, icon, cost, isFunnel, powerType, castTime, minRange, maxRange = GetSpellInfo(spell)
    if not name then return nil end
    local id = type(spell) == "number" and spell or SpellIDFromLink(GetSpellLink(spell))
    return {
        name = name, rank = rank, iconID = icon, originalIconID = icon,
        castTime = castTime or 0, minRange = minRange or 0, maxRange = maxRange or 0,
        spellID = id,
    }
end
function CSpell.GetSpellName(spell) return (GetSpellInfo(spell)) end
function CSpell.GetSpellTexture(spell)
    local _, _, icon = GetSpellInfo(spell)
    return icon, icon
end
function CSpell.GetSpellLink(spell) return GetSpellLink(spell) end
function CSpell.GetSpellSubtext(spell) return (select(2, GetSpellInfo(spell))) end
function CSpell.DoesSpellExist(spell) return GetSpellInfo(spell) ~= nil end
function CSpell.GetSpellCooldown(spell)
    local name = SpellName(spell)
    if not name then return nil end
    local start, duration, enabled = GetSpellCooldown(name)
    if not start then return nil end
    return { startTime = start, duration = duration, isEnabled = enabled == 1, modRate = 1, isActive = duration > 0 }
end
CSpell.GetSpellCharges = retNil

-- Retail duration objects (start + length) for Cooldown:SetCooldownFromDurationObject.
local Duration = {}
Duration.__index = Duration
function Duration:GetStartTime() return self.startTime end
function Duration:GetTotalDuration() return self.duration end
function Duration:GetEndTime() return self.startTime + self.duration end
function Duration:GetElapsedDuration() return math.max(GetTime() - self.startTime, 0) end
function Duration:GetRemainingDuration() return math.max(self.startTime + self.duration - GetTime(), 0) end
function Duration:IsZero() return self.duration <= 0 end
function Duration:GetModRate() return 1 end
function Duration:SetTimeFromStart(start, duration) self.startTime, self.duration = start or 0, duration or 0 end
-- Evaluate*: the value, or a curve evaluated at it (retail takes an optional curve).
function Duration:EvaluateTotalDuration(curve)
    return curve and curve:Evaluate(self.duration) or self.duration
end
function Duration:EvaluateRemainingDuration(curve)
    local r = self:GetRemainingDuration()
    return curve and curve:Evaluate(r) or r
end
local function NewDuration(start, duration)
    if not start or not duration or duration <= 0 then return nil end
    return setmetatable({ startTime = start, duration = duration }, Duration)
end
C.NewDuration = NewDuration
function Duration:SetTimeFromEnd(endTime, duration)
    self.duration = duration or 0
    self.startTime = (endTime or 0) - self.duration
end
-- C_DurationUtil: an empty duration to fill (StatusBar:SetTimerDuration and
-- the text binding, both in Compat_Widgets, paint from it).
local CDU = NS("C_DurationUtil")
CDU.CreateDuration = function() return setmetatable({ startTime = 0, duration = 0 }, Duration) end
CDU.CreateDurationTextBinding = function() return C.NewDurationBinding() end
function CSpell.GetSpellCooldownDuration(spell)
    local name = SpellName(spell)
    if not name then return nil end
    return NewDuration(GetSpellCooldown(name))
end
function CSpell.GetSpellCastCount(spell)
    local name = SpellName(spell)
    return name and GetSpellCount and GetSpellCount(name) or 0
end
function CSpell.IsSpellInRange(spell, unit)
    local name = SpellName(spell)
    if not name then return nil end
    local r = IsSpellInRange(name, unit)
    if r == nil then return nil end
    return r == 1
end
function CSpell.IsSpellUsable(spell)
    local name = SpellName(spell)
    if not name then return false, false end
    local usable, noMana = IsUsableSpell(name)
    return usable and true or false, noMana and true or false
end
function CSpell.IsSpellHarmful(spell) local n = SpellName(spell); return n and IsHarmfulSpell(n) and true or false end
function CSpell.IsSpellHelpful(spell) local n = SpellName(spell); return n and IsHelpfulSpell(n) and true or false end
-- 3.3.5 knows "passive" only per spellbook slot (IsPassiveSpell(index, book)):
-- id -> passive from one scan of the player's book, redone after SPELLS_CHANGED.
local passiveByID
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("SPELLS_CHANGED")
    f:SetScript("OnEvent", function() passiveByID = nil end)
end
function CSpell.IsSpellPassive(spell)
    if not passiveByID then
        passiveByID = {}
        local _, _, offset, num = GetSpellTabInfo(GetNumSpellTabs())
        for i = 1, (offset or 0) + (num or 0) do
            local id = SpellIDFromLink(GetSpellLink(i, BOOKTYPE_SPELL))
            if id then passiveByID[id] = IsPassiveSpell(i, BOOKTYPE_SPELL) and true or false end
        end
    end
    local id = type(spell) == "number" and spell or SpellIDFromLink(GetSpellLink(spell))
    return id ~= nil and passiveByID[id] == true
end
CSpell.IsSpellImportant = retFalse
CSpell.IsPressHoldReleaseSpell = retFalse
CSpell.IsAutoAttackSpell = function(spell) return spell == 6603 end
CSpell.RequestLoadSpellData = noop
CSpell.IsSpellDataCached = function(id) return GetSpellInfo(id) ~= nil end -- 3.3.5a: Spell.dbc ships with the client
function CSpell.GetBaseSpell(id) return id end
function CSpell.GetOverrideSpell(id) return id end
function CSpell.GetSpellPowerCost(spell)
    local _, _, _, cost, _, powerType = GetSpellInfo(spell)
    if not cost or cost == 0 then return {} end
    return { { type = powerType, cost = cost, minCost = cost, costPercent = 0, name = "" } }
end

local function BookType(bank) return (bank == 1 or bank == "pet") and BOOKTYPE_PET or BOOKTYPE_SPELL end
local CBook = NS("C_SpellBook")
CBook.IsSpellKnown = function(id, isPet) return IsSpellKnown(id, isPet) and true or false end
CBook.IsSpellInSpellBook = function(id) return EUI_ENV.IsPlayerSpell(id) end
CBook.IsSpellKnownOrInSpellBook = CBook.IsSpellInSpellBook
CBook.FindSpellOverrideByID = function(id) return id end
-- Ranks of one spell sit next to each other, lowest first: a rank is low
-- when the next book item has the same name.
CBook.IsSpellBookItemLowRank = function(index, bank)
    local bt = BookType(bank)
    local name = GetSpellName(index, bt)
    return name ~= nil and GetSpellName(index + 1, bt) == name
end
CBook.HasPetSpells = function() return HasPetSpells() end
CBook.GetNumSpellBookSkillLines = function() return GetNumSpellTabs() end
CBook.GetSpellBookSkillLineInfo = function(i)
    local name, icon, offset, num = GetSpellTabInfo(i)
    if not name then return nil end
    return { name = name, iconID = icon, itemIndexOffset = offset, numSpellBookItems = num, isGuild = false, shouldHide = false }
end
CBook.GetSpellBookItemName = function(index, bank) return GetSpellName(index, BookType(bank)) end
CBook.GetSpellBookItemTexture = function(index, bank) return GetSpellTexture(index, BookType(bank)) end
CBook.GetSpellBookItemType = function(index, bank)
    local bt = BookType(bank)
    local name = GetSpellName(index, bt)
    if not name then return Enum.SpellBookItemType.None end
    local id = SpellIDFromLink(GetSpellLink(index, bt))
    return Enum.SpellBookItemType.Spell, id, id
end
CBook.GetSpellBookItemInfo = function(index, bank)
    local bt = BookType(bank)
    local name, rank = GetSpellName(index, bt)
    if not name then return nil end
    local id = SpellIDFromLink(GetSpellLink(index, bt))
    return {
        actionID = id, spellID = id, itemType = Enum.SpellBookItemType.Spell,
        name = name, subName = rank, iconID = GetSpellTexture(index, bt),
        isPassive = IsPassiveSpell(index, bt) and true or false, isOffSpec = false,
    }
end
DefMissing("FindSpellOverrideByID", function(id) return id end)
DefMissing("GetSpellBaseCooldown", function() return 0, 0 end)

--------------------------------------------------------------------------------
--  C_Item / C_Container
--------------------------------------------------------------------------------
local function ItemID(item)
    if type(item) == "number" then return item end
    if type(item) == "string" then return tonumber(match(item, "item:(%d+)")) or tonumber(item) end
end

-- Retail's numeric item class / subclass IDs from 3.3.5's localized type
-- strings. GetAuctionItemClasses lists the classes in a fixed order (client
-- s_auctionClasses: 2,4,1,0,16,7,6,11,9,3,15,12); weapon and armor subclasses
-- in ItemSubClass.dbc order without the hidden ones. Reagent and Key are not
-- auction classes: their enUS names only.
local AUCTION_CLASS_IDS = { 2, 4, 1, 0, 16, 7, 6, 11, 9, 3, 15, 12 }
local AUCTION_SUBCLASS_IDS = {
    [2] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 14, 15, 16, 18, 19, 20 },
    [4] = { 0, 1, 2, 3, 4, 6, 7, 8, 9, 10 },
}
local classByName, subByName
local function BuildClassNames()
    classByName, subByName = { Reagent = 5, Key = 13 }, {}
    local names = { GetAuctionItemClasses() }
    if #names ~= #AUCTION_CLASS_IDS then return end
    for i, name in ipairs(names) do
        local classID = AUCTION_CLASS_IDS[i]
        classByName[name] = classID
        local ids = AUCTION_SUBCLASS_IDS[classID]
        if ids then
            local subs = { GetAuctionItemSubClasses(i) }
            if #subs == #ids then
                local map = {}
                for j, sub in ipairs(subs) do map[sub] = ids[j] end
                subByName[classID] = map
            end
        end
    end
end
local function ClassIDs(itemType, subType)
    if not itemType then return nil end
    if not classByName then BuildClassNames() end
    local classID = classByName[itemType]
    local subs = classID and subByName[classID]
    return classID, subs and subs[subType] or nil
end
C.ItemClassIDs = ClassIDs

local CItem = NS("C_Item")
-- Retail appends classID, subclassID and bindType (unknown on 3.3.5) to the 11 returns.
CItem.GetItemInfo = function(item)
    local name, link, quality, level, minLevel, itemType, subType, stack, equipLoc, icon, price = GetItemInfo(item)
    if not name then return nil end
    local classID, subclassID = ClassIDs(itemType, subType)
    return name, link, quality, level, minLevel, itemType, subType, stack, equipLoc, icon, price,
        classID, subclassID, nil
end
CItem.GetItemInfoInstant = function(item)
    local id = ItemID(item)
    if not id then return nil end
    local _, _, _, _, _, itemType, subType, _, equipLoc, icon = GetItemInfo(id)
    local classID, subclassID = ClassIDs(itemType, subType)
    return id, itemType, subType, equipLoc, icon or (GetItemIcon and GetItemIcon(id)), classID, subclassID
end
CItem.GetItemIconByID = function(id) return GetItemIcon and GetItemIcon(id) or select(10, GetItemInfo(id)) end
CItem.GetItemNameByID = function(id) return (GetItemInfo(id)) end
-- Weapon (2) and armor (4) subclass names: 3.3.5 lists them by auction house
-- class and position (GetAuctionItemSubClasses), not by id.
local AH_SUBCLASS = {
    [2] = { 1, { [0] = 1, 2, 3, 4, 5, 6, 7, 8, 9, nil, 10, nil, nil, 11, 12, 13, 14, nil, 15, 16, 17 } },
    [4] = { 2, { [0] = 1, 2, 3, 4, 5, nil, 6, 7, 8, 9, 10 } },
}
CItem.GetItemSubClassInfo = function(classID, subClassID)
    local c = AH_SUBCLASS[classID]
    local pos = c and c[2][subClassID]
    if not pos then return nil end
    return (select(pos, GetAuctionItemSubClasses(c[1])))
end
CItem.GetItemQualityByID = function(id) return (select(3, GetItemInfo(id))) end
CItem.GetItemMaxStackSizeByID = function(id) return (select(8, GetItemInfo(id))) end
CItem.GetItemCount = function(...) return GetItemCount(...) end
CItem.PickupItem = function(item) PickupItem(item) end
CItem.GetItemSpell = function(item) return GetItemSpell(item) end
CItem.GetItemCooldown = function(id) return GetItemCooldown(ItemID(id)) end
CItem.IsUsableItem = function(item) return IsUsableItem(item) end
CItem.IsEquippedItem = function(item) return IsEquippedItem(item) end
CItem.IsEquippableItem = function(item) return IsEquippableItem(item) end
CItem.IsItemInRange = function(item, unit)
    local r = IsItemInRange(item, unit)
    if r == nil then return nil end
    return r == 1
end
CItem.ItemHasRange = function(item) return ItemHasRange(item) == 1 end
CItem.GetItemQualityColor = function(q) return GetItemQualityColor(q) end
CItem.IsItemDataCachedByID = function(id) return GetItemInfo(id) ~= nil end
CItem.RequestLoadItemDataByID = noop
CItem.GetDetailedItemLevelInfo = function(item) local _, _, _, ilvl = GetItemInfo(item); return ilvl, nil, ilvl end
CItem.IsBoundToAccountUntilEquip = retFalse
CItem.DoesItemExistByID = function(id) return GetItemInfo(id) ~= nil end
CItem.GetItemFamily = function(item) return GetItemFamily(item) end

-- C_EquipmentSet over 3.3.5's name-keyed set API. A set's ID here is its
-- index (GetEquipmentSetInfo), stable until a set is added or removed.
local CEquip = NS("C_EquipmentSet")
CEquip.GetNumEquipmentSets = function() return GetNumEquipmentSets() end
CEquip.PickupEquipmentSet = function(id) PickupEquipmentSet(id) end
CEquip.GetEquipmentSetIDs = function()
    local ids = {}
    for i = 1, GetNumEquipmentSets() do ids[i] = i end
    return ids
end
CEquip.GetEquipmentSetInfo = function(id)
    local name, icon = GetEquipmentSetInfo(id)
    if not name then return nil end
    return name, icon, id
end
CEquip.GetEquipmentSetID = function(name)
    for i = 1, GetNumEquipmentSets() do
        if GetEquipmentSetInfo(i) == name then return i end
    end
end
CEquip.GetItemIDs = function(id)
    local name = GetEquipmentSetInfo(id)
    return name and GetEquipmentSetItemIDs(name) or nil
end
CEquip.GetItemLocations = function(id)
    local name = GetEquipmentSetInfo(id)
    return name and GetEquipmentSetLocations(name) or nil
end

-- C_MountJournal / C_PetJournal over 3.3.5's companions. A mount's ID is its
-- summon spellID, a pet's GUID "Critter-<spellID>": both survive learning a new
-- companion, the list index does not. No favorites, so 0 summons any mount.
local compIdx, compN = { MOUNT = {}, CRITTER = {} }, {}
local function CompanionIndex(kind, spellID)
    local n = GetNumCompanions(kind)
    if compN[kind] ~= n then
        local map = wipe(compIdx[kind])
        for i = 1, n do
            local _, _, sid = GetCompanionInfo(kind, i)
            if sid then map[sid] = i end
        end
        compN[kind] = n
    end
    return compIdx[kind][spellID]
end
local function CompanionIDs(kind)
    local ids = {}
    for i = 1, GetNumCompanions(kind) do
        local _, _, sid = GetCompanionInfo(kind, i)
        if sid then ids[#ids + 1] = sid end
    end
    return ids
end
local CMount = NS("C_MountJournal")
CMount.GetMountIDs = function() return CompanionIDs("MOUNT") end
CMount.GetMountInfoByID = function(id)
    local i = CompanionIndex("MOUNT", id)
    if not i then return nil end
    local _, name, sid, icon, active = GetCompanionInfo("MOUNT", i)
    -- name, spellID, icon, isActive, isUsable, sourceType, isFavorite, isFactionSpecific, faction, hideOnChar, isCollected, mountID
    return name, sid, icon, active ~= nil, true, nil, false, false, nil, false, true, id
end
CMount.GetMountFromSpell = function(spellID) return CompanionIndex("MOUNT", spellID) and spellID or nil end
CMount.GetMountUsabilityByID = function() return not (IsIndoors() or UnitAffectingCombat("player")) end
-- Flying mount summon spells (Spell.dbc auras 78 + 207), from _dev/gen_flyingmounts.py.
local FLYING_MOUNTS = "3363 31700 32235 32239 32240 32242 32243 32244 32245 32246 32289 32290 32292 32295 32296 32297 32345 37015 39798 39800 39801 39802 39803 39949 40192 40212 41513 41514 41515 41516 41517 41518 42667 42668 43810 43927 44151 44153 44317 44655 44744 44824 44825 44827 46197 46199 48023 49193 51617 51960 54726 54727 55164 58615 59567 59568 59569 59570 59571 59650 59961 59976 59996 60002 60021 60024 60025 61229 61230 61294 61309 61451 61996 61997 62048 63796 63844 63956 63963 64681 64761 64927 65439 66087 66088 67336 69395 71346 71347 71810 72283 72284 72807 72808 74854 74855 75596 75617 75618 75957 75972 76153 76154"
local flyingMount
CMount.SummonByID = function(id)
    local i = id ~= 0 and CompanionIndex("MOUNT", id)
    local n = GetNumCompanions("MOUNT")
    if not i and n > 0 then
        if not flyingMount then
            flyingMount = {}
            for sid in FLYING_MOUNTS:gmatch("%d+") do flyingMount[tonumber(sid)] = true end
        end
        -- flyers where flying works, ground mounts elsewhere (Azeroth refuses flyers)
        -- shortcut: IsFlyableArea ignores riding skill and Cold Weather Flying, and scaling mounts count as ground; upgrade if that picks wrong in game
        local fly, pick = IsFlyableArea() and true or false, {}
        for k = 1, n do
            local _, _, sid = GetCompanionInfo("MOUNT", k)
            if (flyingMount[sid] or false) == fly then pick[#pick + 1] = k end
        end
        i = #pick > 0 and pick[random(#pick)] or random(n)
    end
    if i then CallCompanion("MOUNT", i) end
end
local CPet = NS("C_PetJournal")
local function PetIndex(guid)
    local sid = type(guid) == "string" and tonumber(guid:match("^Critter%-(%d+)$"))
    return sid and CompanionIndex("CRITTER", sid)
end
CPet.GetOwnedPetIDs = function()
    local ids = CompanionIDs("CRITTER")
    for k, sid in ipairs(ids) do ids[k] = "Critter-" .. sid end
    return ids
end
CPet.GetPetInfoByPetID = function(guid)
    local i = PetIndex(guid)
    if not i then return nil end
    local creatureID, name, _, icon = GetCompanionInfo("CRITTER", i)
    -- speciesID, customName, level, xp, maxXp, displayID, isFavorite, name, icon
    return creatureID, nil, 1, 0, 0, nil, false, name, icon
end
CPet.GetPetInfoTableByPetID = function(guid)
    local _, _, _, _, _, _, _, name, icon = CPet.GetPetInfoByPetID(guid)
    return name and { name = name, icon = icon } or nil
end
CPet.SummonPetByGUID = function(guid)
    local i = PetIndex(guid)
    if i then CallCompanion("CRITTER", i) end
end

-- ItemLocation (retail ItemLocationMixin): a bag slot or a worn slot. Only
-- what the suite calls; the C_Item functions below take one.
local LocMixin = {}
LocMixin.__index = LocMixin
function LocMixin:Clear() self.bagID, self.slotIndex, self.equipmentSlotIndex = nil, nil, nil end
function LocMixin:SetBagAndSlot(bag, slot) self.bagID, self.slotIndex, self.equipmentSlotIndex = bag, slot, nil end
function LocMixin:SetEquipmentSlot(slot) self.bagID, self.slotIndex, self.equipmentSlotIndex = nil, nil, slot end
function LocMixin:GetBagAndSlot() return self.bagID, self.slotIndex end
function LocMixin:GetEquipmentSlot() return self.equipmentSlotIndex end
function LocMixin:IsBagAndSlot() return self.bagID ~= nil and self.slotIndex ~= nil end
function LocMixin:IsEquipmentSlot() return self.equipmentSlotIndex ~= nil end
function LocMixin:IsValid() return self:IsBagAndSlot() or self:IsEquipmentSlot() end
LocMixin.HasAnyLocation = LocMixin.IsValid
local function NewLoc() return setmetatable({}, LocMixin) end
Def("ItemLocation", {
    CreateEmpty = function() return NewLoc() end,
    CreateFromBagAndSlot = function(_, bag, slot) local l = NewLoc(); l:SetBagAndSlot(bag, slot); return l end,
    CreateFromEquipmentSlot = function(_, slot) local l = NewLoc(); l:SetEquipmentSlot(slot); return l end,
})
local function LocLink(loc)
    if not (loc and loc.IsValid and loc:IsValid()) then return nil end
    if loc:IsBagAndSlot() then return GetContainerItemLink(loc.bagID, loc.slotIndex) end
    return GetInventoryItemLink("player", loc.equipmentSlotIndex)
end
CItem.DoesItemExist = function(loc) return LocLink(loc) ~= nil end
CItem.GetItemLink = function(loc) return LocLink(loc) end
CItem.GetItemID = function(loc) return ItemID(LocLink(loc)) end
CItem.GetCurrentItemLevel = function(loc)
    local link = LocLink(loc)
    return link and select(4, GetItemInfo(link)) or nil
end
CItem.IsLocked = function(loc)
    if not (loc and loc:IsValid()) then return false end
    if loc:IsBagAndSlot() then return select(3, GetContainerItemInfo(loc.bagID, loc.slotIndex)) and true or false end
    return IsInventoryItemLocked(loc.equipmentSlotIndex) and true or false
end
-- No item GUIDs on 3.3.5: "" is the retail answer for an item that has none.
CItem.GetItemGUID = function() return "" end

local CCont = NS("C_Container")
-- 3.3.5 has no item search: SetItemSearch keeps the text (lowercased) and
-- GetContainerItemInfo marks items whose name does not contain it isFiltered.
local searchText = ""
CCont.GetContainerNumSlots = function(bag) return GetContainerNumSlots(bag) end
CCont.GetContainerNumFreeSlots = function(bag) return GetContainerNumFreeSlots(bag) end
CCont.GetContainerItemLink = function(bag, slot) return GetContainerItemLink(bag, slot) end
-- In an equipment set: the sets' saved locations (GetEquipmentSetLocations,
-- unpacked as EquipmentManager.lua does). true and the set names, else false.
CCont.GetContainerItemEquipmentSetInfo = function(bag, slot)
    local names
    for i = 1, GetNumEquipmentSets() do
        local name = GetEquipmentSetInfo(i)
        local locs = name and GetEquipmentSetLocations(name)
        for _, loc in pairs(locs or {}) do
            if type(loc) == "number" and loc > 1 then
                local _, bank, bags, s, b = EquipmentManager_UnpackLocation(loc)
                if bags and not bank and b == bag and s == slot then
                    names = names and (names .. ", " .. name) or name
                    break
                end
            end
        end
    end
    return names ~= nil, names or ""
end
CCont.GetContainerItemID = function(bag, slot) return ItemID(GetContainerItemLink(bag, slot)) end
CCont.GetContainerItemInfo = function(bag, slot)
    local texture, count, locked, quality, readable, lootable, link = GetContainerItemInfo(bag, slot)
    if not texture then return nil end
    link = link or GetContainerItemLink(bag, slot)
    local sellPrice, name
    if link then
        local n, _, q, _, _, _, _, _, _, _, price = GetItemInfo(link)
        if not quality or quality < 0 then quality = q end
        sellPrice, name = price, n
    end
    local filtered = searchText ~= "" and not (name and strfind(strlower(name), searchText, 1, true))
    return {
        iconFileID = texture, stackCount = count or 1, isLocked = locked and true or false,
        quality = quality, isReadable = readable and true or false, hasLoot = lootable and true or false,
        hyperlink = link, isFiltered = filtered and true or false, hasNoValue = sellPrice == 0,
        itemID = ItemID(link), isBound = false,
    }
end
-- 3.3.5 GetContainerItemPurchaseInfo returns money, honor, arena points, item
-- count and the refund seconds left, or nothing once the 2 h window is over
-- (decomp ContainerFrame_Scripts.cpp); retail wraps them in a table.
CCont.GetContainerItemPurchaseInfo = function(bag, slot, isEquipped)
    local money, honor, arena, itemCount, refundSec = GetContainerItemPurchaseInfo(bag, slot, isEquipped)
    if not money then return nil end
    return {
        money = money, honorPoints = honor, arenaPoints = arena, itemCount = itemCount,
        refundSeconds = refundSec,
    }
end
Def("GetMerchantItemID", function(index) return ItemID(GetMerchantItemLink(index)) end)
NS("C_MerchantFrame").GetItemInfo = function(index)
    local name, texture, price, stackCount, numAvailable, isPurchasable, extendedCost = GetMerchantItemInfo(index)
    if not name then return nil end
    return { name = name, texture = texture, price = price, stackCount = stackCount, numAvailable = numAvailable,
        isPurchasable = isPurchasable, isUsable = isPurchasable, hasExtendedCost = extendedCost and true or false }
end
NS("C_PaperDollInfo").AmmoNeeded = function() return true end
-- C_MerchantFrame.SellAllJunkItems: every grey with a sell price in the bags,
-- sold one by one (UseContainerItem with a merchant open sells).
Stub("C_MerchantFrame", "SellAllJunkItems", function()
    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, GetContainerNumSlots(bag) do
            local link = GetContainerItemLink(bag, slot)
            if link then
                local _, _, q, _, _, _, _, _, _, _, price = GetItemInfo(link)
                if q == 0 and price and price > 0 then UseContainerItem(bag, slot) end
            end
        end
    end
end)
CCont.GetContainerItemCooldown = function(bag, slot) return GetContainerItemCooldown(bag, slot) end
CCont.GetItemCooldown = function(id) return GetItemCooldown(id) end
CCont.GetContainerItemQuestInfo = function(bag, slot)
    if not GetContainerItemQuestInfo then return { isQuestItem = false, isActive = false } end
    local isQuest, questID, isActive = GetContainerItemQuestInfo(bag, slot)
    return { isQuestItem = isQuest and true or false, questID = questID, isActive = isActive and true or false }
end
CCont.PickupContainerItem = function(bag, slot) return PickupContainerItem(bag, slot) end
CCont.UseContainerItem = function(bag, slot, ...) return UseContainerItem(bag, slot, ...) end
CCont.SplitContainerItem = function(bag, slot, n) return SplitContainerItem(bag, slot, n) end
CCont.ContainerIDToInventoryID = function(bag) return ContainerIDToInventoryID(bag) end
CCont.GetBagName = function(bag) return GetBagName(bag) end
-- The search applies at once; INVENTORY_SEARCH_UPDATE (synthetic) tells the
-- windows to repaint, as the retail client reports its own search.
CCont.SetItemSearch = function(text)
    searchText = strlower(strtrim(text or ""))
    C.FireSynthetic("INVENTORY_SEARCH_UPDATE")
end
-- No native sort or sort direction on 3.3.5.
CCont.SortBags = noop
CCont.SortBank = noop
CCont.SetSortBagsRightToLeft = noop
CCont.GetSortBagsRightToLeft = retFalse
CCont.ToggleAllBags = function() OpenAllBags() end
-- 3.3.5's OpenAllBags toggles: it closes them when all are open.
DefMissing("ToggleAllBags", function() OpenAllBags() end)

-- C_Bank, the WoW Forever model: the character bank is tab 1 (container -1)
-- plus one tab per bought bank bag slot (containers 5-11). Buying a tab is
-- buying the next bag slot (PurchaseSlot, behind Blizzard's confirmation).
-- No warband bank, no gold deposit, no tab names or filters.
local CBank = NS("C_Bank")
local CHAR, NUM_BANK_BAGS = 0, 7
local function BankTabs() return 1 + (GetNumBankSlots() or 0) end
CBank.FetchMaxNumBankTabs = function(t) return t == CHAR and 1 + NUM_BANK_BAGS or 0 end
CBank.FetchPurchasedBankTabData = function(t)
    if t ~= CHAR then return {} end
    local out = { { ID = 1, bankType = CHAR, name = BANK, depositFlags = 0 } }
    for i = 2, BankTabs() do
        local inv = BankButtonIDToInvSlotID(i - 1, 1)
        out[i] = { ID = i, bankType = CHAR, name = GetBagName(i + 3) or BANK_BAG,
            icon = GetInventoryItemTexture("player", inv), depositFlags = 0 }
    end
    return out
end
CBank.HasMaxBankTabs = function(t)
    if t ~= CHAR then return true end
    local _, full = GetNumBankSlots()
    return full and true or false
end
CBank.CanPurchaseBankTab = function(t) return t == CHAR and not CBank.HasMaxBankTabs(t) end
CBank.FetchNextPurchasableBankTabData = function(t)
    if not CBank.CanPurchaseBankTab(t) then return nil end
    local cost = GetBankSlotCost(GetNumBankSlots())
    return { tabCost = cost, canAfford = GetMoney() >= cost }
end
CBank.PurchaseBankTab = function() StaticPopup_Show("CONFIRM_BUY_BANK_SLOT") end
CBank.FetchBankLockedReason = function(t) if t ~= CHAR then return 1 end end
CBank.CanViewBank = function(t) return t == CHAR end
CBank.CanDepositMoney = retFalse
CBank.CanWithdrawMoney = retFalse
CBank.DoesBankTypeSupportMoneyTransfer = retFalse
CBank.DoesBankTypeSupportAutoDeposit = retFalse
CBank.FetchDepositedMoney = retNil -- nil: no warband gold (GoldLedger hides its line)
CBank.DepositMoney = noop
CBank.WithdrawMoney = noop
CBank.AutoDepositItemsIntoBank = noop
CBank.IsItemAllowedInBankType = retFalse
CBank.UpdateBankTabSettings = noop
CBank.CloseBankFrame = function() CloseBankFrame() end

-- Item (the retail ItemMixin, only what the suite calls). 3.3.5 has no
-- GET_ITEM_INFO_RECEIVED: an uncached item is asked for through a hidden
-- tooltip and polled until GetItemInfo answers (10 s at most, then dropped).
local itemWaiting, itemPoller, itemTip = {}, nil, nil
local function PollItems(self, elapsed)
    local now, n = GetTime(), 0
    for i = #itemWaiting, 1, -1 do
        local w = itemWaiting[i]
        if GetItemInfo(w[1]) or now > w[3] then
            table.remove(itemWaiting, i)
            if GetItemInfo(w[1]) then w[2]() end
        else
            n = n + 1
        end
    end
    if n == 0 then self:Hide() end
end
local ItemObj = {}
ItemObj.__index = ItemObj
local function NewItem(id, link)
    return setmetatable({ id = id, link = link }, ItemObj)
end
function ItemObj:GetItemID() return self.id end
function ItemObj:GetItemLink() return self.link or select(2, GetItemInfo(self.id)) end
function ItemObj:GetItemName() return (GetItemInfo(self.link or self.id)) end
function ItemObj:GetItemIcon() return GetItemIcon(self.id) end
function ItemObj:GetItemQuality() return (select(3, GetItemInfo(self.link or self.id))) end
function ItemObj:IsItemEmpty() return self.id == nil end
function ItemObj:IsItemDataCached() return self.id ~= nil and GetItemInfo(self.id) ~= nil end
function ItemObj:ContinueOnItemLoad(fn)
    if not self.id then return end
    if GetItemInfo(self.id) then fn(); return end
    if not itemTip then
        itemTip = CreateFrame("GameTooltip", "EUI_ItemQueryTip", UIParent, "GameTooltipTemplate")
        itemPoller = CreateFrame("Frame")
        itemPoller:Hide()
        itemPoller:SetScript("OnUpdate", PollItems)
    end
    itemTip:SetOwner(UIParent, "ANCHOR_NONE")
    itemTip:SetHyperlink("item:" .. self.id)
    itemTip:Hide()
    itemWaiting[#itemWaiting + 1] = { self.id, fn, GetTime() + 10 }
    itemPoller:Show()
end
-- C_TooltipInfo: the tooltip's lines read back from a hidden scanning
-- tooltip ({ lines = { { leftText, leftColor, rightText, rightColor } } },
-- colors as { r, g, b }). No dataInstanceID: 3.3.5 has no TOOLTIP_DATA_UPDATE.
-- No GetUnit: the unit scans stay off (nameplates feature-check it).
local scanTip
local function ScanLines(set)
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "EUI_TooltipInfoScan", UIParent, "GameTooltipTemplate")
    end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:ClearLines()
    set(scanTip)
    local n = scanTip:NumLines()
    if not n or n == 0 then scanTip:Hide(); return nil end
    local lines = {}
    for i = 1, n do
        local l, r = _G["EUI_TooltipInfoScanTextLeft" .. i], _G["EUI_TooltipInfoScanTextRight" .. i]
        local row = {}
        if l then
            row.leftText = l:GetText()
            local cr, cg, cb = l:GetTextColor()
            row.leftColor = { r = cr, g = cg, b = cb }
        end
        if r and r:IsShown() then
            row.rightText = r:GetText()
            local cr, cg, cb = r:GetTextColor()
            row.rightColor = { r = cr, g = cg, b = cb }
        end
        lines[i] = row
    end
    scanTip:Hide()
    return { lines = lines }
end
local CTip = NS("C_TooltipInfo")
CTip.GetHyperlink = function(link) return ScanLines(function(t) t:SetHyperlink(link) end) end
CTip.GetBagItem = function(bag, slot)
    -- The bank's own slots are inventory slots on 3.3.5.
    if bag == -1 then
        return ScanLines(function(t) t:SetInventoryItem("player", BankButtonIDToInvSlotID(slot)) end)
    end
    return ScanLines(function(t) t:SetBagItem(bag, slot) end)
end
CTip.GetInventoryItem = function(unit, slot)
    return ScanLines(function(t) t:SetInventoryItem(unit, slot) end)
end

Def("Item", {
    CreateFromItemID = function(_, id) return NewItem(tonumber(id)) end,
    CreateFromItemLink = function(_, link) return NewItem(ItemID(link), link) end,
})

--------------------------------------------------------------------------------
--  C_CVar (SetCVarBitfield/GetCVarInfo callers go in the module steps)
--------------------------------------------------------------------------------
local CCVar = NS("C_CVar")
CCVar.GetCVar = function(n) return GetCVar(n) end
CCVar.SetCVar = function(n, v)
    if type(v) == "boolean" then v = v and "1" or "0" end
    local ok = pcall(SetCVar, n, v)
    return ok
end
CCVar.GetCVarBool = function(n)
    if GetCVarBool then return GetCVarBool(n) and true or false end
    return GetCVar(n) == "1"
end
-- CCVar.GetCVarDefault = function(n) return GetCVarDefault(n) end
-- retail answers nil for an unknown CVar; 3.3.5's raises "Couldn't find CVar"
CCVar.GetCVarDefault = function(n)
    local ok, v = pcall(GetCVarDefault, n)
    if ok then return v end
end
-- value, default, isStoredServerAccount, isStoredServerCharacter, isLockedFromUser;
-- nil for an unknown CVar. 3.3.5 stores every CVar client-side.
CCVar.GetCVarInfo = function(n)
    local ok, v = pcall(GetCVar, n)
    if not ok or v == nil then return nil end
    local okD, d = pcall(GetCVarDefault, n)
    return v, okD and d or nil, false, false, false
end
CCVar.SetCVarBitfield = noop
CCVar.GetCVarBitfield = retFalse
CCVar.RegisterCVar = noop
DefMissing("SetCVarBitfield", noop)

--------------------------------------------------------------------------------
--  C_UnitAuras / AuraUtil
--------------------------------------------------------------------------------
-- auraInstanceID is synthesized from (filter kind, index): stable within one
-- UNIT_AURA cycle, which is all the suite relies on between a scan and its
-- lookups.
local function AuraData(unit, index, filter)
    local name, rank, icon, count, dispelType, duration, expiration, caster, stealable, consolidate, spellId = UnitAura(unit, index, filter)
    if not name then return nil end
    local harmful = filter and filter:find("HARMFUL") ~= nil
    return {
        name = name, icon = icon, applications = count or 0, charges = count or 0,
        dispelName = dispelType, duration = duration or 0, expirationTime = expiration or 0,
        sourceUnit = caster, isStealable = stealable and true or false, spellId = spellId,
        isHelpful = not harmful, isHarmful = harmful,
        isFromPlayerOrPlayerPet = caster == "player" or caster == "pet" or caster == "vehicle",
        canApplyAura = caster == "player", isBossAura = false, nameplateShowAll = false,
        nameplateShowPersonal = caster == "player", isRaid = false, timeMod = 1, points = {},
        auraInstanceID = (harmful and 100000 or 0) + index,
    }
end
C.AuraData = AuraData

local CUA = NS("C_UnitAuras")
CUA.GetAuraDataByIndex = function(unit, index, filter) return AuraData(unit, index, filter or "HELPFUL") end
CUA.GetBuffDataByIndex = function(unit, index, filter) return AuraData(unit, index, "HELPFUL" .. (filter and ("|" .. filter) or "")) end
CUA.GetDebuffDataByIndex = function(unit, index, filter) return AuraData(unit, index, "HARMFUL" .. (filter and ("|" .. filter) or "")) end
CUA.GetAuraDataByAuraInstanceID = function(unit, id)
    if not id then return nil end
    if id >= 100000 then return AuraData(unit, id - 100000, "HARMFUL") end
    return AuraData(unit, id, "HELPFUL")
end
CUA.GetAuraDataBySpellName = function(unit, name, filter)
    for _, f in ipairs(filter and { filter } or { "HELPFUL", "HARMFUL" }) do
        for i = 1, 40 do
            local n = UnitAura(unit, i, f)
            if not n then break end
            if n == name then return AuraData(unit, i, f) end
        end
    end
end
local function FindBySpellID(unit, spellID)
    for _, f in ipairs({ "HELPFUL", "HARMFUL" }) do
        for i = 1, 40 do
            local name, _, _, _, _, _, _, _, _, _, id = UnitAura(unit, i, f)
            if not name then break end
            if id == spellID then return AuraData(unit, i, f) end
        end
    end
end
CUA.GetPlayerAuraBySpellID = function(spellID) return FindBySpellID("player", spellID) end
CUA.GetUnitAuraBySpellID = function(unit, spellID) return FindBySpellID(unit, spellID) end
CUA.GetUnitAuras = function(unit, filter, maxCount)
    local out = {}
    for i = 1, maxCount or 40 do
        local a = AuraData(unit, i, filter or "HELPFUL")
        if not a then break end
        out[#out + 1] = a
    end
    return out
end
CUA.IsAuraFilteredOutByInstanceID = retFalse
CUA.WantsAlteredForm = retFalse

local AU = NS("AuraUtil")
AU.ForEachAura = function(unit, filter, maxCount, func, usePackedAura)
    for i = 1, maxCount or 40 do
        if usePackedAura then
            local a = AuraData(unit, i, filter)
            if not a then return end
            if func(a) then return end
        else
            local r = { UnitAura(unit, i, filter) }
            if not r[1] then return end
            if func(unpack(r)) then return end
        end
    end
end
AU.FindAuraByName = function(name, unit, filter) return UnitAura(unit, name, nil, filter) end
AU.UnpackAuraData = function(a)
    if not a then return nil end
    return a.name, a.icon, a.applications, a.dispelName, a.duration, a.expirationTime,
        a.sourceUnit, a.isStealable, false, a.spellId
end

--------------------------------------------------------------------------------
--  C_ActionBar
--------------------------------------------------------------------------------
local CAB = NS("C_ActionBar")
-- One table per slot, refilled each call: callers read the fields right away
-- and none keeps it. isOnGCD: 3.3.5 has no flag, so a cooldown no longer than
-- the 1.5s global one counts as the GCD.
local actionCooldownInfo = {}
CAB.GetActionCooldown = function(slot)
    local start, duration, enabled = GetActionCooldown(slot)
    -- return { startTime = start or 0, duration = duration or 0, isEnabled = enabled == 1, modRate = 1, isActive = (duration or 0) > 0 }
    duration = duration or 0
    local info = actionCooldownInfo[slot]
    if not info then info = { modRate = 1 }; actionCooldownInfo[slot] = info end
    info.startTime, info.duration, info.isEnabled = start or 0, duration, enabled == 1
    info.isActive = duration > 0
    info.isOnGCD = duration > 0 and duration <= 1.5
    return info
end
CAB.GetActionCharges = retNil
CAB.GetActionCooldownDuration = function(slot) return NewDuration(GetActionCooldown(slot)) end
CAB.GetActionChargeDuration = retNil
-- Retail returns the text the button shows: blank unless the action is a
-- consumable/stackable (ActionButton_UpdateCount: "*" past 9999).
CAB.GetActionDisplayCount = function(slot)
    if IsConsumableAction(slot) or IsStackableAction(slot) then
        local n = GetActionCount(slot)
        return n > 9999 and "*" or tostring(n)
    end
    return ""
end
CAB.IsUsableAction = function(slot) return IsUsableAction(slot) end
CAB.GetActionText = function(slot) return GetActionText(slot) end
CAB.GetActionTexture = function(slot) return GetActionTexture(slot) end
CAB.HasAction = function(slot) return HasAction(slot) end
CAB.IsActionInRange = function(slot, unit)
    local r = IsActionInRange(slot, unit)
    if r == nil then return nil end
    return r == 1
end
CAB.GetSpell = function(slot)
    local t, id = GetActionInfo(slot)
    if t == "spell" then return id end
end
CAB.GetActionBarPage = function() return GetActionBarPage() end
CAB.UsesActionText = function() return true end
CAB.IsAssistedCombatAction = retFalse
-- ACTION_RANGE_CHECK_UPDATE(slot, inRange, checksRange) for the slots
-- EnableActionRangeCheck enables: 3.3.5 has no range event, so a 0.2s poll of
-- IsActionInRange (1/0, nil = no range check) fires it on every change.
do
    local slots, last = {}, {}
    local acc = 0
    local function Poll(elapsed)
        acc = acc + elapsed
        if acc < 0.2 then return end
        acc = 0
        for slot in pairs(slots) do
            local r = IsActionInRange(slot)
            local key = (r == nil and -1) or r
            if last[slot] ~= key then
                last[slot] = key
                C.FireSynthetic("ACTION_RANGE_CHECK_UPDATE", slot, r == 1, r ~= nil)
            end
        end
    end
    C.EVENT_SYNTH.ACTION_RANGE_CHECK_UPDATE = true
    CAB.EnableActionRangeCheck = function(slot, on)
        if type(slot) ~= "number" then return end
        slots[slot] = on and true or nil
        last[slot] = nil
        if next(slots) then C.AddPoller("actionRange", Poll) else C.RemovePoller("actionRange") end
    end
end
CAB.RegisterActionUIButton = noop
-- 3.3.5 has no HasVehicleActionBar: a vehicle (or possess) with its own bar is
-- the vehicle UI, whose actions sit on bonus bar 5 = page 11.
CAB.HasVehicleActionBar = function() return UnitHasVehicleUI("player") and true or false end
CAB.HasTempShapeshiftActionBar = retFalse
CAB.HasOverrideActionBar = retFalse
CAB.HasExtraActionBar = retFalse
CAB.GetVehicleBarIndex = function() return 11 end
CAB.GetOverrideBarIndex = function() return 11 end
CAB.GetTempShapeshiftBarIndex = function() return 11 end  -- [shapeshift] folds to false (FixMacro)
CAB.IsEquippedAction = function(slot) return IsEquippedAction(slot) and true or false end
CAB.IsCurrentAction = function(slot) return IsCurrentAction(slot) and true or false end
CAB.IsAutoRepeatAction = function(slot) return IsAutoRepeatAction(slot) and true or false end
CAB.IsAttackAction = function(slot) return IsAttackAction(slot) and true or false end
CAB.FindSpellActionButtons = retNil
-- No loss-of-control system on 3.3.5 (no LOSS_OF_CONTROL_* events either).
CAB.GetActionLossOfControlCooldownInfo = retNil
CAB.GetActionLossOfControlCooldownDuration = retNil
-- Top rank = no higher rank of the same chain is known (Compat_SpellRanks).
CAB.IsHighestSpellRank = function(id)
    local chain = C.SpellRanks(id)
    if not chain then return true end
    local after = false
    for i = 1, #chain do
        if after and IsSpellKnown(chain[i]) then return false end
        if chain[i] == id then after = true end
    end
    return true
end
CAB.GetBonusBarIndex = function() return GetBonusBarOffset and GetBonusBarOffset() or 0 end

--------------------------------------------------------------------------------
--  Curves (C_CurveUtil) + UnitHealthPercent / UnitPowerPercent
--------------------------------------------------------------------------------
local Curve = {}
Curve.__index = Curve
function Curve:SetType(t) self.type = t end
function Curve:ClearPoints() self.points = {} end
function Curve:AddPoint(x, y)
    local p = self.points
    local i = #p + 1
    while i > 1 and p[i - 1][1] > x do p[i] = p[i - 1]; i = i - 1 end
    p[i] = { x, y }
end
function Curve:GetPointCount() return #self.points end
local function LerpValue(a, b, t)
    if type(a) == "number" then return a + (b - a) * t end
    -- colour (ColorMixin)
    return EUI_ENV.CreateColor(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t,
        (a.a or 1) + ((b.a or 1) - (a.a or 1)) * t)
end
function Curve:Evaluate(x)
    local p = self.points
    local n = #p
    if n == 0 then return nil end
    if x <= p[1][1] then return p[1][2] end
    if x >= p[n][1] then return p[n][2] end
    for i = 2, n do
        local a, b = p[i - 1], p[i]
        if x <= b[1] then
            if self.type == Enum.LuaCurveType.Step then return a[2] end
            local t = (b[1] == a[1]) and 0 or (x - a[1]) / (b[1] - a[1])
            return LerpValue(a[2], b[2], t)
        end
    end
    return p[n][2]
end
Curve.EvaluateUnpacked = function(self, x)
    local v = self:Evaluate(x)
    if type(v) == "table" then return v.r, v.g, v.b, v.a end
    return v
end
local function NewCurve()
    return setmetatable({ points = {}, type = Enum.LuaCurveType.Linear }, Curve)
end

local CCU = NS("C_CurveUtil")
CCU.CreateCurve = NewCurve
CCU.CreateColorCurve = NewCurve
CCU.EvaluateColorValueFromBoolean = function(b, ifTrue, ifFalse) if b then return ifTrue end return ifFalse end
CCU.EvaluateColorFromBoolean = CCU.EvaluateColorValueFromBoolean

do
    local scale = NewCurve(); scale:AddPoint(0, 0); scale:AddPoint(1, 100)
    local rev = NewCurve(); rev:AddPoint(0, 100); rev:AddPoint(1, 0)
    Def("CurveConstants", { ScaleTo100 = scale, ReverseTo100 = rev })
end

local function Pct(cur, mx) if not mx or mx <= 0 then return 0 end return cur / mx end
DefMissing("UnitHealthPercent", function(unit, usePredicted, curve)
    local p = Pct(UnitHealth(unit), UnitHealthMax(unit))
    if curve then return curve:Evaluate(p) end
    return p
end)
DefMissing("UnitPowerPercent", function(unit, ptype, usePredicted, curve)
    local u = EUI_ENV.UnitPower
    local p = Pct(u(unit, ptype), EUI_ENV.UnitPowerMax(unit, ptype))
    if curve then return curve:Evaluate(p) end
    return p
end)
DefMissing("UnitHealthMissing", function(unit) return UnitHealthMax(unit) - UnitHealth(unit) end)

--------------------------------------------------------------------------------
--  Macro conditionals: 3.3.5 treats an unknown option as TRUE (plus a red UI
--  error), so "[petbattle] hide" would always hide. Retail-only options are
--  folded to false here before a driver or parser sees them.
--------------------------------------------------------------------------------
do
    local FALSE_OPT = { petbattle = true, overridebar = true, advflyable = true, shapeshift = true,
        canexitvehicle = true, extrabar = true }
    local BARE = { possessbar = "bonusbar:5", bonusbar = "bonusbar:1/2/3/4/5" }

    -- One bracket group: the rewritten text, or nil when it can never match.
    local function FixGroup(inner)
        local out = {}
        for c in (inner .. ","):gmatch("([^,]*),") do
            local t = c:match("^%s*(.-)%s*$")
            local neg, name, arg = t:match("^(n?o?)(%a+)(.*)$")
            if neg ~= "no" then neg, name, arg = "", t:match("^(%a+)(.*)$") end
            if name and FALSE_OPT[name] then
                if neg == "" then return nil end          -- [petbattle]: false group
            else                                          -- [nopetbattle]: always true, drop it
                if name and arg == "" and BARE[name] then t = neg .. BARE[name] end
                if t ~= "" then out[#out + 1] = t end
            end
        end
        return "[" .. table.concat(out, ",") .. "]"
    end

    local function FixMacro(macro)
        if type(macro) ~= "string" or not macro:find("[", 1, true) then return macro end
        local clauses = {}
        for clause in (macro .. ";"):gmatch("([^;]*);") do
            local rest, groups, had = clause, {}, false
            while true do
                local pre, inner, post = rest:match("^(%s*)%[([^%]]*)%](.*)$")
                if not pre then break end
                had = true
                local g = FixGroup(inner)
                if g then groups[#groups + 1] = g end
                rest = post
            end
            if not had then
                clauses[#clauses + 1] = clause
            elseif #groups > 0 then
                clauses[#clauses + 1] = table.concat(groups) .. rest
            end
        end
        return table.concat(clauses, ";")
    end
    C.FixMacro = FixMacro

    local nativeState, nativeParse = RegisterStateDriver, SecureCmdOptionParse
    Def("RegisterStateDriver", function(f, state, values) return nativeState(f, state, FixMacro(values)) end)
    Def("SecureCmdOptionParse", function(macro) return nativeParse(FixMacro(macro)) end)

    -- Attribute drivers: 3.3.5 only drives "state-<name>" attributes. state-visibility
    -- maps to the native visibility driver; any other attribute gets a relay: a secure
    -- state frame whose snippet writes the evaluated value (numbers as numbers, like
    -- retail) onto the target. Registration is out of combat, as on retail.
    local relays = setmetatable({}, { __mode = "k" })   -- frame -> attr -> relay
    local RELAY = [[
        local v = tonumber(newstate) or newstate
        local t = self:GetFrameRef("target")
        local a = self:GetAttribute("attr")
        if t:GetAttribute(a) ~= v then t:SetAttribute(a, v) end
    ]]
    Def("RegisterAttributeDriver", function(f, attr, values)
        if attr == "state-visibility" then return nativeState(f, "visibility", FixMacro(values)) end
        local byAttr = relays[f]
        if not byAttr then byAttr = {}; relays[f] = byAttr end
        local r = byAttr[attr]
        if not r then
            r = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
            SecureHandlerSetFrameRef(r, "target", f)
            r:SetAttribute("attr", attr)
            r:SetAttribute("_onstate-v", RELAY)
            byAttr[attr] = r
        end
        nativeState(r, "v", FixMacro(tostring(values)))
    end)
    Def("UnregisterAttributeDriver", function(f, attr)
        if attr == "state-visibility" then return UnregisterStateDriver(f, "visibility") end
        local r = relays[f] and relays[f][attr]
        if r then UnregisterStateDriver(r, "v") end
    end)
end

--------------------------------------------------------------------------------
--  Misc namespaces with real equivalents
--------------------------------------------------------------------------------
Stub("C_PvP", "GetZonePVPInfo", function() return GetZonePVPInfo() end)
Stub("C_PvP", "IsRatedBattleground", retFalse)
Stub("C_PvP", "IsRatedArena", function() return IsActiveBattlefieldArena and IsActiveBattlefieldArena() and true or false end)
Stub("C_PvP", "IsArena", function() local _, t = IsInInstance(); return t == "arena" end)
Stub("C_PvP", "IsBattleground", function() local _, t = IsInInstance(); return t == "pvp" end)
Stub("C_PartyInfo", "InviteUnit", function(n) return InviteUnit(n) end)
Stub("C_PartyInfo", "UninviteUnit", function(n) return UninviteUnit(n) end)
Stub("C_PartyInfo", "LeaveParty", function() return LeaveParty() end)
Stub("C_PartyInfo", "ConvertToRaid", function() return ConvertToRaid() end)
Stub("C_PartyInfo", "DoReadyCheck", function() return DoReadyCheck() end)
Stub("C_PartyInfo", "IsDelveInProgress", retFalse)
-- 3.3.5: the loot method is a string, in Enum.LootMethod's order; no Personal loot
local LOOT_METHODS = { [0] = "freeforall", "roundrobin", "master", "group", "needbeforegreed" }
local LOOT_METHOD_ID = {}
for id, m in pairs(LOOT_METHODS) do LOOT_METHOD_ID[m] = id end
NS("C_PartyInfo").GetLootMethod = function()
    local m, partyID, raidID = GetLootMethod()
    return LOOT_METHOD_ID[m], partyID, raidID
end
NS("C_PartyInfo").SetLootMethod = function(id, master) SetLootMethod(LOOT_METHODS[id], master) end
NS("C_PartyInfo").IsLootMethodAvailable = function(id) return LOOT_METHODS[id] ~= nil end
Stub("C_FriendList", "GetNumFriends", function() return (GetNumFriends()) end)
Stub("C_FriendList", "GetNumOnlineFriends", function() return (select(2, GetNumFriends())) end)
Stub("C_FriendList", "GetFriendInfoByIndex", function(i)
    local name, level, class, area, connected, status, note = GetFriendInfo(i)
    if not name then return nil end
    return { name = name, level = level, className = class, area = area, connected = connected and true or false, notes = note,
        afk = status == CHAT_FLAG_AFK, dnd = status == CHAT_FLAG_DND }
end)
Stub("C_GuildInfo", "GuildRoster", function() return GuildRoster() end)
Stub("C_ChatInfo", "SendChatMessage", function(...) return SendChatMessage(...) end)
Stub("C_ChatInfo", "SendAddonMessage", function(...) return SendAddonMessage(...) end)
Stub("C_ChatInfo", "RegisterAddonMessagePrefix", function() return true end)
Stub("C_ChatInfo", "IsAddonMessagePrefixRegistered", function() return true end)
Stub("C_ChatInfo", "InChatMessagingLockdown", retFalse)
Stub("C_Reputation", "GetWatchedFactionData", function()
    local name, standing, barMin, barMax, value = GetWatchedFactionInfo()
    if not name then return nil end
    return { name = name, reaction = standing, currentReactionThreshold = barMin,
        nextReactionThreshold = barMax, currentStanding = value, factionID = 0 }
end)
-- 3.3.5 GetFactionInfo(index) has 13 returns and no faction id: a row read
-- by index carries no factionID; one read by id carries the id asked for.
local function FactionData(id, name, description, standing, barMin, barMax, value, atWar, canToggle, isHeader,
                           collapsed, hasRep, watched, isChild)
    if not name then return nil end
    return { factionID = id, name = name, description = description, reaction = standing,
        currentReactionThreshold = barMin, nextReactionThreshold = barMax, currentStanding = value,
        atWarWith = atWar and true or false, canToggleAtWar = canToggle and true or false,
        isHeader = isHeader and true or false, isCollapsed = collapsed and true or false,
        isHeaderWithRep = hasRep and true or false, isWatched = watched and true or false,
        isChild = isChild and true or false, hasBonusRepGain = false, canSetInactive = false,
        isAccountWide = false }
end
Stub("C_Reputation", "GetNumFactions", function() return (GetNumFactions()) end)
Stub("C_Reputation", "GetFactionDataByIndex", function(i) return FactionData(nil, GetFactionInfo(i)) end)
Stub("C_Reputation", "GetFactionDataByID", function(id) return FactionData(id, GetFactionInfoByID(id)) end)
Stub("C_Reputation", "IsMajorFaction", retFalse)
Stub("C_Reputation", "IsFactionParagon", retFalse)
Stub("C_Reputation", "IsFactionParagonForCurrentPlayer", retFalse)
Stub("C_CurrencyInfo", "GetCoinTextureString", function(m) return GetCoinTextureString(m) end)
Stub("C_CurrencyInfo", "GetCurrencyListSize", function() return GetCurrencyListSize() end)
Stub("C_CurrencyInfo", "GetCurrencyListInfo", function(i)
    local name, isHeader, isExpanded, isUnused, isWatched, count, extra, icon, itemID = GetCurrencyListInfo(i)
    if not name then return nil end
    return { name = name, isHeader = isHeader, isHeaderExpanded = isExpanded, isTypeUnused = isUnused,
        isShowInBackpack = isWatched, quantity = count or 0, iconFileID = icon, itemID = itemID }
end)
-- 3.3.5 currencies are token items: the currency id is the token itemID.
-- Arena and honor points have no item and use -1 / -2.
local function CurrencyKey(itemID, extra)
    if extra == 1 then return -1 elseif extra == 2 then return -2 end
    return itemID
end
local function CurrencyIcon(extra, icon, itemID)
    if extra == 1 then return "Interface\\PVPFrame\\PVP-ArenaPoints-Icon" end
    if extra == 2 then return "Interface\\TargetingFrame\\UI-PVP-" .. (UnitFactionGroup("player") or "Alliance") end
    if icon and icon ~= "" then return icon end
    return itemID and GetItemIcon(itemID)
end
Stub("C_CurrencyInfo", "ExpandCurrencyList", function(i, expand) ExpandCurrencyList(i, expand and 1 or 0) end)
Stub("C_CurrencyInfo", "GetCurrencyListLink", function(i)
    local _, isHeader, _, _, _, _, extra, _, itemID = GetCurrencyListInfo(i)
    if isHeader then return nil end
    local key = CurrencyKey(itemID, extra)
    return key and ("currency:" .. key) or nil
end)
Stub("C_CurrencyInfo", "GetCurrencyIDFromLink", function(link)
    return link and tonumber(link:match("currency:(%-?%d+)"))
end)
Stub("C_CurrencyInfo", "GetCurrencyInfo", function(id)
    if not id then return nil end
    for i = 1, GetCurrencyListSize() do
        local name, isHeader, _, _, _, count, extra, icon, itemID = GetCurrencyListInfo(i)
        if not isHeader and CurrencyKey(itemID, extra) == id then
            return { name = name, quantity = count or 0, iconFileID = CurrencyIcon(extra, icon, itemID),
                discovered = true, maxQuantity = 0 }
        end
    end
    -- Not in the (possibly collapsed) list: fall back to the token item itself.
    if id > 0 then
        local name = GetItemInfo(id)
        if name then
            return { name = name, quantity = GetItemCount(id) or 0, iconFileID = GetItemIcon(id),
                discovered = true, maxQuantity = 0 }
        end
    end
    return nil
end)
Stub("C_CurrencyInfo", "GetBackpackCurrencyInfo", function(i)
    local name, count, extra, icon, itemID = GetBackpackCurrencyInfo(i)
    if not name then return nil end
    return { name = name, quantity = count or 0, iconFileID = icon, currencyTypesID = itemID }
end)
Stub("C_DateAndTime", "GetCurrentCalendarTime", function()
    local weekday, month, day, year = CalendarGetDate()
    local hour, minute = GetGameTime()
    return { weekday = weekday, month = month, monthDay = day, year = year, hour = hour, minute = minute }
end)
Stub("C_DateAndTime", "IsDayTime", function() local h = GetGameTime(); return h >= 6 and h < 18 end)
-- Retail's calendar name tables (3.3.5 keeps them local to Blizzard_Calendar).
DefMissing("CALENDAR_WEEKDAY_NAMES", { WEEKDAY_SUNDAY, WEEKDAY_MONDAY, WEEKDAY_TUESDAY,
    WEEKDAY_WEDNESDAY, WEEKDAY_THURSDAY, WEEKDAY_FRIDAY, WEEKDAY_SATURDAY })
DefMissing("CALENDAR_FULLDATE_MONTH_NAMES", { FULLDATE_MONTH_JANUARY, FULLDATE_MONTH_FEBRUARY,
    FULLDATE_MONTH_MARCH, FULLDATE_MONTH_APRIL, FULLDATE_MONTH_MAY, FULLDATE_MONTH_JUNE,
    FULLDATE_MONTH_JULY, FULLDATE_MONTH_AUGUST, FULLDATE_MONTH_SEPTEMBER,
    FULLDATE_MONTH_OCTOBER, FULLDATE_MONTH_NOVEMBER, FULLDATE_MONTH_DECEMBER })
-- 3.3.5 PlaySound takes a sound name or a SoundEntries id (decomp:
-- SoundInterface2_Scripts.cpp); anything else raises Usage:. Our SOUNDKIT
-- always wins inside the env (a shim's global SOUNDKIT, e.g. ClassicAPI's,
-- lacks keys we use, and nil would raise), names from 3.3.5 FrameXML; other
-- keys fall back to the global table.
Def("SOUNDKIT", setmetatable({
    IG_BACKPACK_OPEN = "igBackPackOpen", IG_BACKPACK_CLOSE = "igBackPackClose",
    UI_BAG_SORTING_01 = "igBackPackCoinSelect", TELL_MESSAGE = "TellMessage",
    IG_CREATURE_AGGRO_SELECT = "igCreatureAggroSelect", IG_CHARACTER_NPC_SELECT = "igCharacterNPCSelect",
    IG_CREATURE_NEUTRAL_SELECT = "igCreatureNeutralSelect",
    INTERFACE_SOUND_LOST_TARGET_UNIT = "INTERFACESOUND_LOSTTARGETUNIT",
    IG_MAINMENU_OPTION = "igMainMenuOption", IG_MAINMENU_OPEN = "igMainMenuOpen",
    IG_MAINMENU_CLOSE = "igMainMenuClose", IG_MAINMENU_OPTION_CHECKBOX_ON = "igMainMenuOptionCheckBoxOn",
    IG_MAINMENU_OPTION_CHECKBOX_OFF = "igMainMenuOptionCheckBoxOff",
}, { __index = function(_, k) local g = rawget(_G, "SOUNDKIT"); return type(g) == "table" and g[k] or nil end }))
-- PlaySound(kit[, channel, ...]): retail extras dropped, nil ignored, a file
-- path (retail PlaySound(path) callers) goes to PlaySoundFile.
local nativePlaySound, nativePlaySoundFile = PlaySound, PlaySoundFile
Def("PlaySound", function(kit)
    if type(kit) == "number" then return nativePlaySound(kit) end
    if type(kit) ~= "string" or kit == "" then return end
    if kit:find("[\\/]") then return nativePlaySoundFile(kit) end
    return nativePlaySound(kit)
end)
-- No new-item glow on 3.3.5.
Stub("C_NewItems", "ClearAll", noop)
Stub("C_NewItems", "IsNewItem", retFalse)
Stub("C_NewItems", "RemoveNewItem", noop)
Stub("C_Map", "GetBestMapForUnit", function(unit)
    if unit ~= "player" then return nil end
    return GetCurrentMapAreaID and GetCurrentMapAreaID() or nil
end)
Stub("C_Map", "GetMapInfo", function(id) return { mapID = id, name = GetRealZoneText(), mapType = Enum.UIMapType.Zone } end)
-- no map under a point on 3.3.5 (upstream 10.1's quest tracker reads it: nil = "in the zone")
Stub("C_Map", "GetMapInfoAtPosition", function() return nil end)
Stub("C_Map", "GetPlayerMapPosition", function(_, unit)
    local x, y = GetPlayerMapPosition(unit or "player")
    if not x or (x == 0 and y == 0) then return nil end
    return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
end)
Stub("C_PlayerInteractionManager", "IsInteractingWithNpcOfType", function(t)
    C.ArmInteractionTracker()
    return C.interacting[t] == true
end)
Stub("C_EventUtils", "IsEventValid", function(e) return not C.EVENT_DROP[e] end)
Stub("C_Texture", "GetAtlasInfo", retNil)
Stub("C_NamePlateManager", "SetNamePlateHitTestInsets", noop)
Stub("C_StringUtil", "TruncateWhenZero", function(v)
    if v == nil or v == 0 then return "" end
    return tostring(v)
end)

-- Nameplates: awesome_wotlk provides the real namespace (NS wraps it);
-- without it the nameplate backend fills these in (Phase 5).
--
-- Retail plates carry Blizzard's unit frame as plate.UnitFrame, which the
-- suite hides, parks and restores. A 3.3.5 plate draws its parts itself (two
-- StatusBars, then threat, border, cast border, cast shield, cast icon,
-- highlight, name, level, boss, raid and elite regions), so each plate gets a
-- container frame holding them under the retail keys; every plate handed out
-- has one, its unit set (UnitFrame.unit). Regions and frames reparent on 3.3.5.
local function NativeUnitFrame(plate)
    if not plate then return plate end
    local uf = rawget(plate, "UnitFrame")
    if not uf then
        uf = CreateFrame("Frame", nil, plate)
        uf:SetAllPoints(plate)
        local health, cast = plate:GetChildren()
        local threat, border, castBorder, castShield, castIcon, highlight, name, level, boss, raid, elite
            = plate:GetRegions()
        -- !!!_VirtualPlates got here first: the parts sit in its frame, listed on the plate (children, then the regions)
        if not threat and rawget(plate, 1) then
            local n = #plate
            health, cast = plate[1], plate[2]
            threat, border, castBorder, castShield, castIcon, highlight, name, level, boss, raid, elite = unpack(plate, n - 10, n)
        end
        for _, part in ipairs({ health, cast, threat, border, castBorder, castShield, castIcon, highlight,
                                 name, level, boss, raid, elite }) do
            if part and part ~= uf then part:SetParent(uf) end
        end
        uf.healthBar, uf.castBar, uf.name, uf.levelText = health, cast, name, level
        uf.aggroHighlight, uf.RaidTargetFrame, uf.ClassificationFrame = threat, raid, elite
        uf.HealthBarsContainer = health and { healthBar = health } or nil
        -- everything but the name and the raid icon: what Name Only hides
        -- on a friendly player's plate (retail's client draws that form itself)
        uf.nativeParts335 = { health, cast, threat, border, castBorder, castShield, castIcon, highlight,
                              level, boss, elite }
        plate.UnitFrame = uf
    end
    uf.unit = plate.unit
    return plate
end
C.NativeUnitFrame = NativeUnitFrame
do
    local NP = NS("C_NamePlate")
    if C.HAS_AWESOME then
        local real = _G.C_NamePlate
        NP.GetNamePlateForUnit = function(unit) return NativeUnitFrame(real.GetNamePlateForUnit(unit)) end
        NP.GetNamePlates = function()
            local list = real.GetNamePlates()
            if list then for _, plate in pairs(list) do NativeUnitFrame(plate) end end
            return list
        end
        if real.GetNamePlateByGUID then
            NP.GetNamePlateByGUID = function(guid) return NativeUnitFrame(real.GetNamePlateByGUID(guid)) end
        end
    end
    if NP.GetNamePlates == nil then NP.GetNamePlates = function() return {} end end
    if NP.GetNamePlateForUnit == nil then NP.GetNamePlateForUnit = retNil end
    if NP.SetNamePlateSize == nil then NP.SetNamePlateSize = noop end
    if NP.SetNamePlateFriendlySize == nil then NP.SetNamePlateFriendlySize = noop end
    if NP.SetNamePlateEnemySize == nil then NP.SetNamePlateEnemySize = noop end
end

--------------------------------------------------------------------------------
--  Retail-feature "is it active" queries: always no on 3.3.5
--------------------------------------------------------------------------------
Stub("C_Garrison", "IsOnGarrisonMap", retFalse)
Def("PlayerHasToy", retFalse)
Stub("C_Housing", "IsInsideHouseOrPlot", retFalse)
Stub("C_HouseEditor", "IsHouseEditorActive", retFalse)
Stub("C_ChallengeMode", "IsChallengeModeActive", retFalse)
Stub("C_PetBattles", "IsInBattle", retFalse)
Stub("C_LFGInfo", "IsInLFGFollowerDungeon", retFalse)
Stub("C_GamePad", "IsEnabled", retFalse)
Stub("C_IncomingSummon", "HasIncomingSummon", retFalse)
Stub("C_Secrets", "ShouldAurasBeSecret", retFalse)
Stub("C_Secrets", "ShouldCooldownsBeSecret", retFalse)
Stub("C_Secrets", "ShouldUnitIdentityBeSecret", retFalse)
Stub("C_SpellActivationOverlay", "IsSpellOverlayed", retFalse)
Stub("C_PlayerInfo", "GetGlidingInfo", function() return false, false, 0 end)
Stub("C_PlayerInfo", "IsPlayerNPERestricted", retFalse)
Stub("C_MythicPlus", "GetOwnedKeystoneLevel", retNil)
Stub("C_MythicPlus", "GetOwnedKeystoneChallengeMapID", retNil)

--------------------------------------------------------------------------------
--  Professions: 3.3.5 has no GetProfessions / GetProfessionInfo. Both are
--  read from the skill lines (GetSkillLineInfo), each line named by the
--  profession's rank-1 spell (GetSpellInfo localizes it). Herbalism's line
--  does not carry its spell's name ("Herb Gathering"): the one unnamed line
--  under the Professions header (TRADE_SKILLS) is it. A collapsed header
--  hides its lines, as it does in the skill window.
--  Returns indices: prof1, prof2, archaeology (nil), fishing, cooking, firstAid.
--------------------------------------------------------------------------------
C.PROFESSION_SPELL = {
    [171] = 2259, [164] = 2018, [333] = 7411, [202] = 4036, [773] = 45357, [755] = 25229,
    [165] = 2108, [197] = 3908, [186] = 2575, [393] = 8613, [182] = 2366,
    [185] = 2550, [129] = 3273, [356] = 7620,
}
local SECONDARY_PROF = { [185] = true, [129] = true, [356] = true }
local profLines, profByName = {}, nil
Def("GetProfessions", function()
    if not profByName then
        profByName = {}
        for id, spell in pairs(C.PROFESSION_SPELL) do
            local n = GetSpellInfo(spell)
            if n then profByName[n] = id end
        end
    end
    for k in pairs(profLines) do profLines[k] = nil end
    local p1, p2, fish, cook, aid
    local header
    for i = 1, GetNumSkillLines() do
        local name, isHeader, _, rank, _, mod, maxRank = GetSkillLineInfo(i)
        if isHeader then
            header = name
        elseif name then
            local id = profByName[name]
            if not id and header == TRADE_SKILLS then id = 182 end
            if id then
                profLines[i] = { name, rank or 0, maxRank or 0, id, mod or 0 }
                if id == 356 then fish = i
                elseif id == 185 then cook = i
                elseif id == 129 then aid = i
                elseif not p1 then p1 = i
                elseif not p2 then p2 = i end
            end
        end
    end
    return p1, p2, nil, fish, cook, aid
end)
-- name, icon, rank, maxRank, numAbilities, spellOffset, skillLine, modifier
Def("GetProfessionInfo", function(index)
    local l = profLines[index]
    if not l then return end
    local icon = select(3, GetSpellInfo(C.PROFESSION_SPELL[l[4]]))
    return l[1], icon, l[2], l[3], 0, 0, l[4], l[5]
end)

--------------------------------------------------------------------------------
--  Cast info: 3.3.5 returns a rank after the name, shifting every later field
--  against the retail shape the suite reads (texture at 3, spellID at 9).
--------------------------------------------------------------------------------
local nativeCasting, nativeChannel = UnitCastingInfo, UnitChannelInfo
local function CastSpellID(name)
    return name and tonumber(match(GetSpellLink(name) or "", "spell:(%d+)")) or nil
end
Def("UnitCastingInfo", function(unit)
    local name, _, text, texture, startMS, endMS, isTrade, castID, notInterruptible = nativeCasting(unit)
    if not name then return nil end
    -- 10th: retail 12.x's cast bar ID, the castID here (UNIT_SPELLCAST_* carry it too).
    return name, text, texture, startMS, endMS, isTrade, castID, notInterruptible, CastSpellID(name), castID
end)
Def("UnitChannelInfo", function(unit)
    local name, _, text, texture, startMS, endMS, isTrade, notInterruptible = nativeChannel(unit)
    if not name then return nil end
    return name, text, texture, startMS, endMS, isTrade, notInterruptible, CastSpellID(name), false, 0
end)

--------------------------------------------------------------------------------
--  Global cooldown reference: retail's 61304 does not exist on 3.3.5; use a
--  rank-1 class spell that sits on the GCD (EllesmereUI.GCD_SPELL).
--------------------------------------------------------------------------------
C.GCD_SPELL_BY_CLASS = {
    WARRIOR = 6673, PALADIN = 21084, HUNTER = 1978, ROGUE = 1752, PRIEST = 1243,
    DEATHKNIGHT = 45902, SHAMAN = 403, MAGE = 168, WARLOCK = 687, DRUID = 5176,
}

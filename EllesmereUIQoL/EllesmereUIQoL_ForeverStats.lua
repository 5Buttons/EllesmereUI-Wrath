if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
if not EllesmereUI then return end
-------------------------------------------------------------------------------
--  EllesmereUIQoL_ForeverStats.lua
--  The Secondary Stats block shows the character pane's stats (3.3.5a: the
--  WotLK pane, ratings as their percent bonus). This is that catalog, grouped
--  as the Choose Stats window lists it. Loads before EllesmereUIQoL.lua, which
--  reads ns.FvStats (nil on every other client) for the block's rows, their
--  default order and the default hidden set.
-------------------------------------------------------------------------------
local _, ns = ...
local floor = math.floor
-- Label hues, shared with Forever Essentials' Simplified Stats.
local HUE = EllesmereUI.FOREVER_STAT_HUES

-- A sum or a scale is arithmetic, which a secret refuses: those getters
-- hand back nil, and the catalog loop below falls back to the last clean read.
local function Sum(...)
    local total = 0
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        total = total + (v or 0)
    end
    return total
end
local function SchoolPower(i) return function() return GetSpellBonusDamage(i) end end
local function Resist(i) return function() return (select(2, UnitResistance("player", i))) end end

local NUM, PCT = "%.0f", "%.2f%%"
-- The pane's combat rating indexes (PaperDollFrame.lua).
local CR_HIT_MELEE, CR_HIT_RANGED, CR_HIT_SPELL = 6, 7, 8
local CR_CRIT_TAKEN_MELEE = 15
local CR_HASTE_MELEE, CR_HASTE_RANGED, CR_HASTE_SPELL = 18, 19, 20
local function Rating(cr) return function() return GetCombatRatingBonus(cr) end end

-- key, label, abbreviated label, label hue, figure format, getter, shown by default
local function S(key, label, short, hex, fmt, get, on)
    return { key = key, label = label, short = short, hex = hex, fmt = fmt, get = get, on = on }
end

local GROUPS = {
    { title = "Offensive", stats = {
        S("ap",     "Attack Power", "AP",      HUE.ap, NUM, function() return Sum(UnitAttackPower("player")) end, true),
        S("rap",    "Ranged AP",    "RAP",     HUE.ap, NUM, function() return Sum(UnitRangedAttackPower("player")) end),
        S("mcrit",  "Melee Crit",   "M.Crit",  HUE.crit, PCT, GetCritChance),
        S("rcrit",  "Ranged Crit",  "R.Crit",  HUE.crit, PCT, GetRangedCritChance),
        S("mhaste", "Melee Haste",  "M.Haste", HUE.haste, PCT, Rating(CR_HASTE_MELEE)),
        S("rhaste", "Ranged Haste", "R.Haste", HUE.haste, PCT, Rating(CR_HASTE_RANGED)),
        S("mhit",   "Melee Hit",    "Hit",     HUE.hit, PCT, Rating(CR_HIT_MELEE)),
        S("rhit",   "Ranged Hit",   "R.Hit",   HUE.hit, PCT, Rating(CR_HIT_RANGED)),
        -- Main hand expertise (the pane's figure, not the rating).
        S("expertise", "Expertise", "Exp",     HUE.hit, NUM, function() return (GetExpertise()) end),
        S("arp",    "Armor Pen",    "ArP",     HUE.ap, PCT, GetArmorPenetration),
    } },
    { title = "Spell", stats = {
        -- The highest school's bonus, so school-specific gear counts.
        S("sp", "Spell Power", "SP", HUE.sp, NUM, function()
            local best = 0
            for i = 2, 7 do
                local v = GetSpellBonusDamage(i)
                if v > best then best = v end
            end
            return best
        end),
        S("healing", "Healing Power", "Heal",    HUE.healing, NUM, GetSpellBonusHealing),
        -- The lowest school's, as the character pane shows it.
        S("scrit",   "Spell Crit",    "S.Crit",  HUE.crit, PCT, function()
            local low
            for i = 2, 7 do
                local v = GetSpellCritChance(i)
                if not low or v < low then low = v end
            end
            return low
        end),
        S("shaste",  "Spell Haste",   "S.Haste", HUE.haste, PCT, Rating(CR_HASTE_SPELL)),
        S("shit",    "Spell Hit",     "S.Hit",   HUE.hit, PCT, Rating(CR_HIT_SPELL)),
        S("spen",    "Spell Pen",     "S.Pen",   HUE.spen, NUM, GetSpellPenetration),
    } },
    { title = "Spell Power / School", stats = {
        S("sp_holy",   "Holy SP",   "Holy",   HUE.holy, NUM, SchoolPower(2)),
        S("sp_fire",   "Fire SP",   "Fire",   HUE.fire, NUM, SchoolPower(3)),
        S("sp_frost",  "Frost SP",  "Frost",  HUE.frost, NUM, SchoolPower(5)),
        S("sp_nature", "Nature SP", "Nature", HUE.nature, NUM, SchoolPower(4)),
        S("sp_shadow", "Shadow SP", "Shadow", HUE.shadow, NUM, SchoolPower(6)),
        S("sp_arcane", "Arcane SP", "Arcane", HUE.arcane, NUM, SchoolPower(7)),
    } },
    { title = "Defensive", stats = {
        S("armor",    "Armor",       "Armor", HUE.armor, NUM, function() return (select(2, UnitArmor("player"))) end),
        S("defense",  "Defense",     "Def",   HUE.armor, NUM, function() return Sum(UnitDefense("player")) end),
        S("dodge",    "Dodge",       "Dodge", HUE.avoid, PCT, GetDodgeChance),
        S("parry",    "Parry",       "Parry", HUE.avoid, PCT, GetParryChance),
        S("block",    "Block",       "Block", HUE.avoid, PCT, GetBlockChance),
        S("blockval", "Block Value", "Blk V", HUE.avoid, NUM, GetShieldBlock),
        S("resil",    "Resilience",  "Resil", HUE.armor, NUM, function() return GetCombatRating(CR_CRIT_TAKEN_MELEE) end),
    } },
    -- No Holy: resistance index 1 is no player stat (always 0, not on the pane).
    { title = "Resistances", stats = {
        S("res_fire",   "Fire Resist",   "Fire R",  HUE.fire, NUM, Resist(2)),
        S("res_frost",  "Frost Resist",  "Frost R", HUE.frost, NUM, Resist(4)),
        S("res_nature", "Nature Resist", "Nat R",   HUE.nature, NUM, Resist(3)),
        S("res_shadow", "Shadow Resist", "Shad R",  HUE.shadow, NUM, Resist(5)),
        S("res_arcane", "Arcane Resist", "Arc R",   HUE.arcane, NUM, Resist(6)),
    } },
    { title = "Regen", stats = {
        S("mp5", "Mana Regen", "MP5", HUE.mp5, NUM, function()
            local regen = GetManaRegen()
            return floor(regen * 5)
        end, true),
        -- No Movement Speed: 3.3.5's GetUnitSpeed reports only the current
        -- speed (0 standing), not the run speed.
    } },
}

-- order: every key, group by group (the block's default order). hidden: the
-- profile default for secondaryStatsHidden, every stat not shown by default.
local byKey, order, hidden = {}, {}, {}
-- In combat a computed stat reads nil: show its last clean value until the
-- PLAYER_REGEN_ENABLED repaint. A secret passes through (it renders live).
-- A figure that is missing while the stats are not restricted (the load-in
-- window) is noted in FvStats.missing, so the block's settle retry still runs.
local lastClean = {}
local FvStats
local function KeepLastClean(key, get)
    return function()
        local v = get()
        if v == nil then
            FvStats.missing = true
            return lastClean[key]
        end
        lastClean[key] = v
        return v
    end
end
for _, g in ipairs(GROUPS) do
    for _, s in ipairs(g.stats) do
        s.get = KeepLastClean(s.key, s.get)
        byKey[s.key] = s
        order[#order + 1] = s.key
        if not s.on then hidden[s.key] = true end
    end
end

FvStats = { groups = GROUPS, byKey = byKey, order = order, hidden = hidden }
ns.FvStats = FvStats

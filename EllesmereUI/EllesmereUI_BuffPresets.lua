if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
--------------------------------------------------------------------------------
--  EllesmereUI_BuffPresets.lua
--  THE single curation source for the 8 buff filter presets (Defensives,
--  Raid CDs, Externals, Core Healing Buffs, Offensive CDs, Movement, Utility,
--  Consumables). Two consumers, two shapes:
--    * Raid Frames Buff Manager v2 binds filters/spells directly (primary
--      ids are checkbox rows; alts ride include maps behind their primary).
--    * Player Aura Bars derives its filter seed + class hints at load,
--      flattening alts into their own rows (PAB has no primary/alt tiers).
--  ADD OR EDIT CURATED IDS HERE ONLY -- never in the consumer files.
--------------------------------------------------------------------------------

-- The WotLK catalogue. One id per spell is enough: the aura engine matches
-- candidate ids by spell name, so every rank of a curated spell counts.
-- Shape: [id] = { class = "CLASSFILE"|"ALL", disabled = true|nil, alts = { id, ... } };
-- enabled by default unless `disabled`. In BM2 the id is the checkbox row
-- (alts follow it); in PAB every id becomes its own row.
local RUNNING = {
    filters = {
        { key = "defensives",  name = "Defensives" },
        { key = "raidcds",     name = "Raid CDs" },
        { key = "externals",   name = "Externals" },
        { key = "coreheals",   name = "Core Healing Buffs" },
        { key = "offensive",   name = "Offensive CDs" },
        { key = "movement",    name = "Movement" },
        { key = "utility",     name = "Utility" },
        { key = "consumables", name = "Consumables" },
    },
    spells = {
        defensives = {
            [48707] = { class = "DEATHKNIGHT" },  -- Anti-Magic Shell
            [48792] = { class = "DEATHKNIGHT" },  -- Icebound Fortitude
            [55233] = { class = "DEATHKNIGHT" },  -- Vampiric Blood
            [49222] = { class = "DEATHKNIGHT", disabled = true },  -- Bone Shield
            [51271] = { class = "DEATHKNIGHT", disabled = true },  -- Unbreakable Armor
            [49039] = { class = "DEATHKNIGHT", disabled = true },  -- Lichborne
            [22812] = { class = "DRUID" },  -- Barkskin
            [61336] = { class = "DRUID" },  -- Survival Instincts
            [22842] = { class = "DRUID" },  -- Frenzied Regeneration
            [19263] = { class = "HUNTER" },  -- Deterrence
            [45438] = { class = "MAGE" },  -- Ice Block
            [11426] = { class = "MAGE", disabled = true },  -- Ice Barrier
            [1463] = { class = "MAGE", disabled = true },  -- Mana Shield
            [642] = { class = "PALADIN" },  -- Divine Shield
            [498] = { class = "PALADIN" },  -- Divine Protection
            [47585] = { class = "PRIEST" },  -- Dispersion
            [27827] = { class = "PRIEST" },  -- Spirit of Redemption
            [586] = { class = "PRIEST", disabled = true },  -- Fade
            [5277] = { class = "ROGUE" },  -- Evasion
            [31224] = { class = "ROGUE" },  -- Cloak of Shadows
            [1856] = { class = "ROGUE", alts = { 11327 } },  -- Vanish (the buff lands as 11327)
            [30823] = { class = "SHAMAN" },  -- Shamanistic Rage
            [6229] = { class = "WARLOCK", disabled = true },  -- Shadow Ward
            [871] = { class = "WARRIOR" },  -- Shield Wall
            [12975] = { class = "WARRIOR" },  -- Last Stand
            [23920] = { class = "WARRIOR" },  -- Spell Reflection
            [20230] = { class = "WARRIOR", disabled = true },  -- Retaliation
            [2565] = { class = "WARRIOR", disabled = true },  -- Shield Block
        },
        raidcds = {
            [740] = { class = "DRUID" },  -- Tranquility
            [31821] = { class = "PALADIN" },  -- Aura Mastery
            [64843] = { class = "PRIEST" },  -- Divine Hymn
            [64901] = { class = "PRIEST" },  -- Hymn of Hope
            [51052] = { class = "DEATHKNIGHT", alts = { 50461 } },  -- Anti-Magic Zone
        },
        externals = {
            [1022] = { class = "PALADIN" },  -- Hand of Protection
            [6940] = { class = "PALADIN" },  -- Hand of Sacrifice
            [33206] = { class = "PRIEST" },  -- Pain Suppression
            [47788] = { class = "PRIEST" },  -- Guardian Spirit
            [10060] = { class = "PRIEST" },  -- Power Infusion
            [6346] = { class = "PRIEST" },  -- Fear Ward
            [29166] = { class = "DRUID" },  -- Innervate
            [3411] = { class = "WARRIOR", disabled = true },  -- Intervene
            [50720] = { class = "WARRIOR", disabled = true },  -- Vigilance
            [57934] = { class = "ROGUE", disabled = true },  -- Tricks of the Trade
            [54646] = { class = "MAGE", disabled = true },  -- Focus Magic
        },
        coreheals = {
            [139] = { class = "PRIEST" },  -- Renew
            [17] = { class = "PRIEST" },  -- Power Word: Shield
            [33076] = { class = "PRIEST", alts = { 41635 } },  -- Prayer of Mending (buff 41635)
            [774] = { class = "DRUID" },  -- Rejuvenation
            [8936] = { class = "DRUID" },  -- Regrowth
            [33763] = { class = "DRUID" },  -- Lifebloom
            [48438] = { class = "DRUID" },  -- Wild Growth
            [61295] = { class = "SHAMAN" },  -- Riptide
            [974] = { class = "SHAMAN" },  -- Earth Shield
            [53563] = { class = "PALADIN" },  -- Beacon of Light
            [53601] = { class = "PALADIN" },  -- Sacred Shield
        },
        offensive = {
            [1719] = { class = "WARRIOR" },  -- Recklessness
            [12292] = { class = "WARRIOR" },  -- Death Wish
            [12328] = { class = "WARRIOR" },  -- Sweeping Strikes
            [46924] = { class = "WARRIOR" },  -- Bladestorm
            [18499] = { class = "WARRIOR", disabled = true },  -- Berserker Rage
            [13750] = { class = "ROGUE" },  -- Adrenaline Rush
            [13877] = { class = "ROGUE" },  -- Blade Flurry
            [51690] = { class = "ROGUE" },  -- Killing Spree
            [51713] = { class = "ROGUE" },  -- Shadow Dance
            [14177] = { class = "ROGUE" },  -- Cold Blood
            [12042] = { class = "MAGE" },  -- Arcane Power
            [12472] = { class = "MAGE" },  -- Icy Veins
            [11129] = { class = "MAGE" },  -- Combustion
            [12043] = { class = "MAGE" },  -- Presence of Mind
            [3045] = { class = "HUNTER" },  -- Rapid Fire
            [19574] = { class = "HUNTER" },  -- Bestial Wrath
            [14751] = { class = "PRIEST" },  -- Inner Focus
            [16166] = { class = "SHAMAN" },  -- Elemental Mastery
            [16188] = { class = "SHAMAN" },  -- Nature's Swiftness
            [2825] = { class = "SHAMAN" },  -- Bloodlust
            [32182] = { class = "SHAMAN" },  -- Heroism
            [17116] = { class = "DRUID" },  -- Nature's Swiftness
            [50334] = { class = "DRUID" },  -- Berserk
            [5217] = { class = "DRUID" },  -- Tiger's Fury
            [31884] = { class = "PALADIN" },  -- Avenging Wrath
            [20216] = { class = "PALADIN" },  -- Divine Favor
            [31842] = { class = "PALADIN" },  -- Divine Illumination
            [49016] = { class = "DEATHKNIGHT" },  -- Hysteria
            [47241] = { class = "WARLOCK" },  -- Metamorphosis
        },
        movement = {
            [1850] = { class = "DRUID" },  -- Dash
            [783] = { class = "DRUID" },  -- Travel Form
            [5215] = { class = "DRUID" },  -- Prowl
            [2983] = { class = "ROGUE" },  -- Sprint
            [1784] = { class = "ROGUE" },  -- Stealth
            [5118] = { class = "HUNTER" },  -- Aspect of the Cheetah
            [13159] = { class = "HUNTER" },  -- Aspect of the Pack
            [5384] = { class = "HUNTER" },  -- Feign Death
            [130] = { class = "MAGE" },  -- Slow Fall
            [1044] = { class = "PALADIN" },  -- Hand of Freedom
            [2645] = { class = "SHAMAN" },  -- Ghost Wolf
            [1706] = { class = "PRIEST" },  -- Levitate
        },
        utility = {
            [29166] = { class = "DRUID" },  -- Innervate
            [1044] = { class = "PALADIN" },  -- Hand of Freedom
            [1038] = { class = "PALADIN", disabled = true },  -- Hand of Salvation
            [3714] = { class = "DEATHKNIGHT" },  -- Path of Frost
            [546] = { class = "SHAMAN" },  -- Water Walking
            [131] = { class = "SHAMAN" },  -- Water Breathing
            [5697] = { class = "WARLOCK" },  -- Unending Breath
            [1008] = { class = "MAGE", disabled = true },  -- Amplify Magic
            [604] = { class = "MAGE", disabled = true },  -- Dampen Magic
        },
        -- Aura spell ids of the Northrend flasks and potions.
        consumables = {
            [53755] = { class = "ALL" },  -- Flask of the Frost Wyrm
            [53758] = { class = "ALL" },  -- Flask of Stoneblood
            [53760] = { class = "ALL" },  -- Flask of Endless Rage
            [54212] = { class = "ALL" },  -- Flask of Pure Mojo
            [53908] = { class = "ALL", disabled = true },  -- Potion of Speed
            [53909] = { class = "ALL", disabled = true },  -- Potion of Wild Magic
        },
    },
}
local OTHER = { filters = {}, spells = {} }
EllesmereUI.BUFF_PRESETS = RUNNING

-- Profiles from another client (retail, WoW Forever) may carry presets and ids
-- this catalogue lacks; OTHER is empty on 3.3.5, so the consumers simply keep
-- them. The sets below (exported on one client,
-- imported on the other, and back). Both consumers keep what only the other
-- client curates stored untouched but inert and hidden here: its spell ids
-- and checkbox states inside shared preset filters, and its presets this
-- client does not offer. Id sets hold primaries and alts alike:
--   BUFF_PRESET_IDS[key][id]       this client's catalogue curates id under key
--   BUFF_PRESET_OTHER_IDS[key][id] the other client's catalogue does
--   BUFF_PRESET_OTHER_FILTERS      the other client's preset list (key, name)
local function IdSets(presets)
    local sets = {}
    for key, list in pairs(presets.spells) do
        local set = {}
        for id, info in pairs(list) do
            set[id] = true
            local alts = info.alts
            if alts then
                for i = 1, #alts do set[alts[i]] = true end
            end
        end
        sets[key] = set
    end
    return sets
end
EllesmereUI.BUFF_PRESET_IDS = IdSets(RUNNING)
EllesmereUI.BUFF_PRESET_OTHER_IDS = IdSets(OTHER)
EllesmereUI.BUFF_PRESET_OTHER_FILTERS = OTHER.filters
